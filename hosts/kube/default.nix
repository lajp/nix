{
  config,
  inputs,
  lib,
  modulesPath,
  pkgs,
  ...
}:
{
  imports = [
    inputs.disko.nixosModules.disko
    (modulesPath + "/installer/scan/not-detected.nix")
    ./backup.nix
    ./disko.nix
  ];

  system.stateVersion = "26.11";

  age.rekey.hostPubkey = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIMjTDwuaCunLUv8GIpPXwrm6aj80pY9GhJ9PU9JEbbUN";

  boot = {
    initrd.availableKernelModules = [
      "usb_storage"
      "uas"
    ];
    kernelModules = [ "kvm-intel" ];
    # UAS is unreliable on the RTL9210 USB adapter.
    kernelParams = [ "usb-storage.quirks=0bda:9210:u" ];
    swraid = {
      enable = true;
      mdadmConf = "MAILADDR ${toString config.services.zfs.zed.settings.ZED_EMAIL_ADDR}";
    };
    loader.grub = {
      enable = true;
      efiSupport = true;
      efiInstallAsRemovable = true;
      # Would build GRUB from source.
      zfsSupport = lib.mkForce false;
      device = "nodev";
    };
    zfs.extraPools = [ "vaasapool" ];
  };

  networking = {
    # VMs with `networkName: lan` in kube-gitops join this bridge.
    bridges.br0.interfaces = [ "eno1" ];
    # dhcpcd ignores bridges unless they are named.
    useDHCP = false;
    interfaces.br0 = {
      useDHCP = true;
      # The one of eno1. Otherwise it changes when VMs join, and the address with it.
      macAddress = "ec:eb:b8:9a:c9:f4";
    };
    # Same as vaasanas, or vaasapool is not imported.
    hostId = "57b42383";
    nameservers = [
      "1.1.1.1"
      "9.9.9.9"
    ];
    # VM owners are not in the tailnet.
    firewall.allowedTCPPorts = [ config.lajp.ports.k3s-api ];
  };

  services.tailscale.extraSetFlags = [ "--accept-dns=false" ];

  # Would open the LVM volumes inside VM disks.
  services.lvm.enable = false;

  # KubeVirt 1.9 supports at most Kubernetes 1.36.
  lajp.services.k3s.package = pkgs.k3s_1_36;

  # VM owners log in with their Forgejo account, as the user `forgejo:<name>`.
  lajp.services.k3s.extraFlags = [
    "--kube-apiserver-arg=oidc-issuer-url=https://git.vaasa.lajp.fi"
    "--kube-apiserver-arg=oidc-client-id=304a7425-2fe7-40bc-9b2e-f3af04ef59e5"
    "--kube-apiserver-arg=oidc-username-claim=preferred_username"
    "--kube-apiserver-arg=oidc-username-prefix=forgejo:"
  ];

  # The addresses are Services in kube-gitops (infrastructure/platform/kubevirt).
  services.prometheus.scrapeConfigs = [
    {
      job_name = "kubevirt";
      scheme = "https";
      # Self-signed, and the traffic stays on this machine.
      tls_config.insecure_skip_verify = true;
      static_configs = [
        {
          targets = [
            "10.43.0.20:443"
            "10.43.0.21:443"
          ];
        }
      ];
      metric_relabel_configs = [
        {
          source_labels = [ "__name__" ];
          regex = lib.concatStringsSep "|" [
            "kubevirt_vm_info"
            "kubevirt_vmi_cpu_usage_seconds_total"
            "kubevirt_vmi_memory_(available|usable)_bytes"
            "kubevirt_vmi_storage_(read|write)_traffic_bytes_total"
            "kubevirt_vmi_network_(receive|transmit)_bytes_total"
            "kubevirt_vmi_filesystem_(capacity|used)_bytes"
          ];
          action = "keep";
        }
        {
          regex = "kubernetes_vmi_label_.*";
          action = "labeldrop";
        }
      ];
    }
    {
      # Address from monitoring/release.yaml in kube-gitops.
      job_name = "kube-state-metrics";
      static_configs = [ { targets = [ "10.43.0.22:8080" ]; } ];
      metric_relabel_configs = [
        {
          source_labels = [ "__name__" ];
          regex = lib.concatStringsSep "|" [
            "gotk_resource_info"
            "kube_node_status_(allocatable|condition)"
            "kube_persistentvolumeclaim_info"
            "kube_pod_created"
            "kube_pod_status_(phase|ready)"
            "kube_pod_container_resource_requests"
            "kube_pod_container_status_restarts_total"
            "kube_pod_(init_)?container_status_waiting_reason"
          ];
          action = "keep";
        }
      ];
    }
  ];

  users.users.petri.isNormalUser = true;
}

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
    useDHCP = lib.mkDefault true;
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

  users.users.petri.isNormalUser = true;
}

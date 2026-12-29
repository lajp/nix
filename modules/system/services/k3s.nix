{
  config,
  lib,
  pkgs,
  ...
}:
let
  inherit (lib)
    mkEnableOption
    mkIf
    mkOption
    types
    ;
  cfg = config.lajp.services.k3s;

  defaultKubeletConfig = {
    systemReserved = {
      cpu = "250m";
      memory = "1Gi";
      ephemeral-storage = "2Gi";
    };
    kubeReserved = {
      cpu = "250m";
      memory = "1Gi";
      ephemeral-storage = "2Gi";
    };
    evictionHard = {
      "memory.available" = "500Mi";
      "nodefs.available" = "10%";
      "imagefs.available" = "15%";
    };
    containerLogMaxSize = "10Mi";
    containerLogMaxFiles = 3;
    # virt-handler tells the guests to shut down, so it has to outlive the VMs.
    # Its priority is below what `gracefulNodeShutdown` treats as critical.
    shutdownGracePeriodByPodPriority = [
      {
        priority = 0;
        shutdownGracePeriodSeconds = 210;
      }
      # virt-handler and the ZFS driver
      {
        priority = 900000000;
        shutdownGracePeriodSeconds = 15;
      }
      {
        priority = 2000000000;
        shutdownGracePeriodSeconds = 15;
      }
    ];
  };
in
{
  options.lajp.services.k3s = {
    enable = mkEnableOption "Enable single-node K3s Kubernetes server";

    package = mkOption {
      type = types.package;
      default = pkgs.k3s;
      description = "K3s package to run.";
    };

    kubevirtSupport = mkOption {
      type = types.bool;
      default = false;
      description = "Enable host kernel modules, sysctls, and CLI tools for KubeVirt.";
    };

    disable = mkOption {
      type = types.listOf types.str;
      default = [
        "traefik"
        "servicelb"
      ];
      description = "K3s packaged components to disable.";
    };

    openFirewallOnTailscale = mkOption {
      type = types.bool;
      default = true;
      description = "Allow Kubernetes API (6443/tcp) access over tailscale0.";
    };

    tlsSans = mkOption {
      type = types.listOf types.str;
      default = [
        config.networking.hostName
        "${config.networking.hostName}.tailnet.lajp.fi"
      ];
      description = "Additional TLS SANs for the K3s API server certificate.";
    };

    extraFlags = mkOption {
      type = types.listOf types.str;
      default = [ ];
      description = "Extra flags passed to the K3s server.";
    };

    extraKubeletConfig = mkOption {
      type = types.attrsOf types.anything;
      default = { };
      description = "Overrides merged into the KubeletConfiguration defaults.";
    };
  };

  config = mkIf cfg.enable {
    lajp.portRequests = {
      k3s-api = 6443;
      k3s-kubelet = 10250;
    };

    services.k3s = {
      enable = true;
      role = "server";
      inherit (cfg) package disable;

      extraKubeletConfig = lib.recursiveUpdate defaultKubeletConfig cfg.extraKubeletConfig;

      extraFlags =
        (map (san: "--tls-san=${san}") cfg.tlsSans)
        ++ [
          "--write-kubeconfig-group=wheel"
          "--write-kubeconfig-mode=0640"
        ]
        ++ lib.optional cfg.kubevirtSupport "--nonroot-devices"
        ++ cfg.extraFlags;
    };

    systemd.services.k3s = mkIf config.boot.zfs.enabled {
      after = [ "zfs.target" ];
      wants = [ "zfs.target" ];
    };

    networking.dhcpcd.denyInterfaces = [
      "veth*"
      "cni*"
      "flannel*"
      "cali*"
      "k6t*"
      "tap*"
    ];

    networking.firewall = {
      trustedInterfaces = [
        "cni0"
        "flannel.1"
      ];
      interfaces."tailscale0".allowedTCPPorts = mkIf cfg.openFirewallOnTailscale [
        config.lajp.ports.k3s-api
      ];
      # NetworkPolicy only covers IPv4 here; pods could bypass it over IPv6 link-local.
      extraCommands = ''
        ip6tables -w -I nixos-fw 1 -i cni0 -j DROP
        ip6tables -w -D FORWARD -i cni0 -j DROP 2>/dev/null || true
        ip6tables -w -I FORWARD 1 -i cni0 -j DROP
      '';
      extraStopCommands = ''
        ip6tables -w -D FORWARD -i cni0 -j DROP 2>/dev/null || true
      '';
    };

    services.prometheus.exporters.node.extraFlags = mkIf cfg.kubevirtSupport [
      "--collector.textfile.directory=/run/kube-health"
    ];
    systemd.services.kube-health = mkIf cfg.kubevirtSupport {
      description = "Export Kubernetes health counts";
      startAt = "*:0/5";
      after = [ "k3s.service" ];
      path = [
        cfg.package
        pkgs.jq
      ];
      serviceConfig = {
        Type = "oneshot";
        RuntimeDirectory = "kube-health";
        RuntimeDirectoryPreserve = true;
      };
      script = ''
        set -o pipefail
        count() {
          k3s kubectl get "$1" -A -o json | jq "[.items[] | select(any(.status.conditions[]?; $2))] | length"
        }
        paused=$(count vmi '.type == "Paused" and .status == "True"')
        unschedulable=$(count pod '.type == "PodScheduled" and .status == "False" and now - (.lastTransitionTime | fromdate) > 900')
        cat > /run/kube-health/kube.prom.tmp <<EOF
        kube_health_paused_vms $paused
        kube_health_unschedulable_pods $unschedulable
        EOF
        mv /run/kube-health/kube.prom.tmp /run/kube-health/kube.prom
      '';
    };

    boot = mkIf cfg.kubevirtSupport {
      kernelModules = [
        "vhost_net"
        "vhost_vsock"
        "tun"
        "br_netfilter"
        "overlay"
      ];
      kernel.sysctl = {
        "net.bridge.bridge-nf-call-iptables" = lib.mkDefault 1;
        "net.bridge.bridge-nf-call-ip6tables" = lib.mkDefault 1;
        "net.ipv4.ip_forward" = lib.mkDefault 1;
      };
    };

    # The sum of shutdownGracePeriodByPodPriority.
    services.logind.settings.Login.InhibitDelayMaxSec = 240;

    environment.variables.KUBECONFIG = "/etc/rancher/k3s/k3s.yaml";
    environment.systemPackages =
      (with pkgs; [
        kubernetes-helm
        fluxcd
        k9s
      ])
      ++ lib.optionals cfg.kubevirtSupport [
        pkgs.kubevirt
      ];
  };
}

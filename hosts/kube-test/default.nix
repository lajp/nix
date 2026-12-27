{
  inputs,
  lib,
  pkgs,
  ...
}:
{
  imports = [
    inputs.disko.nixosModules.disko
    ./disko.nix
    ./hardware-configuration.nix
  ];

  system.stateVersion = "26.11";

  boot = {
    loader = {
      systemd-boot.enable = true;
      efi.canTouchEfiVariables = true;
    };
    zfs.extraPools = [ "kubepool" ];
  };

  networking = {
    useDHCP = lib.mkDefault true;
    hostId = "b84c7e12";
    nameservers = [
      "1.1.1.1"
      "9.9.9.9"
    ];
  };

  services.tailscale.extraSetFlags = [ "--accept-dns=false" ];

  lajp.services.k3s = {
    # KubeVirt 1.9 supports at most Kubernetes 1.36.
    package = pkgs.k3s_1_36;
    # Existing volumes are bound to this name.
    extraFlags = [ "--node-name=kube" ];
  };

  age.rekey.hostPubkey = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIAK2bkSoAFZdqlHJaGI6022a/xypEMiwpcDrMK0lqu/P";
}

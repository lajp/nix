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
    # Avoid coupling host/K3s DNS exclusively to Tailnet DNS
    nameservers = [
      "1.1.1.1"
      "9.9.9.9"
    ];
  };

  services.tailscale.extraSetFlags = [ "--accept-dns=false" ];

  # KubeVirt is not from nixpkgs and 1.9 supports at most Kubernetes 1.36.
  lajp.services.k3s.package = pkgs.k3s_1_36;

  age.rekey.hostPubkey = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIAK2bkSoAFZdqlHJaGI6022a/xypEMiwpcDrMK0lqu/P";
}

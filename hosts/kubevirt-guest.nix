# Shared by hosts that run as KubeVirt VMs. Build the disk image with
# `nix build .#nixosConfigurations.<host>.config.system.build.image`.
{
  config,
  lib,
  modulesPath,
  pkgs,
  ...
}:
let
  hostKeyDir = "/var/lib/host-key";
in
{
  imports = [ (modulesPath + "/virtualisation/kubevirt.nix") ];

  networking.useDHCP = lib.mkDefault true;

  # Would replace the hostname and host keys.
  services.cloud-init.enable = lib.mkForce false;

  # The key comes from a Kubernetes Secret, attached as a disk. Baked into the
  # image, it would be readable in the Nix store. Needed early to decrypt secrets.
  boot.initrd.availableKernelModules = [ "iso9660" ];
  fileSystems.${hostKeyDir} = {
    device = "/dev/disk/by-label/host-key";
    fsType = "iso9660";
    neededForBoot = true;
    options = [
      "ro"
      "overriderockperm"
      "uid=0"
      "gid=0"
      "mode=0400"
      "dmode=0500"
    ];
  };
  services.openssh.hostKeys = [
    {
      path = "${hostKeyDir}/ssh_host_ed25519_key";
      type = "ed25519";
    }
  ];

  # Same as upstream, but compressed, because it gets uploaded.
  system.build.kubevirtImage = lib.mkForce (
    import (modulesPath + "/../lib/make-disk-image.nix") {
      inherit config lib pkgs;
      inherit (config.image) baseName;
      format = "qcow2-compressed";
      copyChannel = false;
    }
  );
}

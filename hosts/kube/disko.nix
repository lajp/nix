# Never list vaasapool here, disko would format it.
{ lib, ... }:
let
  mirrored = device: bootPath: {
    type = "disk";
    device = lib.mkDefault device;
    content = {
      type = "gpt";
      partitions = {
        ESP = {
          size = "1G";
          type = "EF00";
          content = {
            type = "filesystem";
            format = "vfat";
            mountpoint = bootPath;
            # Boot even if this drive is dead.
            mountOptions = [
              "umask=0077"
              "nofail"
            ];
          };
        };
        root = {
          size = lib.mkDefault "100G";
          content = {
            type = "mdraid";
            name = "root";
          };
        };
      };
    };
  };
in
{
  disko.devices = {
    disk.ssd1 = mirrored "/dev/disk/by-id/nvme-SAMSUNG_MZVLW128HEGR-000L1_S341NX0JC55784" "/boot";
    disk.ssd2 = mirrored "/dev/disk/by-id/nvme-SSD_M.2_PCIe3_128GB_InnovationIT_MAP_877462508220134" "/boot2";
    mdadm.root = {
      type = "mdadm";
      level = 1;
      extraArgs = [ "--bitmap=internal" ];
      content = {
        type = "filesystem";
        format = "ext4";
        mountpoint = "/";
        mountOptions = [ "noatime" ];
      };
    };
  };

  # The other entry, for /boot, comes from `grub.device`.
  boot.loader.grub.mirroredBoots = [
    {
      path = "/boot2";
      devices = [ "nodev" ];
    }
  ];
}

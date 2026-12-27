# Never list vaasapool here, disko would format it.
{ lib, ... }:
{
  disko.devices = {
    disk.main = {
      type = "disk";
      device = lib.mkDefault "/dev/disk/by-id/ata-MTFDDAV256TBN-1AR1ZABHA_UGXVP01ZRB8PDO";
      content = {
        type = "gpt";
        partitions = {
          ESP = {
            size = "1G";
            type = "EF00";
            content = {
              type = "filesystem";
              format = "vfat";
              mountpoint = "/boot";
              mountOptions = [ "umask=0077" ];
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
    # A mirror of one, so that a second drive can be added later.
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
}

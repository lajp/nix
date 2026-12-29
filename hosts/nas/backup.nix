# Copies of the VM disks and services on kube (hosts/kube/backup.nix)
{
  services.zrepl.settings.jobs = [
    {
      name = "kube";
      type = "pull";
      connect = {
        type = "tcp";
        address = "100.64.0.11:8550";
      };
      root_fs = "naspool/kube";
      interval = "1h";
      recv.placeholder.encryption = "inherit";
      pruning = {
        keep_sender = [
          { type = "not_replicated"; }
          {
            type = "grid";
            grid = "1x1h(keep=all) | 23x1h | 7x1d";
            regex = "^zrepl_";
          }
          # Not ours, such as snapshots made in Kubernetes.
          {
            type = "regex";
            regex = "^zrepl_";
            negate = true;
          }
        ];
        keep_receiver = [
          {
            type = "grid";
            # zfs-backup holds its last upload for up to 29 hours.
            grid = "1x1h(keep=all) | 47x1h | 30x1d | 6x30d";
            regex = "^zrepl_";
          }
        ];
      };
    }
  ];
}

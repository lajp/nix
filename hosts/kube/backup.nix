# nas pulls these datasets (hosts/nas/backup.nix). Restoring: docs/KUBE-BACKUP.md
{
  config,
  lib,
  pkgs,
  ...
}:
let
  # Mount point of vaasapool/backup
  dir = "/var/backup";
in
{
  lajp.portRequests.zrepl = 8550;
  networking.firewall.interfaces."tailscale0".allowedTCPPorts = [ config.lajp.ports.zrepl ];

  services.zrepl.settings.jobs = [
    {
      name = "nas";
      type = "source";
      serve = {
        type = "tcp";
        listen = ":${toString config.lajp.ports.zrepl}";
        clients."100.64.0.2" = "nas";
      };
      filesystems = {
        "vaasapool/k8s<" = true;
        # Empty. A recreated one would block the disks below it.
        "vaasapool/k8s" = false;
        "vaasapool/backup" = true;
      };
      send.compressed = true;
      snapshotting = {
        type = "periodic";
        prefix = "zrepl_";
        interval = "1h";
      };
    }
  ];

  services.forgejo.dump = {
    backupDir = "${dir}/forgejo";
    interval = "02:30";
    # Older ones are in the snapshots.
    age = "2d";
  };
  # CI images, which kube-gitops can rebuild.
  systemd.services.forgejo-dump.serviceConfig.ExecStart =
    lib.mkForce "${lib.getExe config.services.forgejo.package} dump --type zip --skip-package-data";

  systemd.services.k3s-backup = {
    description = "Copy the K3s database and token";
    startAt = "02:30";
    path = [ pkgs.sqlite ];
    serviceConfig = {
      Type = "oneshot";
      UMask = "0077";
    };
    script = ''
      mkdir -p ${dir}/k3s
      cd ${dir}/k3s
      rm -f state.db.new
      sqlite3 -cmd '.timeout 60000' /var/lib/rancher/k3s/server/db/state.db "VACUUM INTO 'state.db.new'"
      mv state.db.new state.db
      cp /var/lib/rancher/k3s/server/token token
    '';
  };
}

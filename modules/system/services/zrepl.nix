{ config, lib, ... }:
let
  inherit (lib) mkEnableOption mkIf;
  cfg = config.lajp.services.zrepl;
in
{
  options.lajp.services.zrepl.enable =
    mkEnableOption "ZFS replication with zrepl; the jobs are set per host";

  config = mkIf cfg.enable {
    lajp.portRequests.zrepl-metrics = 9811;

    services.zrepl = {
      enable = true;
      settings.global.monitoring = [
        {
          type = "prometheus";
          listen = "127.0.0.1:${toString config.lajp.ports.zrepl-metrics}";
        }
      ];
    };
  };
}

{
  config,
  lib,
  ...
}:
let
  inherit (lib) mkEnableOption mkIf;
  cfg = config.lajp.services.forgejo;
  port = config.lajp.ports.forgejo;
in
{
  options.lajp.services.forgejo.enable = mkEnableOption "Enable Forgejo Git forge";

  config = mkIf cfg.enable {
    # NOTE: hard coded since the proxy is on proxy-pi
    lajp.portRequests.forgejo = 8224;

    users.users.git = {
      home = config.services.forgejo.stateDir;
      useDefaultShell = true;
      group = "git";
      isSystemUser = true;
    };
    users.groups.git = { };

    services.forgejo = {
      enable = true;
      user = "git";
      group = "git";
      database.type = "sqlite3";
      lfs.enable = true;
      dump.enable = true;

      settings = {
        DEFAULT = {
          APP_NAME = "lajp | git";
        };
        server = {
          DOMAIN = "git.intra.lajp.fi";
          ROOT_URL = "https://git.intra.lajp.fi/";
          HTTP_ADDR = "0.0.0.0";
          HTTP_PORT = port;
          # *.intra.lajp.fi points at proxy-pi (HTTP only); SSH connects directly to nas.
          SSH_DOMAIN = "nas.tailnet.lajp.fi";
          SSH_PORT = config.lajp.ports.ssh;
          START_SSH_SERVER = false;
        };
        service = {
          DISABLE_REGISTRATION = true;
          REQUIRE_SIGNIN_VIEW = true;
        };
        session = {
          COOKIE_SECURE = true;
        };
        metrics = {
          ENABLED = true;
        };
        actions = {
          ENABLED = false;
        };
      };
    };

    networking.firewall.allowedTCPPorts = [ port ];

    environment.systemPackages = [ config.services.forgejo.package ];
  };
}

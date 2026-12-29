{
  config,
  lib,
  ...
}:
let
  inherit (lib) mkEnableOption mkIf;
  cfg = config.lajp.services.forgejo;
  port = config.lajp.ports.forgejo;
  domain = "git.vaasa.lajp.fi";
in
{
  options.lajp.services.forgejo.enable = mkEnableOption "Enable Forgejo Git forge";

  config = mkIf cfg.enable {
    lajp.portRequests.forgejo = true;
    lajp.services.nginx.enable = true;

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
          DOMAIN = domain;
          ROOT_URL = "https://${domain}/";
          HTTP_ADDR = "127.0.0.1";
          HTTP_PORT = port;
          SSH_PORT = config.lajp.ports.ssh;
          START_SSH_SERVER = false;
        };
        service = {
          DISABLE_REGISTRATION = true;
          ENABLE_NOTIFY_MAIL = true;
          REQUIRE_SIGNIN_VIEW = true;
        };
        mailer = {
          ENABLED = true;
          PROTOCOL = "smtp+starttls";
          SMTP_ADDR = "mail.portfo.rs";
          SMTP_PORT = 587;
          USER = "alerts@lajp.fi";
          FROM = "lajp | git <alerts@lajp.fi>";
        };
        session = {
          COOKIE_SECURE = true;
        };
        metrics = {
          ENABLED = true;
        };
        actions = {
          ENABLED = true;
        };
        # CI pods that get no job leave their single-use runner behind.
        "cron.cleanup_offline_runners" = {
          ENABLED = true;
          GLOBAL_SCOPE_ONLY = false;
        };
      };

      secrets.mailer.PASSWD = config.age.secrets.alerts-email.path;
    };

    age.secrets.alerts-email.rekeyFile = ../../../secrets/alerts-email.age;

    # The name points at private addresses, so only a DNS challenge works.
    age.secrets.cloudflare-env.rekeyFile = ../../../secrets/cloudflare-env.age;
    security.acme.certs.${domain} = {
      dnsProvider = "cloudflare";
      environmentFile = config.age.secrets.cloudflare-env.path;
    };

    services.nginx.virtualHosts.${domain} = {
      forceSSL = true;
      enableACME = true;
      acmeRoot = null;
      locations."/" = {
        proxyPass = "http://127.0.0.1:${toString port}";
        proxyWebsockets = true;
        extraConfig = ''
          client_max_body_size 512M;
        '';
      };
      # Container images
      locations."/v2/" = {
        proxyPass = "http://127.0.0.1:${toString port}";
        extraConfig = ''
          client_max_body_size 0;
          proxy_request_buffering off;
        '';
      };
      locations."= /metrics".return = "404";
    };

    environment.systemPackages = [ config.services.forgejo.package ];
  };
}

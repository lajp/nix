{
  inputs,
  lib,
  config,
  pkgs,
  ...
}:
let
  inherit (lib) mkEnableOption mkIf;
  cfg = config.lajp.services.nixarr;
  inherit (config) nixarr;
  wg = config.vpnNamespaces.wg;
  crossSeedPort = 2468;
  crossSeedCreds = config.util-nixarr.services.cross-seed.credentialsFile;

  # Everything with state on naspool
  statefulServices = [
    "bazarr"
    "cross-seed"
    "jellyfin"
    "lidarr"
    "prowlarr"
    "radarr"
    "seerr"
    "sonarr"
    "transmission"
    "transmission-setup"
  ];

  # nixarr's own script targets localhost, which is the VPN namespace here
  torrentDoneScript = pkgs.writeShellApplication {
    name = "cross-seed-torrent-done";
    runtimeInputs = with pkgs; [
      curl
      jq
    ];
    text = ''
      jq -r '"X-Api-Key: " + .apiKey' ${crossSeedCreds} |
        curl -fsS --max-time 30 -H @- --data-urlencode "infoHash=$TR_TORRENT_HASH" \
          http://${wg.bridgeAddress}:${toString crossSeedPort}/api/webhook
    '';
  };

  # cross-seed otherwise generates its own key and rejects Prowlarr's
  setCrossSeedApiKey = pkgs.writeShellApplication {
    name = "set-cross-seed-api-key";
    runtimeInputs = with pkgs; [
      jq
      yq
    ];
    text = ''
      key=$(xq -r .Config.ApiKey ${nixarr.prowlarr.stateDir}/config.xml)
      json=$(KEY=$key jq '.apiKey = env.KEY' ${crossSeedCreds})
      printf '%s\n' "$json" > ${crossSeedCreds}
      chown ${config.services.transmission.user} ${crossSeedCreds}
    '';
  };
in
{
  imports = [
    inputs.nixarr.nixosModules.default
  ];

  options.lajp.services.nixarr.enable = mkEnableOption "Enable nixarr";

  config = mkIf cfg.enable {
    lajp.services.nginx.enable = true;

    age.secrets.nixarr-vpn.rekeyFile = ../../../secrets/nixarr-vpn.age;

    nixarr = {
      enable = true;

      mediaDir = "/media/luukas/nixarr";
      # On naspool/critical/state (auto-snapshot=true, included in critical backup)
      stateDir = "/media/luukas/.state/nixarr";

      mediaUsers = [ "lajp" ];

      vpn = {
        enable = true;
        wgConf = config.age.secrets.nixarr-vpn.path;
      };

      jellyfin = {
        enable = true;

        expose.https = {
          enable = true;
          domainName = "jellyfin.lajp.fi";
          acmeMail = "lajp" + "@iki.fi";
        };
      };

      transmission = {
        enable = true;
        vpn.enable = true;
        peerPort = 52361;

        privateTrackers = {
          cross-seed = {
            enable = true;
            indexIds = [
              1
              2
              3
              4
              5
            ];
            # nixarr's defaults (excludeOlder = excludeRecentSearch = "1 year")
            # violate cross-seed's requirement that excludeOlder be 2-5x
            # excludeRecentSearch when searchCadence is set, so the daemon
            # refuses to start. See https://github.com/nix-media-server/nixarr
            extraSettings = {
              excludeRecentSearch = "1 year";
              excludeOlder = "2 years";
            };
          };
          disableDhtPex = true;
        };
        extraSettings.script-torrent-done-filename = lib.getExe torrentDoneScript;
      };

      bazarr.enable = true;
      seerr = {
        enable = true;

        expose.https = {
          enable = true;
          domainName = "jellyseerr.lajp.fi";
          acmeMail = "lajp" + "@iki.fi";
        };
      };
      prowlarr.enable = true;
      radarr.enable = true;
      sonarr.enable = true;
      lidarr.enable = true;
    };

    # Let transmission's done script reach cross-seed on the host
    vpnNamespaces.wg.allowedEgress = [ wg.bridgeAddress ];
    networking.firewall.interfaces.wg-br.allowedTCPPorts = [ crossSeedPort ];

    systemd.services = lib.mkMerge [
      (lib.genAttrs statefulServices (_: {
        requires = [ "wait-for-naspool.service" ];
        after = [ "wait-for-naspool.service" ];
      }))
      {
        # naspool is unlocked by hand after boot; starting earlier creates fresh
        # state (and API keys) on / that the mount then hides
        wait-for-naspool = {
          description = "Wait for naspool to be unlocked and mounted";
          path = [ pkgs.util-linux ];
          serviceConfig = {
            Type = "oneshot";
            RemainAfterExit = true;
            TimeoutStartSec = "infinity";
          };
          script = ''
            until [ "$(findmnt -no SOURCE -T ${nixarr.stateDir} 2>/dev/null)" = naspool/critical/state ] &&
              [ "$(findmnt -no FSTYPE -T ${nixarr.mediaDir} 2>/dev/null)" = zfs ]; do
              sleep 5
            done
          '';
        };

        # Between nixarr writing the credentials and merging them into config.json
        cross-seed.serviceConfig.ExecStartPre = lib.mkOrder 750 [
          "+${lib.getExe setCrossSeedApiKey}"
        ];
      }
    ];

    hardware.graphics.enable = true;

    services.fail2ban = {
      enable = true;
      jails.jellyfin-auth = ''
        enabled = true
        filter = jellyfin-auth
        port = http,https
        logpath = /var/log/nginx/access.log
        maxretry = 5
        findtime = 600
        bantime = 86400
      '';
    };

    environment.etc."fail2ban/filter.d/jellyfin-auth.conf".text = ''
      [Definition]
      # Monitor nginx logs for failed Jellyfin authentication (401 on auth endpoint)
      failregex = ^<HOST> .* "(POST|GET) /Users/authenticatebyname HTTP.*" 401 .*$
                  ^<HOST> .* "(POST|GET) /Users/AuthenticateByName HTTP.*" 401 .*$
      ignoreregex =
    '';
  };
}

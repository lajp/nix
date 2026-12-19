{
  osConfig,
  lib,
  pkgs,
  ...
}:
let
  inherit (lib) mkIf;
  cfg = osConfig.lajp.services.niri;
  backupNotifyEnabled = osConfig.lajp.services.backup-notify.enable;

  normalImage = ../../../../images/colemak_dh_iso.png;
  stateFile = "/var/lib/backup-notify/state";

  wallpaperScript = pkgs.writeShellScript "niri-wallpaper" ''
    if [ -f "${stateFile}" ]; then
      IMAGE=$(cat "${stateFile}")
    else
      IMAGE="${normalImage}"
    fi
    exec ${lib.getExe pkgs.swaybg} -m fit -i "$IMAGE"
  '';

  wallpaperSwapScript = pkgs.writeShellScript "backup-wallpaper-swap" ''
    ${pkgs.procps}/bin/pkill -f swaybg || true
    ${pkgs.coreutils}/bin/sleep 0.5

    if [ -f "${stateFile}" ]; then
      IMAGE=$(cat "${stateFile}")
    else
      IMAGE="${normalImage}"
    fi

    ${lib.getExe pkgs.swaybg} -m fit -i "$IMAGE" &
  '';

  outputs = {
    "eDP-1" = {
      scale = if (osConfig.lajp.core.hostname == "framework") then 1.75 else 1.0;
      position._props = {
        x = 0;
        y = 0;
      };
    };

    "ASUSTek COMPUTER INC VG245 H4LMQS062535" = {
      position._props = {
        x = 0;
        y = -1080;
      };
    };

    "HP Inc. HP Z27u G3 CN42233KPP" = {
      position._props = {
        x = 0;
        y = -1440;
      };
    };

    "LG Electronics LG ULTRAGEAR 0x00015DF3" = {
      position._props = {
        x = 0;
        y = -1080;
      };
    };

    "HP Inc. HP E27u G5 CN44260NYD" = {
      position._props = {
        x = 0;
        y = -1440;
      };
    };

    "Philips Consumer Electronics Company Philips FTV 0x01010101" = {
      mode = "1920x1080";
      position._props = {
        x = 0;
        y = -1080;
      };
    };

    "Dell Inc. DELL U2412M YPPY078E33JU" = {
      position._props = {
        x = 0;
        y = -1200;
      };
    };

    "Iiyama North America PL2797U 12381JQ701083" = {
      scale = 1.5;
      position._props = {
        x = -640;
        y = -1440;
      };
    };

    "Eizo Nanao Corporation S2231W 32374028" = {
      mode = "1680x1050";
      position._props = {
        x = 0;
        y = -1050;
      };
    };
  };
in
{
  config = mkIf cfg.enable {
    programs.swaylock.enable = true;
    programs.fuzzel = {
      enable = true;
      settings.main.list-executables-in-path = true;
    };

    home.packages = [ pkgs.wdisplays ];

    wayland.windowManager.niri = {
      enable = true;
      # The NixOS module installs niri's units and configures the portals.
      systemd.enable = false;
      portalPackage = null;

      settings = {
        prefer-no-csd = { };

        input = {
          keyboard = {
            repeat-delay = 250;
            repeat-rate = 20;

            xkb = {
              #layout = "fi,us(colemak_dh_iso)";
              layout = "fi";
              #variant = ",colemak_dh_iso";
              options = "caps:escape";
              #options = "caps:swapescape,caps:swapescape,grp:alt_shift_toggle";
            };
          };

          touchpad = {
            tap = { };
            dwt = { };
            dwtp = { };
            natural-scroll = { };
          };

          focus-follows-mouse._props.max-scroll-amount = "1%";
        };

        screenshot-path = "~/Pictures/Screenshots/%Y-%m%dT%H:%M:%S.png";

        _children = lib.mapAttrsToList (name: output: {
          output = output // {
            _args = [ name ];
          };
        }) outputs;

        layout = {
          focus-ring.width = 1;

          center-focused-column = "never";

          border = {
            off = { };
            width = 1;
          };
          struts = {
            left = 0;
            right = 0;
            top = 0;
            bottom = 0;
          };

          gaps = 2;

          # Empty: windows pick their initial width (niri's default is 0.5).
          default-column-width = { };
        };

        animations.slowdown = 0.6;

        spawn-at-startup = [ "${wallpaperScript}" ];

        xwayland-satellite.path = lib.getExe pkgs.xwayland-satellite;

        binds =
          let
            playerctl = "${pkgs.playerctl}/bin/playerctl";
            wpctl = "${pkgs.wireplumber}/bin/wpctl";
            blmgr = "${osConfig.lajp.hardware.backlight.package}/bin/blmgr";
          in
          {
            "XF86AudioMute".spawn = [
              wpctl
              "set-mute"
              "@DEFAULT_AUDIO_SINK@"
              "toggle"
            ];
            "XF86AudioMicMute".spawn = [
              wpctl
              "set-mute"
              "@DEFAULT_AUDIO_SOURCE@"
              "toggle"
            ];
            "XF86AudioRaiseVolume".spawn = [
              wpctl
              "set-volume"
              "@DEFAULT_AUDIO_SINK@"
              "5%+"
            ];
            "XF86AudioLowerVolume".spawn = [
              wpctl
              "set-volume"
              "@DEFAULT_AUDIO_SINK@"
              "5%-"
            ];

            "Mod+Shift+Space".toggle-window-floating = { };

            "Mod+P".spawn = [
              playerctl
              "play-pause"
            ];
            "Mod+Left".spawn = [
              playerctl
              "previous"
            ];
            "Mod+Right".spawn = [
              playerctl
              "next"
            ];

            "XF86MonBrightnessUp".spawn = [
              blmgr
              "+5%"
            ];
            "XF86MonBrightnessDown".spawn = [
              blmgr
              "-5%"
            ];

            "Mod+Return".spawn = [ "${pkgs.alacritty}/bin/alacritty" ];
            "Mod+W".spawn = [ "${pkgs.firefox}/bin/firefox" ];

            "Print".screenshot-screen = { };
            "Mod+Shift+Alt+S".screenshot-window = { };
            "Mod+Shift+S".screenshot = { };
            "Mod+D".spawn = [ "${pkgs.fuzzel}/bin/fuzzel" ];
            "Mod+Alt+L".spawn = [ "${pkgs.swaylock}/bin/swaylock" ];
            "Mod+Shift+E".quit = { };

            "Mod+Q".close-window = { };
            "Mod+S".switch-preset-column-width = { };
            "Mod+F".maximize-column = { };
            "Mod+Shift+F".fullscreen-window = { };

            "Mod+Comma".consume-window-into-column = { };
            "Mod+Period".expel-window-from-column = { };
            "Mod+C".center-column = { };

            "Mod+Minus".set-column-width = "-10%";
            "Mod+Plus".set-column-width = "+10%";
            "Mod+Shift+Minus".set-window-height = "-10%";
            "Mod+Shift+Plus".set-window-height = "+10%";

            "Mod+H".focus-column-left = { };
            "Mod+L".focus-column-right = { };
            "Mod+J".focus-window-or-workspace-down = { };
            "Mod+K".focus-window-or-workspace-up = { };

            "Mod+Shift+H".move-column-left = { };
            "Mod+Shift+L".move-column-right = { };
            "Mod+Shift+J".move-window-down-or-to-workspace-down = { };
            "Mod+Shift+K".move-window-up-or-to-workspace-up = { };
            "Mod+Tab".focus-workspace-previous = { };

            "Mod+Shift+N".move-column-to-monitor-up = { };
            "Mod+N".focus-monitor-up = { };
            "Mod+Shift+M".move-column-to-monitor-down = { };
            "Mod+M".focus-monitor-down = { };

            "Mod+Shift+odiaeresis".show-hotkey-overlay = { };
          }
          // (lib.attrsets.mergeAttrsList (
            map (x: {
              "Mod+${toString x}".focus-workspace = x;
              "Mod+Shift+${toString x}".move-column-to-workspace = x;
            }) (builtins.genList (x: x + 1) 9)
          ));
      };
    };

    systemd.user.services.backup-wallpaper-swap = mkIf backupNotifyEnabled {
      Unit.Description = "Swap wallpaper based on backup state";
      Service = {
        Type = "oneshot";
        ExecStart = "${wallpaperSwapScript}";
        KillMode = "process";
      };
    };

    systemd.user.paths.backup-wallpaper-swap = mkIf backupNotifyEnabled {
      Unit.Description = "Watch backup state for wallpaper changes";
      Path.PathModified = "/var/lib/backup-notify";
      Install.WantedBy = [ "graphical-session.target" ];
    };
  };
}

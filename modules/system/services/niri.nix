{
  pkgs,
  config,
  lib,
  ...
}:
let
  inherit (lib) mkEnableOption mkIf;
  cfg = config.lajp.services.niri;
in
{
  options.lajp.services.niri.enable = mkEnableOption "Enable niri";

  config = mkIf cfg.enable {
    programs.niri = {
      enable = true;
      useNautilus = false;
    };
    security.soteria.enable = true;

    services.greetd =
      let
        session = {
          command = "${pkgs.tuigreet}/bin/tuigreet --time --cmd ${config.programs.niri.package}/bin/niri-session";
          user = "${config.lajp.user.username}";
        };
      in
      {
        enable = true;
        settings = {
          default_session = session;
          initial_session = session;
        };
      };

    security.pam.services.greetd = {
      enableGnomeKeyring = true;
      # 26.11 substacks login here, which would put its pam_u2f first.
      useDefaultRules = lib.mkForce true;
      allowNullPassword = true;
      startSession = true;
      rules = lib.genAttrs [ "auth" "account" "password" "session" ] (_: {
        login.enable = false;
      });
    };

    # Use gtk portal as default, but gnome portal for ScreenCast (provides native niri picker)
    xdg.portal = {
      extraPortals = [
        pkgs.xdg-desktop-portal-gtk
        pkgs.xdg-desktop-portal-gnome
      ];
      config.niri = lib.mkForce {
        default = [ "gtk" ];
        "org.freedesktop.impl.portal.Secret" = [ "gnome-keyring" ];
        "org.freedesktop.impl.portal.ScreenCast" = [ "gnome" ];
        "org.freedesktop.impl.portal.Screenshot" = [ "gnome" ];
      };
    };

    environment.variables = {
      NIXOS_OZONE_WL = "1";
      XDG_CURRENT_DESKTOP = "niri";
      _JAVA_AWT_WM_NONREPARENTING = "1";
    };

    environment.systemPackages = with pkgs; [
      wl-clipboard
      wayland-utils
      libsecret
      swaybg
    ];
  };
}

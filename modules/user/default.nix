{
  osConfig,
  pkgs,
  inputs,
  ...
}:
let
  inherit (osConfig.lajp.user) username homeDirectory;
in
{
  imports = [
    ./programs
    ./services
    ./accounts.nix
  ];

  programs.home-manager.enable = true;

  home = {
    inherit username homeDirectory;

    packages = [ pkgs.xdg-utils ];
    stateVersion = "24.05";

    pointerCursor = {
      enable = true;
      gtk.enable = true;
      package = pkgs.vanilla-dmz;
      name = "Vanilla-DMZ";
    };
  };

  xdg = {
    enable = true;
    mimeApps.enable = true;

    userDirs = {
      enable = true;
      createDirectories = true;
      setSessionVariables = true;
      desktop = null;
      publicShare = null;
      templates = null;
    };
  };

  xsession.initExtra = "xset r rate 250 20";

  nix = {
    registry.nixpkgs.flake = inputs.nixpkgs;

    settings = {
      trusted-substituters = [
        "https://cache.nixos.org"
        "https://nix-community.cachix.org"
        "https://cache.lajp.fi/ci"
      ];
      trusted-public-keys = [
        "cache.nixos.org-1:6NCHdD59X431o0gWypbMrAURkbJ16ZPMQFGspcDShjY="
        "nix-community.cachix.org-1:mB9FSh9qf2dCimDSUo8Zy7bkq5CX+/rkCWyvRCYg3Fs="
        "ci:fG/GRrrn1uwTbX0GatXyeJRYIfIroD27dK5QAz7n64E="
      ];
    };
  };
}

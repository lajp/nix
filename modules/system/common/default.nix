{
  pkgs,
  inputs,
  config,
  lib,
  ...
}:
let
  inherit (config.lajp.core) server;
  inherit (lib) mkIf;
in
{
  imports = [
    ./user.nix
  ];

  nix = {
    # Servers get a new generation almost every night (auto-upgrade), and each
    # nixpkgs bump is a near-full new closure, so keep them for a shorter time.
    gc = {
      automatic = true;
      dates = if server then "daily" else "weekly";
      options = "--delete-older-than ${if server then "7d" else "14d"}";
    };

    registry.nixpkgs.flake = inputs.nixpkgs;

    settings = {
      trusted-users = [ "@wheel" ];
      experimental-features = [
        "nix-command"
        "flakes"
      ];
      auto-optimise-store = true;
      substituters = [
        "https://nix-community.cachix.org"
        "https://cache.lajp.fi/ci"
      ];
      trusted-public-keys = [
        "nix-community.cachix.org-1:mB9FSh9qf2dCimDSUo8Zy7bkq5CX+/rkCWyvRCYg3Fs="
        "ci:fG/GRrrn1uwTbX0GatXyeJRYIfIroD27dK5QAz7n64E="
      ];
    };

    distributedBuilds = true;

    buildMachines = [
      #{
      #  hostName = "192.168.178.114";
      #  #system = "x86_64-linux";
      #  systems = [
      #    "x86_64-linux"
      #    "aarch64-linux"
      #  ];
      #  protocol = "ssh-ng";
      #  maxJobs = 48;
      #  speedFactor = 2;
      #  supportedFeatures = [
      #    "benchmark"
      #    "big-parallel"
      #  ];
      #  sshUser = "luukas";
      #  sshKey = "/home/lajp/.ssh/id_ed25519";
      #}
    ];

    extraOptions = ''
      builders-use-substitutes = true
    '';
  };

  nixpkgs = {
    overlays = [
      (import ../../../pkgs/default.nix)
      inputs.nur.overlays.default
      inputs.nix-minecraft.overlay
    ];
    config.allowUnfree = true;
  };

  networking.firewall.enable = true;

  time.timeZone = lib.mkDefault "Europe/Helsinki";

  i18n.defaultLocale = lib.mkDefault "en_US.UTF-8";
  console = {
    font = "Lat2-Terminus16";
    keyMap = "fi";
  };

  boot.tmp.cleanOnBoot = true;

  programs.fuse.enable = true;

  # NGINX2Root escalates from the nginx worker to root through a kernel SCTP
  # bug, reached by autoloading the module from an unprivileged socket(). No
  # host here uses kernel SCTP, so refuse to load it at all ("blacklist" only
  # stops alias autoloading; "install" also stops explicit/dependency loads).
  # Applies on switch, but doesn't unload an sctp that is already loaded
  # (check `lsmod | grep sctp`; `rmmod sctp` or reboot).
  boot.blacklistedKernelModules = [ "sctp" ];
  boot.extraModprobeConfig = ''
    install sctp ${pkgs.coreutils}/bin/false
  '';

  # journald defaults to 10% of the filesystem (up to 4G)
  services.journald.settings.Journal.SystemMaxUse = mkIf server "1G";

  systemd.tmpfiles.rules = [
    "L+ /bin/bash - - - - ${pkgs.bash}/bin/bash"
  ];

  environment.systemPackages = with pkgs; [
    neovim
    wget
    git
    rsync
    htop-vim
    killall
    fd
    gnupg
    man-pages
    man-pages-posix

    inputs.agenix.packages.${pkgs.stdenv.hostPlatform.system}.default
  ];

  documentation.man.cache.enable = false;

  # NOTE: On servers we'll use gpg agent forwarding
  # so we don't want the agent to overwrite the socket
  programs.gnupg.agent.settings.no-autostart = mkIf server true;

  programs.tmux = {
    enable = true;
    # It's beneficial to be able to nest tmux sessions
    shortcut = if config.lajp.core.server then "b" else "Space";
    keyMode = "vi";
    baseIndex = 1;
    clock24 = true;
    extraConfig = ''
      set -g mouse off
      set -g theme terminal
    '';
  };

  environment.variables.EDITOR = "nvim";
}

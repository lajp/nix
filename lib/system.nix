{
  inputs,
  user,
  ...
}:
let
  inherit (inputs.nixpkgs.lib) nixosSystem;
in
{
  mkHost =
    {
      system ? "x86_64-linux",
      systemConfig,
      userConfig ? { },
      extraModules ? [ ],
    }:
    let
      inherit (systemConfig.core) hostname;
      pkgs-unstable = import inputs.nixpkgs-unstable {
        inherit system;
        config.allowUnfree = true;
      };
      pkgs-nur = inputs.nur.legacyPackages.${system};
    in
    nixosSystem {
      inherit system;

      specialArgs = {
        inherit inputs pkgs-unstable pkgs-nur;
      };

      modules = [
        (
          { config, lib, ... }:
          let
            inherit (config.lajp.user) username;
            inherit (config.lajp.core) server;
            inherit (lib) mkIf;
          in
          {
            imports = [
              ../hosts/${hostname}
              ../modules/system
            ];

            nixpkgs.hostPlatform = lib.mkDefault system;

            networking.hostName = hostname;

            # Lets auto-upgrade tell pushed builds apart from unpushed or dirty ones.
            system.configurationRevision = inputs.self.rev or inputs.self.dirtyRev or null;

            lajp = systemConfig;

            security.sudo = mkIf server { wheelNeedsPassword = false; };

            home-manager = mkIf (!server) {
              useGlobalPkgs = true;
              useUserPackages = true;
              extraSpecialArgs = {
                inherit inputs pkgs-unstable pkgs-nur;
              };
              users.${username} = user.mkConfig { inherit userConfig; };
            };
          }
        )

        inputs.home-manager.nixosModules.home-manager
        inputs.agenix.nixosModules.default
        inputs.agenix-rekey.nixosModules.default
        inputs.stylix.nixosModules.stylix

        (
          { config, ... }:
          {
            age.rekey = {
              masterIdentities = [
                {
                  identity = "${../yubikey-master.pub}";
                  pubkey = "age1yubikey1qgg672mrx7l3qgqqzvvsqwj76rlqjmktmsnl9qzaf0z7pqjlja0pz7hxkg7";
                }
              ];
              storageMode = "local";
              localStorageDir = ../. + "/secrets/rekeyed/${config.networking.hostName}";
            };
          }
        )
      ]
      ++ extraModules;
    };
}

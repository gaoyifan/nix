{
  inputs,
  username,
  nixpkgs,
  overlay,
  mkHomeManagerBackupCommand,
  home-manager,
  nix-darwin,
  ...
}: {
  darwinConfigurations =
    nixpkgs.lib.genAttrs [
      "yifans-mba-2022"
      "yifans-mac-studio"
      "default"
    ] (
      hostname:
        nix-darwin.lib.darwinSystem {
          specialArgs = {inherit inputs username;};
          modules =
            [
              {
                networking.hostName = nixpkgs.lib.mkIf (hostname != "default") hostname;
                # Manage the MacBook's display name together with its hostnames.
                networking.computerName = nixpkgs.lib.mkIf (hostname == "yifans-mba-2022") hostname;
                nixpkgs.hostPlatform = "aarch64-darwin";
                nixpkgs.overlays = [overlay];
                nixpkgs.config.allowUnfree = true;
              }
              ../darwin/configuration.nix
              ../darwin/auto-pause-cemu.nix
              home-manager.darwinModules.home-manager
              ({pkgs, ...}: {
                home-manager = {
                  useGlobalPkgs = true;
                  useUserPackages = true;
                  backupCommand = mkHomeManagerBackupCommand pkgs;
                  extraSpecialArgs = {
                    inherit inputs;
                    darwinHost = hostname;
                  };
                  users.${username} = {
                    imports = [../home-manager];
                    services.mutagen.dotfileSync.syncCodexSessions = builtins.elem hostname [
                      "yifans-mba-2022"
                      "yifans-mac-studio"
                    ];
                  };
                };
              })
            ]
            ++ nixpkgs.lib.optional (hostname == "yifans-mac-studio") ../darwin/whisper-server.nix;
        }
    )
    // {
      Hackintosh = inputs.nix-darwin-intel.lib.darwinSystem {
        specialArgs = {inherit inputs username;};
        modules = [
          {
            nixpkgs.hostPlatform = "x86_64-darwin";
            # Hide Nixpkgs's throwing EOL placeholder from lazy CLI discovery.
            nixpkgs.overlays = [
              (final: prev: {
                copilot-cli = null;
                inherit (overlay final prev) icloud-photos-export-app osxphotos nix-output-monitor;
              })
            ];
          }
          ../darwin/hackintosh.nix
          inputs.home-manager-intel.darwinModules.home-manager
          ({pkgs, ...}: {
            home-manager = {
              useGlobalPkgs = true;
              useUserPackages = true;
              backupCommand = mkHomeManagerBackupCommand pkgs;
              extraSpecialArgs = {
                inherit inputs username;
                darwinHost = "Hackintosh";
              };
              users.${username}.imports = [../home-manager/hackintosh.nix];
            };
          })
        ];
      };
    };
}

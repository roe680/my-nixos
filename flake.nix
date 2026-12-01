{
  description = "NixOS + Home Manager configuration";
  inputs = {

    nix-gaming.url = "github:fufexan/nix-gaming";
    niri.url = "github:sodiboo/niri-flake";
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-24.11";
    nixpkgs-unstable.url = "github:NixOS/nixpkgs/nixos-unstable";
    microchip = {
      url = "github:cormacc/nix-microchip";
      inputs.nixpkgs.follows = "nixpkgs-unstable";
    };
    nix-hazkey = {
      url = "github:aster-void/nix-hazkey";
      inputs.nixpkgs.follows = "nixpkgs-unstable";
    };
    noctalia-greeter = {
      url = "github:noctalia-dev/noctalia-greeter";
      inputs.nixpkgs.follows = "nixpkgs-unstable";
    };
    home-manager = {
      url = "github:nix-community/home-manager";
      inputs.nixpkgs.follows = "nixpkgs-unstable";
    };
    impermanence = {
      url = "github:nix-community/impermanence";
      inputs.nixpkgs.follows = "nixpkgs-unstable";
      inputs.home-manager.follows = "home-manager";
    };
    agenix = {
      url = "github:ryantm/agenix";
      inputs.nixpkgs.follows = "nixpkgs-unstable";
    };
    zen-browser = {
      url = "github:0xc000022070/zen-browser-flake";
      inputs.nixpkgs.follows = "nixpkgs-unstable";
    };
    speaker-tuning-to-easyeffects = {
      url = "github:antoinecellerier/speaker-tuning-to-easyeffects/v2026.11.1";
      flake = false;
    };
    xdg-portal-termfilepickers = {
      url = "github:Guekka/xdg-desktop-portal-termfilepickers"; # ← ここを修正
      inputs.nixpkgs.follows = "nixpkgs-unstable";
    };
    quickshell = {
      url = "github:outfoxxed/quickshell";
      inputs.nixpkgs.follows = "nixpkgs-unstable";
    };
    noctalia = {
      url = "github:noctalia-dev/noctalia";
      inputs.nixpkgs.follows = "nixpkgs-unstable";
    };
    zjstatus = {
      url = "github:dj95/zjstatus";
    };
  };
  outputs =
    {
      nixpkgs,
      nixpkgs-unstable,
      home-manager,
      agenix,
      zjstatus,
      ...
    }@inputs:
    let
      system = "x86_64-linux";
      machineSettings = import ./machine-settings.nix;
      hostname = machineSettings.hostname or "nixos";
      username = machineSettings.username or "roe";
      overlays = with inputs; [
        microchip.overlays.default
        (_: prev: {
          zjstatus = zjstatus.packages.${prev.stdenv.hostPlatform.system}.default;
        })
      ];
      pkgs-stable = import nixpkgs {
        inherit system overlays;
        config.allowUnfree = true;
      };
    in
    {
      homeManagerModules = {
        dmmgameplayer = import ./modules/home/dmmgameplayer.nix;
        speaker-tuning =
          moduleArgs: import ./modules/home/speaker-tuning.nix (moduleArgs // { inherit inputs; });
      };

      nixosConfigurations.${hostname} = nixpkgs-unstable.lib.nixosSystem {
        inherit system;
        specialArgs = {
          inherit
            inputs
            pkgs-stable
            machineSettings
            username
            hostname
            ;
        };
        modules = [
          ./configuration.nix
          {
            nixpkgs.overlays = overlays ++ [
              (_: prev: {
                linuxPackages_zen = prev.linuxPackages_zen.extend (
                  kernelFinal: kernelPrev: {
                    v4l2loopback = kernelPrev.v4l2loopback.overrideAttrs (old: {
                      postInstall = (old.postInstall or "") + ''
                        rm -f "$out/lib/modules/${kernelFinal.kernel.modDirVersion}"/modules.*
                      '';
                    });
                  }
                );
              })
            ];
          }
          home-manager.nixosModules.home-manager
          {
            home-manager = {
              backupFileExtension = "backup";
              useGlobalPkgs = true;
              sharedModules = [
                inputs.niri.homeModules.niri
                inputs.noctalia.homeModules.default
              ];
              useUserPackages = true;
              extraSpecialArgs = {
                inherit inputs machineSettings username;
              };
              users.${username} = import ./home;
            };
          }
          agenix.nixosModules.default
          inputs.nix-hazkey.nixosModules.hazkey
        ];
      };
    };
}

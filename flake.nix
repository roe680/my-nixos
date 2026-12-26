{
  nixConfig = {
    extra-substituters = [ "https://nyx-cache.chaotic.cx/" ];
    extra-trusted-public-keys = [
      "nyx-cache.chaotic.cx:dJxTrgMC3V3cFfyIiBQDQorG6k1LsqurH/srpMSq7qk="
    ];
  };

  description = "NixOS + Home Manager configuration";
  inputs = {

    nix-gaming.url = "github:fufexan/nix-gaming";
    niri.url = "github:sodiboo/niri-flake";
    lanzaboote = {
      url = "github:nix-community/lanzaboote/v1.2.0";
      inputs.nixpkgs.follows = "nixpkgs-unstable";
    };
    bt-dualboot-sync = {
      url = "github:Dm1stry/bt-dualboot-sync/c24fb451c120d4cc0675a0d2dd33d0a3a6e9de1a";
      flake = false;
    };
    nixpkgs-unstable.url = "github:NixOS/nixpkgs/nixos-unstable";
    nix-index-database = {
      url = "github:nix-community/nix-index-database";
      inputs.nixpkgs.follows = "nixpkgs-unstable";
    };
    chaotic.url = "github:chaotic-cx/nyx/nyxpkgs-unstable";
    microchip = {
      url = "github:cormacc/nix-microchip";
      inputs.nixpkgs.follows = "nixpkgs-unstable";
    };
    nixos-hardware = {
      url = "github:NixOS/nixos-hardware";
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
      url = "github:Guekka/xdg-desktop-portal-termfilepickers";
      inputs.nixpkgs.follows = "nixpkgs-unstable";
    };
    quickshell = {
      url = "github:outfoxxed/quickshell";
      inputs.nixpkgs.follows = "nixpkgs-unstable";
    };
    zjstatus = {
      url = "github:dj95/zjstatus";
    };
  };
  outputs =
    {
      nixpkgs-unstable,
      home-manager,
      agenix,
      zjstatus,
      ...
    }@inputs:
    let
      system = "x86_64-linux";
      machineSettings = import ./hosts/nixos/machine-settings.nix;
      hostname = machineSettings.hostname or "nixos";
      username = machineSettings.username or "roe";
      overlays = with inputs; [
        microchip.overlays.default
        (_: prev:
          let
            mplabX = prev.mplab-x.override {
              xc-cli = prev.xc-cli.override {
                compilers = with prev; [ xc8 xc16 xc32 xc-dsc ];
                ideVersion = prev.mplab-x-unwrapped.version;
              };
            };
          in
          {
            # Clang 23 removed this Skia intrinsic; use the upstream Clang fix.
            skia-aseprite = prev.skia-aseprite.overrideAttrs (old: {
              postPatch = (old.postPatch or "") + ''
                substituteInPlace modules/skcms/src/Transform_inl.h \
                  --replace-fail \
                    '    return __builtin_ia32_vcvtph2ps256((I16)half);' \
                    '#if defined(__clang__) && __clang_major__ >= 15
                    typedef _Float16 __attribute__((vector_size(16))) F16;
                    return __builtin_convertvector((F16)half, F);
                #else
                    return __builtin_ia32_vcvtph2ps256((I16)half);
                #endif // defined(__clang__) && __clang_major__ >= 15'
              '';
            });

            # nix-du 1.2.4 integration tests invoke nix-build from a sandboxed
            # test helper and fail with ENOENT in this toolchain. The package itself
            # builds normally, so skip the broken upstream test suite.
            nix-du = prev.nix-du.overrideAttrs (_old: {
              doCheck = false;
            });

            # Ollama's Vulkan runner invokes CMake FetchContent for shaderc
            # during the build. This upstream download cannot run in Nix's
            # network-isolated sandbox. Keep the exception scoped to this
            # derivation and provide the Nix CA bundle for HTTPS verification.
            ollama-vulkan = prev.ollama-vulkan.overrideAttrs (old: {
              __noChroot = true;
              nativeBuildInputs = (old.nativeBuildInputs or [ ]) ++ [ prev.cacert prev.python3 ];
            });

            # MPLAB X is an X11/Java desktop application; bundle XC toolchains
            # and work around Java AWT reparenting issues under Niri's XWayland.
            mplab-x = prev.symlinkJoin {
              name = "mplab-x";
              paths = [ mplabX ];
              postBuild = ''
                rm "$out/bin/mplab_ide"
                ln -s ${
                  prev.writeShellApplication {
                    name = "mplab_ide";
                    runtimeInputs = [ prev.coreutils prev.gnugrep ];
                    text = ''
                      export QT_QPA_PLATFORM=xcb
                      export GDK_BACKEND=x11
                      export _JAVA_AWT_WM_NONREPARENTING=1
                      exec ${mplabX}/bin/mplab_ide "$@"
                    '';
                  }
                }/bin/mplab_ide "$out/bin/mplab_ide"
              '';
            };
            zjstatus = zjstatus.packages.${prev.stdenv.hostPlatform.system}.default;
          }
        )
      ];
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
            machineSettings
            username
            hostname
            ;
        };
        modules = [
          ./hosts/nixos/configuration.nix
          { nixpkgs.overlays = overlays; }
          home-manager.nixosModules.home-manager
          {
            home-manager = {
              backupFileExtension = "backup";
              useGlobalPkgs = true;
              sharedModules = [
                inputs.niri.homeModules.niri
              ];
              useUserPackages = true;
              extraSpecialArgs = {
                inherit inputs machineSettings username;
              };
              users.${username} = import ./users/roe/home;
            };
          }
          agenix.nixosModules.default
          inputs.nix-hazkey.nixosModules.hazkey
          inputs.nix-index-database.nixosModules.nix-index
        ]
        ++ nixpkgs-unstable.lib.optionals (system == "x86_64-linux") [
          inputs.chaotic.nixosModules.default
        ];
      };
    };
}

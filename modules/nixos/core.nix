{
  inputs,
  pkgs,
  username,
  ...
}:

{
  boot.kernelPackages =
    if pkgs.stdenv.hostPlatform.isx86_64 then
      pkgs.linuxPackages_cachyos
    else
      pkgs.linuxPackages_latest;

  # ── Nix ────────────────────────────────
  nix = {
    settings = {
      experimental-features = [
        "nix-command"
        "flakes"
      ];
      auto-optimise-store = true;
      trusted-users = [
        "root"
        "@wheel"
      ];
      substituters = [
        "https://cache.nixos.org"
        "https://nix-community.cachix.org"
        "https://nyx-cache.chaotic.cx/"
      ];
      extra-trusted-public-keys = [
        "cache.nixos.org-1:6NCHdD59X431o0gWypbMrAURkbJ16ZPMQFGspcDShjY="
        "nix-community.cachix.org-1:mB9FSh9qf2dCimDSUo8Zy7bkq5CX+/rkCWyvRCYg3Fs="
        "nix-gaming.cachix.org-1:nbjlureqMbRAxR1gJ/f3hxemL9svXaZF/Ees8vCUUs4="
        "nyx-cache.chaotic.cx:dJxTrgMC3V3cFfyIiBQDQorG6k1LsqurH/srpMSq7qk="
      ];

    };

    gc = {
      automatic = true;
      dates = "weekly";
      options = "--delete-older-than 30d";
    };
  };

  nixpkgs.config.allowUnfree = true;

  users.groups.uinput = { };

  services = {
    kanata = {
      enable = true;
      package = pkgs.kanata;
      keyboards.default.config = ''
        (defsrc
          caps
        )

        (deflayer default
          lctl
        )
      '';
    };
    udev.extraRules = ''
      KERNEL=="uinput", GROUP="input", MODE="0660"
    '';
    hazkey = {
      enable = true;
      zenzai.package = inputs.nix-hazkey.packages.${pkgs.stdenv.hostPlatform.system}.zenzai_v3_1-small;
    };
    openssh = {
      enable = true;
      settings.PasswordAuthentication = false;
    };
    gnome.gnome-keyring.enable = true;
    xserver.xkb = {
      layout = "jp";
      model = "jp106";
    };
  };

  console.keyMap = "jp106";

  networking.networkmanager.enable = true;

  i18n = {
    defaultLocale = "ja_JP.UTF-8";
    supportedLocales = [
      "en_US.UTF-8/UTF-8"
      "ja_JP.UTF-8/UTF-8"
    ];
    inputMethod = {
      enable = true;
      type = "fcitx5";
      fcitx5.addons = with pkgs; [
        fcitx5-gtk
        qt6Packages.fcitx5-configtool
      ];
    };
  };

  time.timeZone = "Asia/Tokyo";

  programs = {
    _1password.enable = true;
    _1password-gui = {
      enable = true;
      polkitPolicyOwners = [ username ];
    };
  };

  fonts = {
    enableDefaultPackages = true;
    packages = with pkgs; [
      nerd-fonts.jetbrains-mono
      nerd-fonts.sauce-code-pro
      moralerspace # ← nf版に変更
      udev-gothic-nf
      nerd-fonts.hack
      hackgen-nf-font
      plemoljp-nf
      noto-fonts
      noto-fonts-cjk-sans
      noto-fonts-color-emoji
    ];
    fontconfig = {
      # ← まとめて1つに
      defaultFonts = {
        monospace = [
          "UDEV Gothic 35NF"
          "Noto Sans Mono CJK JP"
        ];
        sansSerif = [ "Noto Sans CJK JP" ];
        serif = [ "Noto Serif CJK JP" ];
      };
      hinting = {
        enable = true;
        style = "slight";
      };
      antialias = true;
      subpixel.rgba = "rgb";
    };
  };
  security = {
    polkit.enable = true;
    pam.services.login.enableGnomeKeyring = true;
  };
}

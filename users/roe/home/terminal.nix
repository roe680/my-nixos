{
  config,
  pkgs,
  inputs,
  home,
  ...
}:

{
  xdg.terminal-exec = {
    enable = true;
    settings.default = [ "footclient.desktop" ];
  };

  home.sessionVariables.TERMINAL = "footclient";

  programs.foot = {
    enable = true;
    server.enable = true;

    settings = {
      main = {
        term = "foot";
        shell = "${pkgs.zellij}/bin/zellij";
        font = "UDEV Gothic 35NFLG:style=Medium:size=10.5";
        font-size-adjustment = 1;
      };

      scrollback.lines = 0;
      colors-dark.background = "000109";

      cursor = {
        style = "beam";
        blink = "yes";
      };

      key-bindings = {
        font-increase = "Control+semicolon";
      };
    };
  };

  programs.alacritty = {
    enable = true;
    settings = {
      # 環境変数
      env.TERM = "xterm-256color";

      # ウィンドウ設定
      window = {
        opacity = 0.95;
        decorations = "None"; # バーが必要な場合はFull、不要ならNone
      };

      # フォント設定
      font = {
        size = 10.5;
        normal = {
          family = "UDEV Gothic 35NF"; # Hack Nerd Fontからこちらに統合
          style = "Medium";
        };
      };

      # カーソル設定 (バー形状)
      cursor = {
        style = {
          shape = "Beam";
          blinking = "On";
        };
      };

      # スクロール設定 (Zellijに任せるため0)
      scrolling.history = 0;

      terminal.shell = {
        program = "zellij";
      };

      # キーバインド
      keyboard.bindings = [
        {
          key = "Semicolon";
          mods = "Control";
          action = "IncreaseFontSize";
        }
      ];

      # カラー設定
      colors.primary = {
        background = "#000109";
      };
    };
  };

  programs.nushell = {
    enable = true;
    extraConfig = ''
        $env.config.show_banner = false
          # config.nu に自動で追記される設定
      use "${config.home.homeDirectory}/.config/nushell/scripts/mod.nu" *
    '';
  };

  programs.starship = {
    enable = true;
    enableNushellIntegration = true;
    settings = {
      add_newline = false;
      format = "$directory$git_branch$git_status$nix_shell$character";
      character = {
        success_symbol = "[❯](green)";
        error_symbol = "[❯](red)";
      };
    };
  };

  programs.carapace = {
    enable = true;
    enableNushellIntegration = true;
  };

  programs.atuin = {
    enable = true;
    enableNushellIntegration = true;
    settings = {
      style = "compact";
      search_mode = "fuzzy";
      filter_mode = "directory";
    };
  };

  programs.zoxide = {
    enable = true;
    enableNushellIntegration = true;
  };

  programs.direnv = {
    enable = true;
    enableNushellIntegration = true;
    nix-direnv.enable = true;
  };

  home.packages = with pkgs; [ nix-direnv ];
}

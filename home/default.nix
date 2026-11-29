{
  config,
  lib,
  pkgs,
  username,
  ...
}:
let
  sessionStartup = pkgs.writeShellScriptBin "session-startup" ''
    case "''${1:-}" in
      --cosmic|--mango|--wayfire) ;;
      *)
      ${pkgs.dbus}/bin/dbus-update-activation-environment --systemd WAYLAND_DISPLAY XDG_CURRENT_DESKTOP
      ;;
    esac
    if [ "''${1:-}" != "--cosmic" ]; then
      ${pkgs.kdePackages.polkit-kde-agent-1}/libexec/polkit-kde-authentication-agent-1 &
      noctalia &
    fi
    ${pkgs.xhost}/bin/xhost +SI:localuser:root
    ${pkgs.rclone}/bin/rclone mount icloud: "$HOME/icloud_photo" --vfs-cache-mode writes &
    ${pkgs.rclone}/bin/rclone mount 66: "$HOME/icloud_drive" --vfs-cache-mode writes &
    ${pkgs.rclone}/bin/rclone mount roe-google-drive: "$HOME/gdrive_folder" --vfs-cache-mode writes &
    ${pkgs.rclone}/bin/rclone mount roe-google-photo: "$HOME/gphoto_folder" --vfs-cache-mode writes &
  '';
in

{
  imports = [
    ./kicad.nix
    ./neovim.nix
    ./zellij.nix
    ./walker.nix
    ./terminal.nix
    ./niri.nix
    ./editors.nix
    ./cli-tools.nix
    ./development.nix
    ./apps.nix
    ./noctalia.nix
    ../templates/home/rust.nix
  ];

  home.packages = [ sessionStartup ];

  home = {
    inherit username;
    homeDirectory = "/home/${username}";
    stateVersion = "24.11";
  };

  xdg = {
    configFile = {
      "autostart/session-startup.desktop".text = ''
        [Desktop Entry]
        Type=Application
        Name=Desktop session startup
        Exec=${sessionStartup}/bin/session-startup --cosmic
        OnlyShowIn=COSMIC;
        X-GNOME-Autostart-enabled=true
      '';
      "mango/config.conf".text =
        builtins.readFile "${pkgs.mango}/etc/mango/config.conf"
        + "\nexec-once=${sessionStartup}/bin/session-startup --mango\n";
    };

    desktopEntries.dmmgameplayer-uri = {
      name = "DMMGamePlayer URI Handler";
      exec = "${config.home.homeDirectory}/.local/bin/dmmgameplayer-uri %u";
      type = "Application";
      terminal = false;
      noDisplay = true;
      mimeType = [
        "x-scheme-handler/dmmgameplayer"
      ];
    };

    mimeApps = {
      enable = true;
      defaultApplications = {
        "x-scheme-handler/dmmgameplayer" = "dmmgameplayer-uri.desktop";
      };
    };
    enable = true;
    userDirs = {
      enable = true;
      setSessionVariables = true;
    };
  };

  wayland.windowManager.hyprland = {
    enable = true;
    configType = "hyprlang";
    settings.exec-once = [ "${sessionStartup}/bin/session-startup" ];
  };

  wayland.windowManager.wayfire = {
    enable = true;
    wf-shell.enable = true;
    settings = {
      core.plugins = lib.mkForce (
        "alpha animate autostart command cube decoration expo fast-switcher foreign-toplevel "
        + "grid gtk-shell idle invert move oswitch place resize session-lock shortcuts-inhibit "
        + "switcher vswitch wayfire-shell window-rules wm-actions wobbly wrot zoom"
      );
      autostart = {
        autostart_wf_shell = true;
        session_startup = "${sessionStartup}/bin/session-startup --wayfire";
      };
    };
  };

  programs.home-manager.enable = true;
  programs.nushell.loadSessionVariables = false;
}

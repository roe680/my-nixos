{
  config,
  lib,
  pkgs,
  username,
  ...
}:
let
  noctalia = "${config.programs.noctalia.package}/bin/noctalia";
  noctaliaLauncher = "${noctalia} msg panel-toggle launcher";
  ghostty = "${config.programs.ghostty.package}/bin/ghostty";
  swaylock = "${pkgs.swaylock}/bin/swaylock";
  workspaceNumbers = map toString (lib.range 1 9);
  mangoKeybinds = [
    "bind=SUPER,q,killclient,"
    "bind=SUPER+SHIFT,e,quit"
    "bind=SUPER+Alt,l,spawn,${swaylock}"
    "bind=SUPER,h,focusdir,left"
    "bind=SUPER,j,focusdir,down"
    "bind=SUPER,k,focusdir,up"
    "bind=SUPER,l,focusdir,right"
    "bind=SUPER+SHIFT,h,move_client,left"
    "bind=SUPER+SHIFT,j,move_client,down"
    "bind=SUPER+SHIFT,k,move_client,up"
    "bind=SUPER+SHIFT,l,move_client,right"
    "bind=SUPER,v,togglefloating,"
    "bind=SUPER,f,togglemaximizescreen,0"
    "bind=SUPER+SHIFT,f,togglefullscreen,"
  ]
  ++ lib.concatMap (number: [
    "bind=SUPER,${number},view,${number},0"
    "bind=SUPER+SHIFT,${number},tag,${number},0"
  ]) workspaceNumbers;
  hyprlandBind = key: dispatcher: {
    _args = [
      key
      (lib.generators.mkLuaInline dispatcher)
    ];
  };
  hyprlandExecBind = key: command: hyprlandBind key "hl.dsp.exec_cmd(${builtins.toJSON command})";
  hyprlandBinds = [
    (hyprlandExecBind "SUPER + T" "${ghostty} +new-window")
    (hyprlandExecBind "SUPER + D" noctaliaLauncher)
    (hyprlandBind "SUPER + Q" "hl.dsp.window.close()")
    (hyprlandBind "SUPER + SHIFT + E" "hl.dsp.exit()")
    (hyprlandExecBind "SUPER + ALT + L" swaylock)
    (hyprlandBind "SUPER + H" ''hl.dsp.focus({ direction = "left" })'')
    (hyprlandBind "SUPER + J" ''hl.dsp.focus({ direction = "down" })'')
    (hyprlandBind "SUPER + K" ''hl.dsp.focus({ direction = "up" })'')
    (hyprlandBind "SUPER + L" ''hl.dsp.focus({ direction = "right" })'')
    (hyprlandBind "SUPER + SHIFT + H" ''hl.dsp.window.move({ direction = "left" })'')
    (hyprlandBind "SUPER + SHIFT + J" ''hl.dsp.window.move({ direction = "down" })'')
    (hyprlandBind "SUPER + SHIFT + K" ''hl.dsp.window.move({ direction = "up" })'')
    (hyprlandBind "SUPER + SHIFT + L" ''hl.dsp.window.move({ direction = "right" })'')
    (hyprlandBind "SUPER + V" ''hl.dsp.window.float({ action = "toggle" })'')
    (hyprlandBind "SUPER + F" ''hl.dsp.window.fullscreen({ action = "toggle", mode = "maximized" })'')
    (hyprlandBind "SUPER + SHIFT + F" ''hl.dsp.window.fullscreen({ action = "toggle", mode = "fullscreen" })'')
  ]
  ++ lib.concatMap (number: [
    (hyprlandBind "SUPER + ${number}" "hl.dsp.focus({ workspace = ${number} })")
    (hyprlandBind "SUPER + SHIFT + ${number}" "hl.dsp.window.move({ workspace = ${number} })")
  ]) workspaceNumbers;
  wayfireWorkspaceBinds = builtins.listToAttrs (
    lib.concatMap (number: [
      {
        name = "binding_${number}";
        value = "<super> KEY_${number}";
      }
      {
        name = "with_win_${number}";
        value = "<super> <shift> KEY_${number}";
      }
    ]) workspaceNumbers
  );
  sessionStartup = pkgs.writeShellScriptBin "session-startup" ''
    case "''${1:-}" in
      --cosmic|--mango|--wayfire) ;;
      *)
      ${pkgs.dbus}/bin/dbus-update-activation-environment --systemd WAYLAND_DISPLAY XDG_CURRENT_DESKTOP
      ;;
    esac
    if [ "''${1:-}" != "--cosmic" ]; then
      ${pkgs.kdePackages.polkit-kde-agent-1}/libexec/polkit-kde-authentication-agent-1 &
      ${noctalia} &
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

  home.packages = [
    sessionStartup
    pkgs.swaylock
  ];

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
        builtins.replaceStrings
          [
            "xkb_rules_layout=us"
            "bind=Alt,space,spawn,rofi -show drun"
            "bind=Alt,Return,spawn,foot"
          ]
          [
            "xkb_rules_layout=jp"
            "bind=SUPER,d,spawn,${noctaliaLauncher}"
            "bind=SUPER,t,spawn,${ghostty} +new-window"
          ]
          (builtins.readFile "${pkgs.mango}/etc/mango/config.conf")
        + "\n"
        + lib.concatStringsSep "\n" mangoKeybinds
        + "\nexec_once=${sessionStartup}/bin/session-startup --mango\n";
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
    configType = "lua";
    settings = {
      config.input.kb_layout = "jp";
      bind = hyprlandBinds;
      on = [
        {
          _args = [
            "hyprland.start"
            (lib.generators.mkLuaInline ''
              function()
                hl.exec_cmd(${builtins.toJSON "${sessionStartup}/bin/session-startup"})
              end
            '')
          ];
        }
      ];
    };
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
      input.xkb_layout = "jp";
      core.close_top_view = "<super> KEY_Q";
      core.exit = "<super> <shift> KEY_E";
      expo.toggle = "<super> KEY_O";
      wm-actions = {
        toggle_maximize = "<super> KEY_F";
        toggle_fullscreen = "<super> <shift> KEY_F";
      };
      vswitch = wayfireWorkspaceBinds;
      command = {
        binding_1 = "<super> KEY_T";
        command_1 = "${ghostty} +new-window";
        binding_2 = "<super> KEY_D";
        command_2 = noctaliaLauncher;
        binding_3 = "<super> <alt> KEY_L";
        command_3 = swaylock;
      };
      autostart = {
        autostart_wf_shell = true;
        session_startup = "${sessionStartup}/bin/session-startup --wayfire";
      };
    };
  };

  programs.home-manager.enable = true;
  programs.nushell.loadSessionVariables = false;
}

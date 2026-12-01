{
  config,
  lib,
  pkgs,
  inputs,
  username,
  machineSettings ? { },
  ...
}:
let
  noctalia = "${config.programs.noctalia.package}/bin/noctalia";
  noctaliaMsg = args: "${noctalia} msg ${args}";
  noctaliaLauncher = noctaliaMsg "panel-toggle launcher";
  noctaliaControlCenter = noctaliaMsg "panel-toggle control-center";
  noctaliaSettings = noctaliaMsg "settings-toggle";
  ghostty = "${config.programs.ghostty.package}/bin/ghostty";
  swaylock = "${pkgs.swaylock}/bin/swaylock";
  workspaceNumbers = map toString (lib.range 1 9);
  rcloneMounts =
    if (machineSettings.rcloneMounts or null) == null then
      [
        {
          remote = "icloud:";
          path = "icloud_photo";
        }
        {
          remote = "66:";
          path = "icloud_drive";
        }
        {
          remote = "roe-google-drive:";
          path = "gdrive_folder";
        }
        {
          remote = "roe-google-photo:";
          path = "gphoto_folder";
        }
      ]
    else
      machineSettings.rcloneMounts;
  rcloneMountCommands = lib.concatMapStrings (
    mount:
    let
      remote = lib.escapeShellArg mount.remote;
      path = lib.escapeShellArg mount.path;
    in
    ''
      mkdir -p "$HOME"/${path}
      ${pkgs.rclone}/bin/rclone mount ${remote} "$HOME"/${path} --vfs-cache-mode writes &
    ''
  ) rcloneMounts;
  windowsRoot =
    let
      windows = machineSettings.windows or null;
    in
    if windows == null then "/mnt/windows/Windows" else "${windows.mountPoint}/Windows";
  speakerTuningPython = pkgs.python3.withPackages (
    pythonPackages: with pythonPackages; [
      numpy
      scipy
      rich
      rich-argparse
      argcomplete
    ]
  );
  speakerTuningSetup = pkgs.writeShellScriptBin "speaker-tuning-setup" ''
    set -eu
    converter="${inputs.speaker-tuning-to-easyeffects}/dolby_to_easyeffects.py"
    if [ "$#" -gt 0 ]; then
      exec ${speakerTuningPython}/bin/python "$converter" "$@"
    fi
    windows="${lib.escapeShellArg windowsRoot}"
    if [ ! -d "$windows" ]; then
      echo "Windows directory not found at $windows. Mount the Windows partition or pass a driver path/--windows PATH." >&2
      exit 1
    fi
    exec ${speakerTuningPython}/bin/python "$converter" --windows "$windows" --autoload
  '';

  # ASUS keyboard backlight cycles through off / low / medium / high.
  asusKbdBacklight = pkgs.writeShellScriptBin "asus-kbd-backlight" ''
    set -eu

    dev="asus::kbd_backlight"
    if ! ${pkgs.brightnessctl}/bin/brightnessctl -d "$dev" info >/dev/null 2>&1; then
      exit 0
    fi

    max=$(${pkgs.brightnessctl}/bin/brightnessctl -d "$dev" m)
    current=$(${pkgs.brightnessctl}/bin/brightnessctl -d "$dev" g)
    step=$(( max / 3 ))
    [ "$step" -lt 1 ] && step=1

    case "''${1:-up}" in
      up)
        if [ "$current" -lt "$step" ]; then
          next=$step
        elif [ "$current" -lt $(( step * 2 )) ]; then
          next=$(( step * 2 ))
        elif [ "$current" -lt "$max" ]; then
          next=$max
        else
          next=0
        fi
        ;;
      down)
        if [ "$current" -gt $(( step * 2 )) ]; then
          next=$(( step * 2 ))
        elif [ "$current" -gt "$step" ]; then
          next=$step
        else
          next=0
        fi
        ;;
      *)
        echo "usage: asus-kbd-backlight [up|down]" >&2
        exit 2
        ;;
    esac

    ${pkgs.brightnessctl}/bin/brightnessctl -d "$dev" set "$next" >/dev/null
  '';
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
    "bind=SUPER,space,spawn,${noctaliaLauncher}"
    "bind=SUPER,s,spawn,${noctaliaControlCenter}"
    "bind=SUPER,comma,spawn,${noctaliaSettings}"
    "bind=NONE,XF86AudioRaiseVolume,spawn,${noctaliaMsg "volume-up"}"
    "bind=NONE,XF86AudioLowerVolume,spawn,${noctaliaMsg "volume-down"}"
    "bind=NONE,XF86AudioMute,spawn,${noctaliaMsg "volume-mute"}"
    "bind=NONE,XF86AudioMicMute,spawn,${noctaliaMsg "mic-mute"}"
    "bind=NONE,XF86MonBrightnessUp,spawn,${noctaliaMsg "brightness-up"}"
    "bind=NONE,XF86MonBrightnessDown,spawn,${noctaliaMsg "brightness-down"}"
    "bind=NONE,XF86AudioPlay,spawn,${noctaliaMsg "media toggle"}"
    "bind=NONE,XF86AudioNext,spawn,${noctaliaMsg "media next"}"
    "bind=NONE,XF86AudioPrev,spawn,${noctaliaMsg "media previous"}"
    "bind=NONE,XF86KbdBrightnessUp,spawn,${asusKbdBacklight}/bin/asus-kbd-backlight up"
    "bind=NONE,XF86KbdBrightnessDown,spawn,${asusKbdBacklight}/bin/asus-kbd-backlight down"
    "bind=NONE,Print,spawn,${noctaliaMsg "screenshot-region"}"
    "bind=CTRL,Print,spawn,${noctaliaMsg "screenshot-fullscreen"}"
    "bind=ALT,Print,spawn,${noctaliaMsg "screenshot-window"}"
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
  hyprlandRepeatExecBind = key: command: {
    _args = [
      key
      (lib.generators.mkLuaInline "hl.dsp.exec_cmd(${builtins.toJSON command})")
      {
        repeating = true;
        locked = true;
      }
    ];
  };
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
    (hyprlandExecBind "SUPER + space" noctaliaLauncher)
    (hyprlandExecBind "SUPER + S" noctaliaControlCenter)
    (hyprlandExecBind "SUPER + comma" noctaliaSettings)
    (hyprlandExecBind "Print" (noctaliaMsg "screenshot-region"))
    (hyprlandExecBind "CTRL + Print" (noctaliaMsg "screenshot-fullscreen"))
    (hyprlandExecBind "ALT + Print" (noctaliaMsg "screenshot-window"))
    (hyprlandRepeatExecBind "XF86AudioRaiseVolume" (noctaliaMsg "volume-up"))
    (hyprlandRepeatExecBind "XF86AudioLowerVolume" (noctaliaMsg "volume-down"))
    (hyprlandExecBind "XF86AudioMute" (noctaliaMsg "volume-mute"))
    (hyprlandExecBind "XF86AudioMicMute" (noctaliaMsg "mic-mute"))
    (hyprlandRepeatExecBind "XF86MonBrightnessUp" (noctaliaMsg "brightness-up"))
    (hyprlandRepeatExecBind "XF86MonBrightnessDown" (noctaliaMsg "brightness-down"))
    (hyprlandExecBind "XF86AudioPlay" (noctaliaMsg "media toggle"))
    (hyprlandRepeatExecBind "XF86AudioNext" (noctaliaMsg "media next"))
    (hyprlandRepeatExecBind "XF86AudioPrev" (noctaliaMsg "media previous"))
    (hyprlandRepeatExecBind "XF86KbdBrightnessUp" "${asusKbdBacklight}/bin/asus-kbd-backlight up")
    (hyprlandRepeatExecBind "XF86KbdBrightnessDown" "${asusKbdBacklight}/bin/asus-kbd-backlight down")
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
    ${rcloneMountCommands}
  '';
in

{
  imports = [
    ./kicad.nix
    ./neovim.nix
    ./zellij.nix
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
    speakerTuningSetup
    pkgs.swaylock
    asusKbdBacklight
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
            "layer_animations=1"
            "trackpad_natural_scrolling=0"
            "bind=Alt,space,spawn,rofi -show drun"
            "bind=Alt,Return,spawn,foot"
          ]
          [
            "xkb_rules_layout=jp"
            "layer_animations=0"
            "trackpad_natural_scrolling=1"
            "bind=SUPER,d,spawn,${noctaliaLauncher}"
            "bind=SUPER,t,spawn,${ghostty} +new-window"
          ]
          (builtins.readFile "${pkgs.mango}/etc/mango/config.conf")
        + "\n"
        + lib.concatStringsSep "\n" mangoKeybinds
        + ''

          trackpad_accel_profile=2
          trackpad_accel_speed=0.2
          xkb_rules_model=jp106
          monitor_rule=name:eDP-1,scale:1.25
        ''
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

  home.file.".local/bin/dmmgameplayer-uri" = {
    executable = true;
    text = ''
      #!${pkgs.runtimeShell}
      exec ${pkgs.python3}/bin/python ${../scripts/dmmgameplayer_uri.py} "$@"
    '';
  };

  wayland.windowManager.hyprland = {
    enable = true;
    configType = "lua";
    settings = {
      config = {
        general = {
          gaps_in = 5;
          gaps_out = 10;
          border_size = 2;
          col.active_border = "rgba(7fc8ffff)";
          col.inactive_border = "rgba(505050ff)";
        };
        decoration = {
          rounding = 20;
          rounding_power = 2;
          shadow = {
            enabled = true;
            range = 4;
            render_power = 3;
            color = "0xee1a1a1a";
          };
          blur = {
            enabled = true;
            xray = true;
            size = 3;
            passes = 2;
            vibrancy = 0.1696;
          };
        };
        input = {
          kb_layout = "jp";
          kb_model = "jp106";
          sensitivity = 0.2;
          accel_profile = "adaptive";
          touchpad = {
            natural_scroll = true;
            tap_to_click = true;
            tap_and_drag = true;
            disable_while_typing = true;
            drag_lock = true;
          };
        };
      };
      monitor = {
        output = "eDP-1";
        mode = "preferred";
        scale = 1.25;
      };
      workspace_rule = map (number: {
        workspace = toString number;
        monitor = "eDP-1";
        persistent = true;
      }) workspaceNumbers;
      layer_rule = [
        {
          name = "noctalia-no-anim";
          match.namespace = "^noctalia-(bar-.+|notification|dock|panel|attached-panel|osd|window-switcher)$";
          no_anim = true;
        }
        {
          name = "noctalia-blur";
          match.namespace = "^noctalia-(bar-.+|notification|dock|panel|attached-panel|osd|window-switcher)$";
          ignore_alpha = 0.5;
          blur = true;
          blur_popups = true;
        }
      ];
      window_rule = {
        match.class = "dev.noctalia.Noctalia";
        float = true;
        size = "monitor_w*0.5625 monitor_h*0.85";
      };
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

    # Noctalia replaces wf-shell; do not pull the wf-shell plugin in at all.
    plugins = [ ];

    settings = {
      core.plugins = lib.mkForce (
        "alpha animate autostart command cube decoration expo fast-switcher foreign-toplevel "
        + "grid gtk-shell idle input-method-v1 invert move oswitch place resize session-lock "
        + "shortcuts-inhibit switcher vswitch window-rules wm-actions wobbly wrot zoom"
      );
      input = {
        xkb_layout = "jp";
        xkb_model = "jp106";
        tap_to_click = true;
        tap_and_drag = true;
        natural_scroll = true;
        disable_touchpad_while_typing = true;
        touchpad_accel_profile = "adaptive";
        touchpad_cursor_speed = 0.2;
      };
      "output:eDP-1" = {
        scale = 1.25;
      };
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
        binding_control_center = "<super> KEY_S";
        command_control_center = noctaliaControlCenter;
        binding_settings = "<super> KEY_COMMA";
        command_settings = noctaliaSettings;
        binding_screenshot_region = "KEY_SYSRQ";
        command_screenshot_region = noctaliaMsg "screenshot-region";
        binding_screenshot_fullscreen = "<ctrl> KEY_SYSRQ";
        command_screenshot_fullscreen = noctaliaMsg "screenshot-fullscreen";
        binding_screenshot_window = "<alt> KEY_SYSRQ";
        command_screenshot_window = noctaliaMsg "screenshot-window";
        repeatable_binding_volume_up = "KEY_VOLUMEUP";
        command_volume_up = noctaliaMsg "volume-up";
        repeatable_binding_volume_down = "KEY_VOLUMEDOWN";
        command_volume_down = noctaliaMsg "volume-down";
        binding_volume_mute = "KEY_MUTE";
        command_volume_mute = noctaliaMsg "volume-mute";
        binding_mic_mute = "KEY_MICMUTE";
        command_mic_mute = noctaliaMsg "mic-mute";
        repeatable_binding_brightness_up = "KEY_BRIGHTNESSUP";
        command_brightness_up = noctaliaMsg "brightness-up";
        repeatable_binding_brightness_down = "KEY_BRIGHTNESSDOWN";
        command_brightness_down = noctaliaMsg "brightness-down";
        binding_media_play = "KEY_PLAYPAUSE";
        command_media_play = noctaliaMsg "media toggle";
        repeatable_binding_media_next = "KEY_NEXTSONG";
        command_media_next = noctaliaMsg "media next";
        repeatable_binding_media_previous = "KEY_PREVIOUSSONG";
        command_media_previous = noctaliaMsg "media previous";
        repeatable_binding_kbd_backlight_up = "KEY_KBDILLUMUP";
        command_kbd_backlight_up = "${asusKbdBacklight}/bin/asus-kbd-backlight up";
        repeatable_binding_kbd_backlight_down = "KEY_KBDILLUMDOWN";
        command_kbd_backlight_down = "${asusKbdBacklight}/bin/asus-kbd-backlight down";
      };
      autostart = {
        # Wayfire defaults this to true and would try to spawn wf-panel/wf-background.
        autostart_wf_shell = false;
        session_startup = "${sessionStartup}/bin/session-startup --wayfire";
      };
    };
  };

  programs.home-manager.enable = true;
  programs.nushell.loadSessionVariables = false;
}

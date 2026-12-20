{ config, pkgs, ... }:
{
  programs.noctalia = {
    enable = true;
    package = pkgs.noctalia;
    settings = {
      plugins.enabled = [
        "madmedicnl/niri-workspaces"
      ];

      shell = {
        lang = "ja";
        telemetry_enabled = false;
        clipboard_enabled = true;
        clipboard_keep_from_closed_apps = true;
        clipboard_history_max_entries = 100;
        clipboard_auto_paste = "auto";
        greeter_sync.auto_sync = true;

        animation.enabled = true;
        panel = {
          launcher_placement = "floating";
          launcher_position = "center";
          open_near_click_launcher = false;
          clipboard_placement = "floating";
          clipboard_position = "center";
          open_near_click_clipboard = false;
          control_center_placement = "attached";
          wallpaper_placement = "attached";
          session_placement = "attached";
        };
        launcher = {
          default_view = "recent";
          categories = true;
          sort_by_usage = true;
          providers.panels.prefix = "pan";
        };
      };

      bar = {
        order = [ "widgets" ];
        default.enabled = false;
        widgets = {
          enabled = true;
          position = "bottom";
          compositor_blur = true;
          thickness = 24;
          background_opacity = 0.2;
          margin_edge = 4;
          margin_ends = 20;
          capsule = true;
          start = [
            "workspace-dots"
            "taskbar"
            "tray"
          ];
          center = [
            "group:g2"
            "bar"
          ];
          end = [
            "group:g3"
            "group:g5"
            "bluetooth"
            "group:g4"
            "media"
            "group:g1"
          ];
          capsule_group = [
            {
              id = "g1";
              members = [
                "wallpaper"
                "session"
              ];
              enabled = true;
              accordion = false;
              accordion_direction = "end";
              fill = "surface_container";
              opacity = 0.5;
              padding = 6.0;
            }
            {
              id = "g2";
              members = [
                "date"
                "spacer_2"
                "clock"
              ];
              enabled = true;
              accordion = false;
              accordion_direction = "end";
              fill = "surface_container";
              opacity = 0.5;
              padding = 6.0;
            }
            {
              id = "g3";
              members = [
                "sysmon"
                "temp"
              ];
              enabled = true;
              accordion = false;
              accordion_direction = "end";
              fill = "surface_container";
              opacity = 0.5;
              padding = 6.0;
            }
            {
              id = "g4";
              members = [
                "volume"
                "battery"
                "brightness"
              ];
              enabled = true;
              accordion = false;
              accordion_direction = "end";
              fill = "surface_container";
              opacity = 0.5;
              padding = 6.0;
            }
            {
              id = "g5";
              members = [ "network" ];
              enabled = true;
              accordion = false;
              accordion_direction = "end";
              fill = "surface_container";
              opacity = 0.5;
              padding = 6.0;
            }
          ];
        };
      };

      widget."workspace-dots" = {
        type = "madmedicnl/niri-workspaces:niri-workspaces";
      };

      widget.sysmon = {
        type = "sysmon";
        stat = "cpu_usage";
        visualization = "gauge";
      };

      wallpaper.directory = "${config.home.homeDirectory}/Pictures/Wallpapers";

      dock = {
        enabled = false;
        position = "bottom";
        auto_hide = true;
        active_monitor_only = true;
        reserve_space = false;
        background_opacity = 1.0;
        margin_ends = 4;
        margin_edge = 4;
      };
    };
  };
}

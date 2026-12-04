{ config, pkgs, ... }:
{
  programs.noctalia = {
    enable = true;
    package = pkgs.noctalia;
    settings = {
      shell = {
        lang = "ja";
        telemetry_enabled = false;
        animation.enabled = true;
        panel = {
          launcher_placement = "attached";
          control_center_placement = "attached";
          wallpaper_placement = "attached";
          session_placement = "attached";
        };
        launcher = {
          default_view = "recent";
          categories = true;
          sort_by_usage = true;
        };
      };

      bar = {
        order = [ "default" ];
        widgets.enabled = false;
        default = {
          position = "left";
          enabled = true;
          auto_hide = false;
          reserve_space = true;
          thickness = 48;
          background_opacity = 0.2;
          compositor_blur = true;
          border_width = 0;
          radius = 20;
          margin_ends = 4;
          margin_edge = 4;
          padding = 2;
          widget_spacing = 6;
          capsule = true;
          capsule_opacity = 0.5;
          start = [
            "launcher"
            "clock"
            "sysmon"
            "active_window"
            "media"
          ];
          center = [ "workspaces" ];
          end = [
            "tray"
            "notifications"
            "battery"
            "volume"
            "brightness"
            "control-center"
          ];
        };
      };

      widget.sysmon = {
        type = "sysmon";
        stat = "cpu_usage";
        visualization = "gauge";
      };

      wallpaper.directory = "${config.home.homeDirectory}/Pictures/Wallpapers";

      dock = {
        enabled = true;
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

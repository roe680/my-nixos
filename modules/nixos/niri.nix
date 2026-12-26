{
  pkgs,
  inputs,
  ...
}:

{
  imports = [
    ./wayland-core.nix
    inputs.noctalia-greeter.nixosModules.default
  ];

  services = {
    displayManager = {
      noctalia-greeter = {
        enable = true;
        settings = {
          # Use the palette synchronized from Noctalia Shell instead of the
          # greeter's built-in default scheme. Keep wallpaper/palette unset
          # here so sync.toml remains the source of appearance data.
          appearance.scheme = "Synced";
          keyboard.layout = "jp";
        };
        passwordless-sync-users = [ "roe" ];
      };
    };
    flatpak.enable = true;
  };
  programs.dconf.enable = true;

  xdg.portal = {
    enable = true;
    extraPortals = [
      pkgs.xdg-desktop-portal-gnome
      pkgs.xdg-desktop-portal-gtk
      pkgs.xdg-desktop-portal-wlr
    ];
    config = {
      common = {
        default = [ "gnome" ];
        "org.freedesktop.impl.portal.FileChooser" = [ "gtk" ];
      };
      niri = {
        default = [ "gnome" ];
        "org.freedesktop.impl.portal.FileChooser" = [ "gtk" ];
        "org.freedesktop.impl.portal.ScreenCast" = [ "gnome" ];
      };
      hyprland = {
        default = [
          "hyprland"
          "gtk"
        ];
        "org.freedesktop.impl.portal.FileChooser" = [ "gtk" ];
      };
      Wayfire = {
        default = [ "gtk" ];
        "org.freedesktop.impl.portal.ScreenCast" = [ "wlr" ];
        "org.freedesktop.impl.portal.Screenshot" = [ "wlr" ];
      };
      mango = {
        default = [ "gtk" ];
        "org.freedesktop.impl.portal.ScreenCast" = [ "wlr" ];
        "org.freedesktop.impl.portal.Screenshot" = [ "wlr" ];
        "org.freedesktop.impl.portal.Inhibit" = [ "none" ];
      };
    };
  };

  environment.systemPackages = with pkgs; [
    xwayland-satellite
    grim
    slurp
    wl-clipboard
    cliphist
    hyprpicker
    brightnessctl
    playerctl
    upower
    stress-ng

    lm_sensors
    kdePackages.polkit-kde-agent-1
    xdg-desktop-portal-gtk
    xdg-desktop-portal-gnome
    nautilus
    # noctalia は home/noctalia.nix で管理
  ];
}

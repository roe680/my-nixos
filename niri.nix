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
        greeter-args = "--session niri";
        settings.keyboard.layout = "jp";
      };
      sessionPackages = [ pkgs.niri ];
    };
    flatpak.enable = true;
  };

  xdg.portal = {
    enable = true;
    extraPortals = [
      pkgs.xdg-desktop-portal-gnome
      pkgs.xdg-desktop-portal-gtk
    ];
    config.common = {
      default = [ "gnome" ];
      "org.freedesktop.impl.portal.FileChooser" = [ "gtk" ];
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

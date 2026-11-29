{ pkgs, ... }:

{
  programs.hyprland.enable = true;

  services = {
    desktopManager.cosmic.enable = true;
    displayManager.sessionPackages = with pkgs; [
      niri
      wayfire
      mango
    ];
    xserver.desktopManager.runXdgAutostartIfNone = false;
  };
}

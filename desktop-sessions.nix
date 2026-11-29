{ pkgs, ... }:

{
  services = {
    desktopManager.cosmic.enable = true;
    displayManager.sessionPackages = with pkgs; [
      niri
      hyprland
      wayfire
      mango
    ];
  };
}

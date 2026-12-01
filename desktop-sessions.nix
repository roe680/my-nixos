{ pkgs, ... }:

{
  programs.hyprland.enable = true;

  # sessionPackages provides mango.desktop, but the compositor binary itself
  # must be on PATH for the session's Exec=mango to work.
  environment.systemPackages = [ pkgs.mango ];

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

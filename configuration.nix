{
  pkgs,
  hostname,
  username,
  ...
}:
{
  security.polkit = {
    enablePkexecWrapper = true;
  };
  imports = [
    ./google.nix
    ./steam.nix
    ./niri.nix
    ./desktop-sessions.nix
    ./hardware-configuration.nix
    ./hardware.nix
    ./ollama.nix
    ./core.nix
    ./development.nix
    ./template.nix
    ./audio.nix
    ./bluetooth.nix
    ./docker.nix
    ./secrets.nix
  ];
  nixpkgs.config.permittedInsecurePackages = [ "ventoy-gtk3-1.1.18" ];
  systemd.services.NetworkManager-wait-online.enable = false;
  networking.nameservers = [
    "1.1.1.1"
    "8.8.8.8"
  ];
  networking.dhcpcd.extraConfig = "nohook resolv.conf";
  services.upower.enable = true;
  services.dbus.enable = true;
  networking.hostName = hostname;
  boot.loader = {
    systemd-boot = {
      enable = true;
      edk2-uefi-shell.enable = true;
      windows."windows" = {
        title = "Windows";
        efiDeviceHandle = "HD0b";
        sortKey = "a_windows";
      };
    };

    timeout = null;
    efi.canTouchEfiVariables = true;
  };
  users.users.${username} = {
    isNormalUser = true;
    extraGroups = [
      "wheel"
      "docker"
      "audio"
      "video"
      "networkmanager"
      "input"
    ];
    shell = pkgs.nushell;
  };
  environment.shells = [ pkgs.nushell ];
  environment.pathsToLink = [
    "/share/applications"
    "/share/xdg-desktop-portal"
  ];
  system.stateVersion = "24.11";
  services.udisks2.enable = true;
}

{
  lib,
  inputs,
  machineSettings ? { },
  pkgs,
  hostname,
  username,
  ...
}:
let
  secureBoot = machineSettings.secureBoot or false;
  windowsDualBoot = machineSettings.windowsDualBoot or false;
  windowsEfiDeviceHandle = machineSettings.windowsEfiDeviceHandle or null;
in
{
  security.polkit = {
    enablePkexecWrapper = true;
  };
  imports = [
    inputs.lanzaboote.nixosModules.lanzaboote
    inputs.impermanence.nixosModules.impermanence
    ../../modules/nixos/impermanence.nix
    ../../modules/nixos/google.nix
    ../../modules/nixos/steam.nix
    ../../modules/nixos/niri.nix
    ../../modules/nixos/desktop-sessions.nix
    ../../hardware/hardware-configuration.nix
    ../../hardware/hardware.nix
    ../../modules/nixos/ollama.nix
    ../../modules/nixos/core.nix
    ../../modules/nixos/development.nix
    ../../modules/nixos/template.nix
    ../../modules/nixos/audio.nix
    ../../modules/nixos/bluetooth.nix
  ] ++ lib.optionals windowsDualBoot [
    ../../modules/nixos/windows-dualboot.nix
  ] ++ [
    ../../modules/nixos/podman.nix
    ../../modules/nixos/secrets.nix
    ../../modules/nixos/virtualisation.nix
  ];
  fileSystems =
    let
      windows = machineSettings.windows or null;
    in
    lib.optionalAttrs (windowsDualBoot && windows != null) {
      ${windows.mountPoint} = lib.mkForce {
        device = "/dev/disk/by-uuid/${windows.uuid}";
        fsType = "ntfs3";
        options = [
          "rw"
          "uid=1000"
          "gid=100"
          "umask=022"
          "nofail"
        ];
      };
    }
    // lib.optionalAttrs (!windowsDualBoot) {
      "/mnt/windows".options = lib.mkForce [ "noauto" "nofail" ];
    };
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
      enable = lib.mkForce (!secureBoot);
      edk2-uefi-shell.enable = windowsDualBoot;
      windows = lib.optionalAttrs (windowsDualBoot && windowsEfiDeviceHandle != null) {
        "windows" = {
          title = "Windows";
          efiDeviceHandle = windowsEfiDeviceHandle;
          sortKey = "a_windows";
        };
      };
    };

    timeout = null;
    efi.canTouchEfiVariables = true;
  };
  boot.lanzaboote = {
    enable = secureBoot;
    pkiBundle = "/var/lib/sbctl";
  };
  environment.systemPackages = lib.optionals secureBoot [ pkgs.sbctl ];
  users.users.${username} = {
    isNormalUser = true;
    extraGroups = [
      "wheel"
      "audio"
      "video"
      "networkmanager"
      "input"
    ];
    shell = pkgs.nushell;
    openssh.authorizedKeys.keys = machineSettings.sshAuthorizedKeys or [ ];
  };
  environment.shells = [ pkgs.nushell ];
  environment.pathsToLink = [
    "/share/applications"
    "/share/xdg-desktop-portal"
  ];
  system.stateVersion = "24.11";
  services.udisks2.enable = true;
}

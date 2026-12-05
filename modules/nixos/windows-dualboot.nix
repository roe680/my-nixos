{ inputs, lib, machineSettings ? { }, pkgs, ... }:

let
  btDualbootSync = pkgs.writeShellApplication {
    name = "bt-dualboot-sync";
    runtimeInputs = [
      pkgs.python3
      pkgs.systemd
      pkgs.util-linux
    ];
    text = ''
      exec ${pkgs.python3}/bin/python3 ${inputs.bt-dualboot-sync}/bt-dualboot-sync.py "$@"
    '';
  };
  btDualbootSyncService = pkgs.writeShellScript "bt-dualboot-sync-service" ''
    state_file=/var/lib/bt-dualboot-sync/state.json
    if [ ! -e "$state_file" ]; then
      printf '{}\\n' > "$state_file"
    fi
    exec ${btDualbootSync}/bin/bt-dualboot-sync --auto --windows ${lib.escapeShellArg windowsMountPoint}
  '';
  efiDeviceHandle = machineSettings.windowsEfiDeviceHandle or null;
  windows = machineSettings.windows or null;
  windowsMountPoint = if windows == null then "/mnt/windows" else windows.mountPoint;
in
{
  boot.loader.systemd-boot = {
    edk2-uefi-shell.enable = true;
    windows = lib.optionalAttrs (efiDeviceHandle != null) {
      windows = {
        title = "Windows";
        inherit efiDeviceHandle;
        sortKey = "a_windows";
      };
    };
  };

  environment.systemPackages = [ btDualbootSync ];

  systemd.services.bt-dualboot-sync = {
    description = "Sync changed Windows Bluetooth keys before BlueZ starts";
    before = [ "bluetooth.service" ];
    wantedBy = [ "bluetooth.service" ];
    unitConfig = {
      ConditionPathIsMountPoint = windowsMountPoint;
      RequiresMountsFor = windowsMountPoint;
    };
    serviceConfig = {
      Type = "oneshot";
      RemainAfterExit = true;
      ExecStart = "${btDualbootSyncService}";
      TimeoutStartSec = 90;
      StateDirectory = "bt-dualboot-sync";
      PrivateTmp = true;
      PrivateNetwork = true;
      ProtectSystem = "strict";
      ProtectHome = true;
      NoNewPrivileges = true;
      ReadWritePaths = [ "/var/lib/bluetooth" ];
      UMask = "0077";
    };
  };
}

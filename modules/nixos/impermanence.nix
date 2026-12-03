{
  config,
  lib,
  machineSettings ? { },
  pkgs,
  utils,
  ...
}:
let
  enabled = machineSettings.ephemeralRoot or false;
  rootFilesystem = config.fileSystems."/".fsType;
  rootDevice = config.fileSystems."/".device;
  rootOptions = config.fileSystems."/".options;
  homeFilesystem = config.fileSystems."/home".fsType or null;
  homeDevice = config.fileSystems."/home".device or null;
  homeOptions = config.fileSystems."/home".options or [ ];
  hasSubvolume =
    mountPoint: subvolume:
    if !builtins.hasAttr mountPoint config.fileSystems then
      false
    else
      let
        filesystem = config.fileSystems.${mountPoint};
      in
      filesystem.fsType == "btrfs"
      && filesystem.device == rootDevice
      && builtins.elem "subvol=${subvolume}" filesystem.options;
  btrfs = "${pkgs.btrfs-progs}/bin/btrfs";
in
{
  config = lib.mkIf enabled {
    assertions = [
      {
        assertion = rootFilesystem == "btrfs";
        message = "ephemeralRoot requires the root filesystem to be Btrfs.";
      }
      {
        assertion = builtins.elem "subvol=@root" rootOptions;
        message = "ephemeralRoot requires / to use Btrfs subvolume @root.";
      }
      {
        assertion =
          homeFilesystem == "btrfs" && homeDevice == rootDevice && builtins.elem "subvol=@home" homeOptions;
        message = "ephemeralRoot requires /home to use Btrfs subvolume @home on the root device.";
      }
      {
        assertion = hasSubvolume "/nix" "@nix";
        message = "ephemeralRoot requires /nix to use Btrfs subvolume @nix on the root device.";
      }
      {
        assertion = hasSubvolume "/var/log" "@log";
        message = "ephemeralRoot requires /var/log to use Btrfs subvolume @log on the root device.";
      }
      {
        assertion = hasSubvolume "/persist" "@persist";
        message = "ephemeralRoot requires /persist to use Btrfs subvolume @persist on the root device.";
      }
      {
        assertion = hasSubvolume "/.snapshots" "@snapshots";
        message = "ephemeralRoot requires /.snapshots to use Btrfs subvolume @snapshots on the root device.";
      }
    ];

    fileSystems."/nix".neededForBoot = true;
    fileSystems."/persist".neededForBoot = true;

    environment.persistence."/persist" = {
      hideMounts = true;
      directories = [
        "/etc/NetworkManager/system-connections"
        "/etc/nixos"
        "/etc/ssh"
        "/var/lib"
      ];
      files = [
        "/etc/machine-id"
        "/etc/shadow"
      ];
    };

    boot.initrd.systemd = {
      initrdBin = [
        pkgs.btrfs-progs
        pkgs.findutils
        pkgs.util-linux
      ];
      services.reset-btrfs-root = {
        unitConfig.DefaultDependencies = false;
        serviceConfig.Type = "oneshot";
        wantedBy = [ "initrd.target" ];
        before = [ "sysroot.mount" ];
        requires = [ "${utils.escapeSystemdPath rootDevice}.device" ];
        after = [
          "${utils.escapeSystemdPath rootDevice}.device"
          "local-fs-pre.target"
        ];
        script = ''
          set -eu

          delete_subvolume_tree() {
            local target="$1"
            while IFS= read -r -d "" subvolume; do
              if ${btrfs} subvolume show "$subvolume" >/dev/null 2>&1; then
                ${btrfs} subvolume delete "$subvolume"
              fi
            done < <(find "$target" -mindepth 1 -depth -type d -print0)
            ${btrfs} subvolume delete "$target"
          }

          mkdir -p /btrfs-top
          mount -t btrfs -o subvolid=5 ${lib.escapeShellArg rootDevice} /btrfs-top
          trap 'umount /btrfs-top' EXIT

          if ! ${btrfs} subvolume show /btrfs-top/@root-blank >/dev/null 2>&1; then
            echo "Required Btrfs baseline subvolume @root-blank is missing." >&2
            exit 1
          fi

          if [ -e /btrfs-top/@root-new ]; then
            delete_subvolume_tree /btrfs-top/@root-new
          fi
          ${btrfs} subvolume snapshot /btrfs-top/@root-blank /btrfs-top/@root-new

          if [ -e /btrfs-top/@root ]; then
            delete_subvolume_tree /btrfs-top/@root
          fi
          mv /btrfs-top/@root-new /btrfs-top/@root
        '';
      };
    };
  };
}

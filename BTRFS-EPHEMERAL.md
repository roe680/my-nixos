# Optional Btrfs ephemeral root

This is an experimental, fresh-install-only variant of the procedure in
[INSTALLATION.md](./INSTALLATION.md). Follow its firmware, disk-identification,
and backup guidance first. Do not enable this on an existing installation or
on the only copy of important data. The initrd and NixOS configuration have
been evaluated and built, but boot-time deletion and replacement have not been
tested on a real disk.

The root subvolume is replaced from `@root-blank` at every boot. The mode
requires all listed subvolumes on the same Btrfs filesystem:

| Subvolume | Mount point | Purpose |
|---|---|---|
| `@root` | `/` | Recreated at each boot |
| `@root-blank` | Not mounted directly | Read-only baseline for recreating `/` |
| `@home` | `/home` | User data |
| `@nix` | `/nix` | Nix store; required during boot |
| `@log` | `/var/log` | Logs |
| `@persist` | `/persist` | Persistent system state and `/etc/nixos` |
| `@snapshots` | `/.snapshots` | Snapshot storage location only |

`@snapshots` does not enable scheduled snapshots or rollback. The reset is not
a backup, and data not explicitly persisted is removed from `/` at reboot.
`make setup` does not partition, format, create subvolumes, or migrate data.
The configuration marks `/nix` and `/persist` as `neededForBoot`.

## Create and mount the subvolumes

Use the Btrfs and ESP PARTUUIDs verified for this computer. The formatting
commands below destroy their target partitions; run them only for newly
created partitions. Do not format a shared Windows ESP. Run these commands
from the installer's root shell.

```sh
BTRFS_PART=/dev/disk/by-partuuid/REPLACE_WITH_BTRFS_PARTUUID
ESP_PART=/dev/disk/by-partuuid/REPLACE_WITH_ESP_PARTUUID
mkfs.btrfs -L NIXOS "$BTRFS_PART"
mkfs.fat -F 32 -n NIXBOOT "$ESP_PART"

mkdir -p /mnt/top /mnt/target
mount -o subvolid=5 "$BTRFS_PART" /mnt/top
for subvol in @root @root-blank @home @nix @log @persist @snapshots; do
  btrfs subvolume create "/mnt/top/$subvol"
done

mkdir -p /mnt/top/@root-blank/boot /mnt/top/@root-blank/home \
  /mnt/top/@root-blank/nix /mnt/top/@root-blank/persist \
  /mnt/top/@root-blank/.snapshots /mnt/top/@root-blank/var/log \
  /mnt/top/@root-blank/var/lib /mnt/top/@root-blank/etc/nixos \
  /mnt/top/@root-blank/etc/ssh \
  /mnt/top/@root-blank/etc/NetworkManager/system-connections
btrfs property set -ts /mnt/top/@root-blank ro true
umount /mnt/top

mount -o subvol=@root,compress=zstd,noatime "$BTRFS_PART" /mnt/target
mkdir -p /mnt/target/boot /mnt/target/home /mnt/target/nix \
  /mnt/target/persist /mnt/target/.snapshots /mnt/target/var/log
mount -o subvol=@home,compress=zstd,noatime "$BTRFS_PART" /mnt/target/home
mount -o subvol=@nix,compress=zstd,noatime "$BTRFS_PART" /mnt/target/nix
mount -o subvol=@log,compress=zstd,noatime "$BTRFS_PART" /mnt/target/var/log
mount -o subvol=@persist,compress=zstd,noatime "$BTRFS_PART" /mnt/target/persist
mount -o subvol=@snapshots,compress=zstd,noatime "$BTRFS_PART" /mnt/target/.snapshots
mount "$ESP_PART" /mnt/target/boot
mkdir -p /mnt/target/persist/etc/nixos
```

## Configure and install

Set up the repository under the persistent subvolume so it survives the first
root reset:

```sh
git clone https://github.com/roe680/my-nixos.git /mnt/target/persist/etc/nixos
cd /mnt/target/persist/etc/nixos
make setup
```

Choose `ephemeralRoot = true`. If generating hardware configuration, use
`/mnt/target` as the mounted installation root. The generated configuration
depends on the mounts above, so complete and verify them before generation.
For NixOS installer environments where flakes are disabled, enable them for
the current shell:

```sh
export NIX_CONFIG="experimental-features = nix-command flakes"
```

Review the hostname and user selected in setup, then evaluate without building
the full system before installing:

```sh
HOST=nixos
USERNAME=roe
nix build --dry-run "/mnt/target/persist/etc/nixos#nixosConfigurations.${HOST}.config.system.build.toplevel"
nixos-install --root /mnt/target --flake "/mnt/target/persist/etc/nixos#${HOST}" --no-root-passwd
nixos-enter --root /mnt/target -c "passwd ${USERNAME}"
nixos-enter --root /mnt/target -c 'if [ ! -e /persist/etc/shadow ]; then install -D -m 0600 /etc/shadow /persist/etc/shadow; fi'
```

The last command copies the new user's password hash into `@persist`; without
it, the first root reset would remove `/etc/shadow` and the password would not
survive. It deliberately does not overwrite an existing persistent shadow
file. Keep the actual data under `@persist` out of the repository.

After confirming the mount layout and install target:

```sh
sync
umount -R /mnt
reboot
```

## Verify after first boot

Check that each mount uses its intended subvolume:

```sh
findmnt -T /
findmnt /home /nix /persist /var/log /.snapshots
systemctl --failed
```

Only on a disposable test installation, create an unpersisted file such as
`sudo touch /root-reset-test`, reboot, and verify that it disappears while
home-directory data remains. Do not perform this test on a system containing
data you need.

In a disposable VM, also change the user's password with `passwd`, run
`nixos-rebuild switch --flake /etc/nixos#<hostname>`, reboot, and verify that
the new password still works. This password-change/rebuild cycle has not yet
been VM-tested.

The persistent paths include `/var/lib`, `/etc/nixos`, `/etc/ssh`,
`/etc/NetworkManager/system-connections`, `/etc/machine-id`, and `/etc/shadow`.
The configuration also requires `/persist` and `/nix` early in boot. Review
`impermanence.nix` before changing the persisted paths.

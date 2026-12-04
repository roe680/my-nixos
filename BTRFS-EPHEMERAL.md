# Optional Btrfs ephemeral root

This is an experimental variant for a **new NixOS installation**, not for
turning the currently running installation ephemeral. Follow
[INSTALLATION.md](./INSTALLATION.md) and keep the original system and backups
intact until the new system is verified. The setup can copy `/home` and save an
old `/etc/nixos`, but it deliberately does not migrate the rest of the old
operating system. The initrd and NixOS configuration have been evaluated and
built, but boot-time deletion and replacement have not been tested on a real
disk.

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
The configuration marks `/nix` and `/persist` as `neededForBoot`.

## Automatic setup

Subvolume creation and mounting can be handled by `make setup` or separately by
`make btrfs-setup`. These commands **do not partition or format disks**. Prepare an
existing Btrfs filesystem and an existing FAT EFI System Partition first. Run from
a temporary checkout in the installer environment, not from a path that will be
covered by the new mounts. If GNU Make is unavailable, run
`./scripts/btrfs_setup.py` directly:

```sh
git clone https://github.com/roe680/my-nixos.git /root/my-nixos
cd /root/my-nixos
make btrfs-setup
```

The command asks for the existing Btrfs partition, EFI partition, installation
root, and optional mounted old Linux root. It creates the seven subvolumes
above, marks `@root-blank` read-only, mounts them under `/mnt/target`, copies
`/home` to `@home`, and saves an existing `/etc/nixos` as
`/mnt/target/persist/etc/nixos-migration-backup`. The original source is not
modified. Old `/nix`, logs, `/var/lib`, credentials, and other OS state are not
copied. It also copies the current repository to
`/mnt/target/persist/etc/nixos`.

Alternatively, `make setup` can perform the same storage setup during
the normal settings wizard. Choose `ephemeralRoot = true`, then confirm its
automatic Btrfs setup prompt. That flow also generates the machine settings
and, if selected, the detected hardware configuration.

If you ran `./scripts/btrfs_setup.py` separately, continue in the persistent checkout:

```sh
cd /mnt/target/persist/etc/nixos
make setup
```

Choose `ephemeralRoot = true` and decline automatic subvolume creation because
the volumes are already mounted. If generating hardware configuration, use
`/mnt/target` as the mounted installation root.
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
nixos-rebuild dry-build --flake "/mnt/target/persist/etc/nixos#${HOST}" --option accept-flake-config true
nixos-install --root /mnt/target --flake "/mnt/target/persist/etc/nixos#${HOST}" --no-root-passwd --option accept-flake-config true
nixos-enter --root /mnt/target -c "passwd ${USERNAME}"
nixos-enter --root /mnt/target -c 'if [ ! -e /persist/etc/shadow ]; then install -D -m 0600 /etc/shadow /persist/etc/shadow; fi'
```

Before installing, inspect the dry-build output. If a `linux-...` derivation is listed under “will be built,” check cache configuration and availability instead of starting the install. `dry-build` does not build the system; `nixos-install` performs the actual build. The `accept-flake-config` option permits the flake's cache settings without an interactive prompt.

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
`nixos-rebuild switch --flake /etc/nixos#<hostname> --no-reexec --option accept-flake-config true`, reboot, and verify that
the new password still works. This password-change/rebuild cycle has not yet
been VM-tested.

The persistent paths include `/var/lib`, `/etc/nixos`, `/etc/ssh`,
`/etc/NetworkManager/system-connections`, `/etc/machine-id`, and `/etc/shadow`.
The configuration also requires `/persist` and `/nix` early in boot. Review
`impermanence.nix` before changing the persisted paths.

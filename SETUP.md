# NixOS setup on another machine

For the complete from-scratch installer procedure, including firmware, disk layout, Windows EFI, Btrfs, and first-boot checks, see [INSTALLATION.md](./INSTALLATION.md).

`make setup` collects machine-specific settings for the flake:

- NixOS hostname and login name
- ASUS hardware profile (auto-detected when possible) or generic hardware profile
- Optional Btrfs root reset on every boot (off by default)
- Optional Windows filesystem UUID, mount path, and EFI device handle
- Optional rclone remotes and directories under the home directory
- Optional SSH public key for passwordless remote login
- Optionally, a generated `hardware-configuration.nix` from an already-mounted installation target

It does **not** partition or format disks, create Btrfs subvolumes, or copy data. Back up `/etc/nixos` and personal data before changing storage. Prepare and mount the target filesystem first; for Btrfs, mount the intended root and any separate subvolumes at their final paths under `/mnt`. For ext4-to-Btrfs migration, use a separate target filesystem and copy the data before running setup.

From the configuration repository on the installer, run:

```sh
make setup
```

If asked to generate hardware configuration, enter the mounted target root (usually `/mnt`). It must be an exact mount point; a fresh installation does not need to contain `/etc/os-release`. The generated file is syntax-checked with `nix-instantiate --parse` before replacing the repository's `hardware-configuration.nix`; malformed output is rejected and the previous file is retained as a timestamped backup. The generator detects the filesystems as they are mounted, so complete the storage layout before accepting this step.

During setup, the ASUS profile is suggested when the installer detects an ASUS system, but you can select the generic profile instead. Keep manual, model-specific settings in `hardware.nix`, not `hardware-configuration.nix`. The `asus` profile enables the existing ASUS kernel parameters, modules, NPU/graphics settings, `asusd`, and touchpad rules. The `generic` profile omits those ASUS-specific settings while retaining shared development udev rules and MPLAB X. The Intel NPU module import is in `hardware.nix`, so regenerating the generated file will not remove it.

After confirming the generated configuration, install using the hostname selected during setup:

```sh
nixos-install --root /mnt --flake /mnt/etc/nixos#<hostname> --no-root-passwd
```

The configuration disables SSH password authentication. If you need SSH access, provide a public-key file during setup. Set the local login password in the installed system before rebooting:

```sh
nixos-enter --root /mnt -c 'passwd <username>'
```

For ephemeral root, set the password in the target after installation and copy the target's `/etc/shadow` into the mounted `@persist` subvolume before the first boot. See [INSTALLATION.md](./INSTALLATION.md) for the exact command and target paths.

After booting the new system, configure cloud credentials interactively:

```sh
make rclone-setup
```

This runs `rclone config`; credentials are stored in the user's rclone configuration, not in this repository. Do not commit machine-specific edits to `machine-settings.nix` or generated hardware configuration.

The optional ephemeral-root mode is intended for a **fresh installation only** and defaults off. When enabled, initrd replaces `@root` with a snapshot of `@root-blank` on every boot. It requires `@root`, `@root-blank`, `@home`, `@nix`, `@log`, `@persist`, and `@snapshots` on the same Btrfs filesystem. `/var/lib`, `/etc/nixos`, `/etc/ssh`, `/etc/NetworkManager/system-connections`, `/etc/machine-id`, and `/etc/shadow` are persisted under `@persist`. The mode validates that `/`, `/home`, `/nix`, `/var/log`, `/persist`, and `/.snapshots` are mounted from the expected subvolumes; missing or mismatched mounts prevent evaluation. `make setup` does not create, format, or migrate subvolumes.

For this mode, create the subvolumes and mount the target **before** asking `make setup` to generate `hardware-configuration.nix`. For example, from the installer, substitute the actual Btrfs device and ESP:

```sh
mount -o subvolid=5 /dev/disk/by-uuid/<btrfs-uuid> /mnt
for subvol in @root @root-blank @home @nix @log @persist @snapshots; do
  btrfs subvolume create "/mnt/$subvol"
done
mkdir -p /mnt/@root-blank/boot /mnt/@root-blank/home /mnt/@root-blank/nix \
  /mnt/@root-blank/persist /mnt/@root-blank/.snapshots /mnt/@root-blank/var/log \
  /mnt/@root-blank/etc/nixos /mnt/@root-blank/etc/ssh /mnt/@root-blank/var/lib \
  /mnt/@root-blank/etc/NetworkManager/system-connections
btrfs property set -ts /mnt/@root-blank ro true

mkdir -p /mnt/target
mount -o subvol=@root /dev/disk/by-uuid/<btrfs-uuid> /mnt/target
mkdir -p /mnt/target/boot /mnt/target/home /mnt/target/nix \
  /mnt/target/persist /mnt/target/.snapshots /mnt/target/var/log
mount -o subvol=@home /dev/disk/by-uuid/<btrfs-uuid> /mnt/target/home
mount -o subvol=@nix /dev/disk/by-uuid/<btrfs-uuid> /mnt/target/nix
mount -o subvol=@log /dev/disk/by-uuid/<btrfs-uuid> /mnt/target/var/log
mount -o subvol=@persist /dev/disk/by-uuid/<btrfs-uuid> /mnt/target/persist
mount -o subvol=@snapshots /dev/disk/by-uuid/<btrfs-uuid> /mnt/target/.snapshots
mount /dev/disk/by-uuid/<esp-uuid> /mnt/target/boot
mkdir -p /mnt/target/persist/etc/nixos
```

Clone the repository into `/mnt/target/persist/etc/nixos` and run `make setup` there. Generate the hardware configuration against `/mnt/target`, then install with `nixos-install --root /mnt/target --flake /mnt/target/persist/etc/nixos#<hostname> --no-root-passwd`; this keeps `/etc/nixos` available after the first root reset. `@root-blank` must remain a baseline containing the mountpoint directories shown above; the initrd service checks that it exists before replacing `@root`. Boot-time deletion and replacement have only been build-tested, not exercised on a real disk, so verify backups and the mounted layout before enabling this on a machine.

Do not enable this on the existing installation unless you have separately planned and verified a migration. The committed machine settings keep `ephemeralRoot = false`, so the current `@` root remains persistent.

Other account setup is intentionally left to each user: sign in to 1Password and Steam, and run `gh auth login` if you use GitHub CLI. The agenix files in this repository are only scaffolding; no encrypted secrets are currently enabled. If you later add secrets, provision the age identity and recipients separately. Ollama is enabled, but models are not pre-downloaded; pull only the models you want after installation.

EasyEffects is installed as a Home Manager user service and starts hidden in the background with the graphical session; launch its UI manually only when changing effects.

The `dmmgameplayer://` URI handler is also installed declaratively. It finds the running DMMGamePlayer process and its `WINEPREFIX`, then forwards the URI through the Steam Linux Runtime. Start DMMGamePlayer in Steam before opening a DMM link; this only verifies delivery to the application, not browser login or authentication.

For ASUS Dolby speaker tuning, setup records the Windows partition mount point. After installing and switching to this configuration, mount that partition and run:

```sh
make speaker-tuning-setup
```

This runs the pinned `speaker-tuning-to-easyeffects` converter against `<Windows mount point>/Windows` and enables EasyEffects autoload. If `make setup` did not record a Windows mount, it checks `/mnt/windows/Windows` (the existing generated mount path on this system). Otherwise, pass a driver or tuning file directly to `speaker-tuning-setup`, or use `speaker-tuning-setup --windows /path/to/Windows --autoload`. The converter requires EasyEffects 8.x; its generated preset and tuning file are user data and are not committed to this repository.

## Existing Btrfs root

If the current root is already Btrfs, first create and populate the desired subvolumes from the Btrfs top-level mount. Mount the new root and each separate subvolume under `/mnt` before generating hardware configuration. Do not remove the old flat data until the new system has booted and been verified.

## ext4 or another filesystem

Use a separate target filesystem or disk for Btrfs, then copy data while preserving ownership, ACLs, extended attributes, and hard links (for example, `rsync -aHAX --numeric-ids`). Keep the original filesystem intact until the new installation has been verified. `make setup` only records settings and generated hardware information; it does not perform this copy.

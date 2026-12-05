# NixOS setup on another machine

For the complete from-scratch installer procedure, including firmware, disk layout, Windows EFI, Btrfs, and first-boot checks, see [INSTALLATION.md](./INSTALLATION.md).

`./scripts/nixos_setup.py` collects machine-specific settings for the flake:

- NixOS hostname and login name
- UX3405CA-specific profile (only suggested on an exact DMI model match) or generic profile
- Optional Btrfs root reset on every boot (off by default)
- Windows dual-boot integration toggle (`windowsDualBoot = true/false`); when enabled, optional NTFS mount details and a separate-ESP EFI handle
- Optional rclone remotes and directories under the home directory
- Optional SSH public key for passwordless remote login
- Optionally, a generated `hardware-configuration.nix` from an already-mounted installation target and a `facter.json` report from the live machine

When `windowsDualBoot = false`, the Windows boot entry, NTFS automount, Bluetooth-key synchronization, and Windows speaker-tuning helper are disabled. Set it to `true` only on a Windows/NixOS dual-boot machine.\n\nIt does **not** partition or format disks. For an ephemeral Btrfs install,
`./scripts/nixos_setup.py` can create the required subvolumes and mounts after you select
the existing Btrfs and EFI partitions. It can copy `/home` into `@home` and
preserve an old `/etc/nixos` under `@persist/etc/nixos-migration-backup`; source
data is never deleted. The separate `./scripts/btrfs_setup.py` command performs that
storage setup and copies the current repository into `@persist/etc/nixos`.
Back up `/etc/nixos` and personal data first. Neither command partitions or
formats disks. These are repository-local executables, so setup does not invoke
the `make` CLI.

From the configuration repository on the installer, run:

```sh
make setup
```

The Makefile targets invoke the repository-local scripts. If GNU Make is not
available, run `./scripts/nixos_setup.py` directly instead.

For ephemeral root, either select automatic Btrfs setup during
`make setup` or run `make btrfs-setup` first. The latter
creates and mounts subvolumes and copies this repository into
`/mnt/target/persist/etc/nixos`; then run `make setup` there and decline
automatic creation because the subvolumes already exist. If asked to generate
hardware configuration, enter the mounted target root (usually `/mnt` or
`/mnt/target`). It must be an exact mount point; a fresh installation does not
need to contain `/etc/os-release`. The generated file is syntax-checked with
`nix-instantiate --parse` before replacing `hardware/hardware-configuration.nix`;
malformed output is rejected and the previous file is retained as a timestamped
backup.

During setup, the `ux3405ca` profile is suggested only when the installer identifies an ASUS UX3405CA by DMI vendor and product name. It enables model-specific kernel parameters, modules, NPU/graphics settings, `asusd`, touchpad, and device rules. Choose `generic` for any other model; it retains shared development udev rules and MPLAB X. Keep manual hardware settings in `hardware/hardware.nix`, not the generated `hardware/hardware-configuration.nix`.

After confirming the generated configuration, install using the hostname selected during setup:

```sh
nixos-rebuild dry-build --flake /mnt/etc/nixos#<hostname> --option accept-flake-config true
nixos-install --root /mnt --flake /mnt/etc/nixos#<hostname> --no-root-passwd --option accept-flake-config true
```

Check the dry-build output before installing. If a `linux-...` derivation appears under “will be built,” do not proceed until you have checked the cache configuration and availability. `flake.nix` enables the Chaotic cache for first-time evaluation; `accept-flake-config` allows Nix to use that flake-provided setting without prompting. Include the same option when running `nixos-rebuild switch`.

The configuration disables SSH password authentication. If you need SSH access, provide a public-key file during setup. Set the local login password in the installed system before rebooting:

```sh
nixos-enter --root /mnt -c 'passwd <username>'
```

For ephemeral root, set the password in the target after installation and copy the target's `/etc/shadow` into the mounted `@persist` subvolume before the first boot. See [BTRFS-EPHEMERAL.md](./BTRFS-EPHEMERAL.md) for the exact command and target paths.

After booting the new system, configure cloud credentials interactively:

```sh
make rclone-setup
```

This runs `rclone config`; credentials are stored in the user's rclone configuration, not in this repository. Do not commit machine-specific edits to `hosts/nixos/machine-settings.nix` or generated hardware configuration.

The optional ephemeral-root mode is intended for a **fresh installation only** and defaults off. When enabled, initrd replaces `@root` with a snapshot of `@root-blank` on every boot. It requires `@root`, `@root-blank`, `@home`, `@nix`, `@log`, `@persist`, and `@snapshots` on the same Btrfs filesystem. `/var/lib`, `/etc/nixos`, `/etc/ssh`, `/etc/NetworkManager/system-connections`, `/etc/machine-id`, and `/etc/shadow` are persisted under `@persist`. The mode validates its required mounts; missing or mismatched mounts prevent evaluation. See [BTRFS-EPHEMERAL.md](./BTRFS-EPHEMERAL.md) for the complete layout, installation, password persistence, and isolated test procedure. Boot-time deletion and replacement have only been build-tested, not exercised on a real disk.

Other account setup is intentionally left to each user: sign in to 1Password and Steam, and run `gh auth login` if you use GitHub CLI. The agenix files in this repository are only scaffolding; no encrypted secrets are currently enabled. If you later add secrets, provision the age identity and recipients separately. Ollama is enabled, but models are not pre-downloaded; pull only the models you want after installation.

EasyEffects is installed as a Home Manager user service and starts hidden in the background with the graphical session; launch its UI manually only when changing effects.

The `dmmgameplayer://` URI handler is also installed declaratively. It finds the running DMMGamePlayer process and its `WINEPREFIX`, then forwards the URI through the Steam Linux Runtime. Start DMMGamePlayer in Steam before opening a DMM link; this only verifies delivery to the application, not browser login or authentication.

For ASUS Dolby speaker tuning, setup records the Windows partition mount point. After installing and switching to this configuration, mount that partition and run:

```sh
make speaker-tuning-setup
```

This runs the pinned `speaker-tuning-to-easyeffects` converter against `<Windows mount point>/Windows` and enables EasyEffects autoload. If `./scripts/nixos_setup.py` did not record a Windows mount, it checks the default path `/mnt/windows/Windows`. Otherwise, pass a driver or tuning file directly to `speaker-tuning-setup`, or use `speaker-tuning-setup --windows /path/to/Windows --autoload`. The converter requires EasyEffects 8.x; its generated preset and tuning file are user data and are not committed to this repository.

## Existing Btrfs root

If the current root is already Btrfs, first create and populate the desired subvolumes from the Btrfs top-level mount. Mount the new root and each separate subvolume under `/mnt` before generating hardware configuration. Do not remove the old flat data until the new system has booted and been verified.

## ext4 or another filesystem

Use a separate target filesystem or disk for Btrfs. `./scripts/nixos_setup.py` can copy
`/home` and preserve `/etc/nixos` when migrating; keep the original filesystem
intact until the new installation has been verified.

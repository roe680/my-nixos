# NixOS setup on another machine

`make setup` collects machine-specific settings for the flake:

- NixOS hostname and login name
- Optional Windows filesystem UUID, mount path, and EFI device handle
- Optional rclone remotes and directories under the home directory
- Optional SSH public key for passwordless remote login
- Optionally, a generated `hardware-configuration.nix` from an already-mounted NixOS root

It does **not** partition or format disks, create Btrfs subvolumes, or copy data. Back up `/etc/nixos` and personal data before changing storage. Prepare and mount the target filesystem first; for Btrfs, mount the intended root and any separate subvolumes at their final paths under `/mnt`. For ext4-to-Btrfs migration, use a separate target filesystem and copy the data before running setup.

From the configuration repository on the installer, run:

```sh
make setup
```

If asked to generate hardware configuration, enter the mounted target root (usually `/mnt`). The target must contain `/etc/os-release`. The generated file replaces the repository's `hardware-configuration.nix`; the previous file is retained as a timestamped backup. The generator detects the filesystems as they are mounted, so complete the storage layout before accepting this step.

Keep manual, model-specific settings in `hardware.nix`, not `hardware-configuration.nix`. ASUS kernel parameters, modules and services already live in `hardware.nix`; the Intel NPU module import is there too, so regenerating the generated file will not remove them.

After confirming the generated configuration, install using the hostname selected during setup:

```sh
nixos-install --root /mnt --flake /mnt/etc/nixos#<hostname> --no-root-passwd
```

The configuration disables SSH password authentication. If you need SSH access, provide a public-key file during setup. Set the local login password in the installed system before rebooting:

```sh
nixos-enter --root /mnt -c 'passwd <username>'
```

After booting the new system, configure cloud credentials interactively:

```sh
make rclone-setup
```

This runs `rclone config`; credentials are stored in the user's rclone configuration, not in this repository. Do not commit machine-specific edits to `machine-settings.nix` or generated hardware configuration.

Other account setup is intentionally left to each user: sign in to 1Password and Steam, and run `gh auth login` if you use GitHub CLI. The agenix files in this repository are only scaffolding; no encrypted secrets are currently enabled. If you later add secrets, provision the age identity and recipients separately. Ollama is enabled, but models are not pre-downloaded; pull only the models you want after installation.

EasyEffects is installed as a Home Manager user service and starts hidden in the background with the graphical session; launch its UI manually only when changing effects.

## Existing Btrfs root

If the current root is already Btrfs, first create and populate the desired subvolumes from the Btrfs top-level mount. Mount the new root and each separate subvolume under `/mnt` before generating hardware configuration. Do not remove the old flat data until the new system has booted and been verified.

## ext4 or another filesystem

Use a separate target filesystem or disk for Btrfs, then copy data while preserving ownership, ACLs, extended attributes, and hard links (for example, `rsync -aHAX --numeric-ids`). Keep the original filesystem intact until the new installation has been verified. `make setup` only records settings and generated hardware information; it does not perform this copy.

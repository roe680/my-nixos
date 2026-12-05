# Generated hardware data

This directory is reserved for machine-detected configuration outputs:

- `hardware-configuration.nix` from `nixos-generate-config`;
- `facter.json` from NixOS Facter.

These files are not moved here yet. The active host imports and setup script still use the legacy paths under `hardware/`. See [the hardware layout](../README.md) for the migration plan.

Review Facter reports for SMBIOS serial numbers and other identifying values before committing them.
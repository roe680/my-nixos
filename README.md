# NixOS configuration

Personal NixOS and Home Manager configuration for `x86_64-linux`, with reusable
Home Manager modules and project templates.

## Highlights

- Declarative desktop, development, gaming, audio, and hardware configuration.
- Optional Btrfs ephemeral root for fresh installations.
- A DMMGamePlayer URI handler for an already-installed Steam/Proton setup.
- A helper that converts speaker tuning data from a locally mounted Windows
  installation into an EasyEffects preset.

The DMM helper does not include or install DMMGamePlayer. It locates a running
instance, reads its Wine environment from `/proc`, and forwards the URI through
Steam Linux Runtime.

The speaker helper does not include Windows drivers or tuning data. It invokes
the pinned upstream
[`speaker-tuning-to-easyeffects`](https://github.com/antoinecellerier/speaker-tuning-to-easyeffects)
converter against files on the user's Windows installation. For a non-NixOS
workflow, use that project's standalone `dolby_to_easyeffects.py` script and
install its Python dependencies separately:

```sh
python3 -m venv .venv
. .venv/bin/activate
python -m pip install numpy scipy rich rich-argparse argcomplete
git clone --depth 1 --branch v2026.11.1 \
  https://github.com/antoinecellerier/speaker-tuning-to-easyeffects.git
python speaker-tuning-to-easyeffects/dolby_to_easyeffects.py \
  --windows /mnt/windows/Windows --autoload
```

Check the upstream project for current dependencies and usage before running it.

## Reusable Home Manager modules

The flake exports `homeManagerModules.dmmgameplayer` and
`homeManagerModules.speaker-tuning`. Add this repository as a flake input and
import either module in the target user's Home Manager configuration:

```nix
{
  inputs.my-nixos.url = "github:roe680/my-nixos";
}
```

```nix
# In the NixOS flake's outputs:
home-manager.users.alice = {
  imports = [
    inputs.my-nixos.homeManagerModules.dmmgameplayer
    inputs.my-nixos.homeManagerModules.speaker-tuning
  ];

  programs.speaker-tuning-setup.windowsRoot = "/mnt/windows/Windows";
};
```

The speaker module's `windowsRoot` option can point to the mounted Windows
directory. With no arguments, `speaker-tuning-setup` uses that directory and
enables EasyEffects autoload; arguments are passed through to the upstream
converter.

## Repository layout

| Path | Purpose |
|---|---|
| `modules/` | Reusable NixOS and Home Manager modules |
| `users/roe/home/` | This user's Home Manager configuration |
| `hardware/` | Detected hardware configuration and machine-specific hardware modules |
| `hosts/nixos/` | Host entry point and machine settings |
| `scripts/` | Setup and standalone helper scripts |
| `templates/` | Nix development shells and project templates |
| `INSTALLATION.md` | New-machine installation guide |
| `BTRFS-EPHEMERAL.md` | Optional ephemeral-root installation |

The host settings and detected hardware configuration are specific to the
maintainer's UX3405CA. Review them and run `./scripts/nixos_setup.py` before using
this flake on another machine; do not reuse its disk identifiers or Windows EFI
handle.
The configuration under `users/roe/home/` contains user-specific defaults;
review it before applying this setup to another account. Reusable settings
belong under `modules/`, separated into NixOS and Home Manager modules.

## Setup and safety

Start with [SETUP.md](./SETUP.md) or the complete
[installation guide](./INSTALLATION.md). `./scripts/nixos_setup.py` does not partition
or format disks; it can create ephemeral-root subvolumes on an existing Btrfs
filesystem. This mode is experimental and intended for fresh installations
only; its real-disk boot behavior has not been tested.

Local Windows driver extracts and generated tuning data must not be committed.
The directories `speaker-tuning-local/` and `speaker-tuning-output/` are
ignored by Git. The repository is licensed under the [MIT License](./LICENSE).

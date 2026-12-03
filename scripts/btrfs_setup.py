#!/usr/bin/env python3
import os
import shutil
import stat
import subprocess
import tempfile
from pathlib import Path


ROOT = Path(__file__).resolve().parent.parent


def run_privileged(command, **kwargs):
    command = list(command)
    if os.geteuid() != 0:
        sudo = shutil.which("sudo")
        if not sudo:
            raise RuntimeError("Btrfs setup requires root or sudo.")
        command.insert(0, sudo)
    return subprocess.run(command, check=True, **kwargs)


def filesystem_type(device):
    result = run_privileged(
        ["blkid", "-s", "TYPE", "-o", "value", device],
        capture_output=True,
        text=True,
    )
    return result.stdout.strip()


def is_block_device(path):
    return Path(path).exists() and stat.S_ISBLK(Path(path).stat().st_mode)


def migrate_user_data(source, target_root):
    source = Path(source)
    target_root = Path(target_root)
    home_source = source / "home"
    if home_source.is_dir():
        run_privileged(
            [
                "rsync",
                "-aHAX",
                "--numeric-ids",
                "--",
                f"{home_source}/",
                f"{target_root}/home/",
            ]
        )
        print(f"Copied existing home data from {home_source}; the source was not changed.")
    else:
        print(f"No existing home directory found at {home_source}; @home is empty.")

    config_source = source / "etc" / "nixos"
    if config_source.is_dir():
        backup = target_root / "persist" / "etc" / "nixos-migration-backup"
        run_privileged(["mkdir", "-p", str(backup.parent)])
        run_privileged(
            [
                "rsync",
                "-aHAX",
                "--numeric-ids",
                "--",
                f"{config_source}/",
                f"{backup}/",
            ]
        )
        print(f"Copied existing NixOS configuration to {backup}; the source was not changed.")
    else:
        print(f"No existing NixOS configuration found at {config_source}.")


def create_ephemeral_subvolumes(device, esp_device, target_root, source_root=None):
    raw_target = Path(target_root).expanduser()
    if (
        not raw_target.is_absolute()
        or ".." in raw_target.parts
        or raw_target == Path("/")
    ):
        raise ValueError("Choose an absolute installation target without '..'.")
    target_root = raw_target.resolve()
    if not target_root.is_relative_to(Path("/mnt")) or target_root == Path("/mnt"):
        raise ValueError("Choose an installation target below /mnt, such as /mnt/target.")

    for path in (device, esp_device):
        if not is_block_device(path):
            raise ValueError(f"{path} is not an existing block device.")
    if Path(device).resolve() == Path(esp_device).resolve():
        raise ValueError("The Btrfs and EFI System Partition devices must be different.")
    if not shutil.which("btrfs") or not shutil.which("rsync"):
        raise RuntimeError("Btrfs setup requires btrfs-progs and rsync.")
    if not shutil.which("mount") or not shutil.which("umount"):
        raise RuntimeError("Btrfs setup requires mount and umount.")
    if filesystem_type(device) != "btrfs":
        raise ValueError(f"{device} is not a Btrfs filesystem; no formatting was performed.")
    if filesystem_type(esp_device) != "vfat":
        raise ValueError(f"{esp_device} is not a FAT EFI System Partition.")

    findmnt = shutil.which("findmnt")
    if not findmnt:
        raise RuntimeError("findmnt is required to verify the installation target.")
    mounted = subprocess.run(
        [findmnt, "--noheadings", "--mountpoint", str(target_root)],
        check=False,
        stdout=subprocess.DEVNULL,
        stderr=subprocess.DEVNULL,
    )
    if mounted.returncode == 0:
        raise ValueError(f"{target_root} is already a mount point.")
    if mounted.returncode != 1:
        raise RuntimeError(f"Could not verify whether {target_root} is mounted.")
    if target_root.exists() and any(target_root.iterdir()):
        raise ValueError(f"Installation target {target_root} must be empty.")

    source = Path(source_root).expanduser().resolve() if source_root else None
    if source is not None:
        if source == Path("/") or not source.is_dir():
            raise ValueError("The migration source must be an existing mounted root directory.")
        source_mount = subprocess.run(
            [findmnt, "--noheadings", "--mountpoint", str(source)],
            check=False,
            stdout=subprocess.DEVNULL,
            stderr=subprocess.DEVNULL,
        )
        if source_mount.returncode != 0:
            raise ValueError(f"Migration source {source} must be an exact mount point.")
        if (
            source == target_root
            or source.is_relative_to(target_root)
            or target_root.is_relative_to(source)
        ):
            raise ValueError("The migration source and installation target must be separate paths.")
    repository = ROOT.resolve()
    if repository.is_relative_to(target_root) or target_root.is_relative_to(repository):
        raise ValueError(
            "Run setup from a temporary checkout outside the installation target."
        )

    top = Path(tempfile.mkdtemp(prefix="my-nixos-btrfs-"))
    top_mounted = False
    target_mounted = False
    subvolumes = (
        "@root",
        "@root-blank",
        "@home",
        "@nix",
        "@log",
        "@persist",
        "@snapshots",
    )
    try:
        run_privileged(["mount", "-t", "btrfs", "-o", "subvolid=5", device, str(top)])
        top_mounted = True
        if ROOT.resolve().is_relative_to(top):
            raise ValueError(
                "Keep the setup repository outside the Btrfs volume being initialized."
            )
        conflicts = [name for name in subvolumes if (top / name).exists()]
        if conflicts:
            raise ValueError(
                "Refusing to overwrite existing Btrfs paths: " + ", ".join(conflicts)
            )

        for name in subvolumes:
            run_privileged(["btrfs", "subvolume", "create", str(top / name)])

        blank_dirs = [
            "boot",
            "home",
            "nix",
            "persist",
            ".snapshots",
            "var/log",
            "var/lib",
            "etc/nixos",
            "etc/ssh",
            "etc/NetworkManager/system-connections",
        ]
        run_privileged(
            ["mkdir", "-p"]
            + [str(top / "@root-blank" / directory) for directory in blank_dirs]
        )
        run_privileged(
            ["btrfs", "property", "set", "-ts", str(top / "@root-blank"), "ro", "true"]
        )

        run_privileged(["mkdir", "-p", str(target_root)])
        run_privileged(
            [
                "mount",
                "-t",
                "btrfs",
                "-o",
                "subvol=@root,compress=zstd,noatime",
                device,
                str(target_root),
            ]
        )
        target_mounted = True

        mounts = (
            ("@home", "home"),
            ("@nix", "nix"),
            ("@log", "var/log"),
            ("@persist", "persist"),
            ("@snapshots", ".snapshots"),
        )
        run_privileged(
            ["mkdir", "-p"]
            + [str(target_root / path) for _, path in mounts]
            + [str(target_root / "boot")]
        )
        for subvolume, mountpoint in mounts:
            run_privileged(
                [
                    "mount",
                    "-t",
                    "btrfs",
                    "-o",
                    f"subvol={subvolume},compress=zstd,noatime",
                    device,
                    str(target_root / mountpoint),
                ]
            )
        run_privileged(["mount", esp_device, str(target_root / "boot")])

        migrate_user_data(source or top, target_root)

        run_privileged(["mkdir", "-p", str(target_root / "persist" / "etc" / "nixos")])
        run_privileged(["umount", str(top)])
        top_mounted = False
        top.rmdir()
        return target_root
    except Exception:
        if top_mounted:
            run_privileged(["umount", str(top)])
            top_mounted = False
        if not top_mounted:
            top.rmdir()
        print(
            "No existing data was deleted. If creation had started, some new "
            "subvolumes may remain; inspect them before retrying."
        )
        if target_mounted:
            print(
                "Installation mounts may remain active; inspect the target before retrying."
            )
        raise


def configure_ephemeral_storage(confirm):
    device = input("Existing Btrfs partition (will not be formatted): ").strip()
    esp_device = input("Existing EFI System Partition (will not be formatted): ").strip()
    target_root = input("Installation target root [/mnt/target]: ").strip() or "/mnt/target"
    source_root = input(
        "Mounted old Linux root to copy /home and /etc/nixos from "
        "(blank to check the Btrfs top-level): "
    ).strip()
    if not confirm(
        f"Create subvolumes on {device}, mount {esp_device}, and copy existing data "
        "without deleting the source",
        default=False,
    ):
        print("Btrfs setup cancelled; no subvolumes were created.")
        return None
    return create_ephemeral_subvolumes(
        device,
        esp_device,
        target_root,
        source_root=source_root or None,
    )


def copy_repository_to_persist(target_root):
    target = Path(target_root) / "persist" / "etc" / "nixos"
    if target.exists() and any(target.iterdir()):
        raise ValueError(f"Refusing to overwrite non-empty persistent configuration at {target}.")
    run_privileged(["mkdir", "-p", str(target)])
    run_privileged(["rsync", "-aHAX", "--numeric-ids", "--", f"{ROOT}/", f"{target}/"])
    print(f"Copied this configuration repository to {target}.")


def prompt_yes_no(prompt):
    while True:
        answer = input(f"{prompt} (y/N): ").strip().lower()
        if answer in ("y", "yes"):
            return True
        if answer in ("", "n", "no"):
            return False
        print("Please answer y or n.")


def main():
    target_root = configure_ephemeral_storage(prompt_yes_no)
    if target_root is None:
        return 1
    copy_repository_to_persist(target_root)
    print(
        "Btrfs setup complete. Continue with `./scripts/nixos_setup.py` "
        "in the persistent repository."
    )
    return 0


if __name__ == "__main__":
    try:
        raise SystemExit(main())
    except (OSError, RuntimeError, subprocess.CalledProcessError, ValueError) as error:
        raise SystemExit(f"my-nixos-btrfs-setup: {error}")

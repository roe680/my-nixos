#!/usr/bin/env python3
import base64
import binascii
import json
import os
import re
import shutil
import subprocess
import tempfile
from datetime import datetime
from pathlib import Path

from btrfs_setup import configure_ephemeral_storage, copy_repository_to_persist

ROOT = Path(__file__).resolve().parent.parent
SETTINGS_FILE = ROOT / "hosts" / "nixos" / "machine-settings.nix"
HARDWARE_FILE = ROOT / "hardware" / "hardware-configuration.nix"
FACTER_FILE = ROOT / "hardware" / "facter.json"


def nix_string(value):
    if "\n" in value or "\r" in value or "${" in value:
        raise ValueError("Nix strings cannot contain newlines or interpolation.")
    return '"' + value.replace("\\", "\\\\").replace('"', '\\"') + '"'


def validate_hostname(value):
    if not re.fullmatch(r"[A-Za-z0-9][A-Za-z0-9-]{0,62}", value):
        raise ValueError("Use letters, numbers, and hyphens for the hostname.")
    return value


def validate_username(value):
    if not re.fullmatch(r"[a-z_][a-z0-9_-]*\$?", value):
        raise ValueError("Use a valid lowercase Linux username.")
    return value


def validate_hardware_profile(value):
    if value not in ("ux3405ca", "generic"):
        raise ValueError("Choose either 'ux3405ca' or 'generic'.")
    return value


def hardware_profile_for_model(vendor, product_name):
    is_ux3405ca = "asus" in vendor.casefold() and "ux3405ca" in product_name.casefold()
    return "ux3405ca" if is_ux3405ca else "generic"


def detect_hardware_profile():
    vendor_file = Path("/sys/class/dmi/id/sys_vendor")
    product_file = Path("/sys/class/dmi/id/product_name")
    try:
        vendor = vendor_file.read_text(encoding="utf-8").strip().lower()
        product_name = product_file.read_text(encoding="utf-8").strip().lower()
    except OSError:
        return "generic"
    return hardware_profile_for_model(vendor, product_name)


def validate_uuid(value):
    if not re.fullmatch(r"[A-Za-z0-9-]+", value):
        raise ValueError("The filesystem UUID may contain only letters, numbers, and hyphens.")
    return value


def validate_mount_point(value):
    path = Path(value)
    if not path.is_absolute() or ".." in path.parts or value in ("/", "//"):
        raise ValueError("Use an absolute mount path other than /, without '..'.")
    if "\n" in value or "\r" in value or "${" in value:
        raise ValueError("The mount path contains unsupported characters.")
    return value.rstrip("/")


def remove_windows_mount(config_text, mount_point="/mnt/windows"):
    pattern = re.compile(
        r'(?ms)^    "' + re.escape(mount_point) + r'" = \{\n.*?^    \};\n'
    )
    return pattern.sub("", config_text, count=1)

def validate_windows_handle(value):
    if value and not re.fullmatch(r"[A-Za-z0-9]+", value):
        raise ValueError("The EFI device handle may contain only letters and numbers.")
    return value or None


def validate_remote(value):
    if not re.fullmatch(r"[A-Za-z0-9_.-]+:[^\r\n]*", value):
        raise ValueError("Enter an rclone remote in the form 'remote:' or 'remote:path'.")
    return value


def validate_home_path(value):
    path = Path(value)
    if (
        not value
        or path.is_absolute()
        or any(part in ("", ".", "..") for part in value.split("/"))
        or "\n" in value
        or "\r" in value
        or "${" in value
    ):
        raise ValueError("Use a relative path under your home directory, without '.' or '..'.")
    return value


def read_ssh_public_keys(path):
    key_path = Path(path).expanduser()
    try:
        lines = key_path.read_text(encoding="utf-8").splitlines()
    except OSError as error:
        raise ValueError(f"Cannot read public key file: {error}") from error

    keys = []
    for line in lines:
        fields = line.split()
        if not fields:
            continue
        if len(fields) < 2:
            raise ValueError("Invalid SSH public key line.")
        key_type, key_data = fields[:2]
        if not (
            key_type.startswith("ssh-")
            or key_type.startswith("ecdsa-sha2-")
            or key_type.startswith("sk-")
        ):
            raise ValueError("The file must contain OpenSSH public keys, not private keys.")
        try:
            base64.b64decode(key_data, validate=True)
        except (binascii.Error, ValueError) as error:
            raise ValueError("Invalid SSH public key encoding.") from error
        keys.append(f"{key_type} {key_data}")

    if not keys:
        raise ValueError("No SSH public keys were found in that file.")
    return keys


def prompt_validated(prompt, validator, default=None):
    while True:
        suffix = f" [{default}]" if default is not None else ""
        value = input(f"{prompt}{suffix}: ").strip()
        if not value and default is not None:
            value = default
        try:
            return validator(value)
        except ValueError as error:
            print(error)


def prompt_yes_no(prompt, default=False):
    hint = "Y/n" if default else "y/N"
    while True:
        answer = input(f"{prompt} ({hint}): ").strip().lower()
        if not answer:
            return default
        if answer in ("y", "yes"):
            return True
        if answer in ("n", "no"):
            return False
        print("Please answer y or n.")


def collect_settings():
    print("Machine-specific NixOS settings (no partitions will be formatted or changed).")
    hostname = prompt_validated("Hostname", validate_hostname, "nixos")
    username = prompt_validated("Username", validate_username, "roe")
    detected_profile = detect_hardware_profile()
    print(f"Detected hardware profile: {detected_profile}")
    hardware_profile = prompt_validated(
        "Hardware profile (ux3405ca/generic)", validate_hardware_profile, detected_profile
    )
    ephemeral_root = prompt_yes_no(
        "Enable Btrfs root reset at every boot (new installation only)", default=False
    )
    secure_boot = prompt_yes_no(
        "Enable Secure Boot with Lanzaboote (key enrollment remains manual)", default=False
    )

    ssh_key_path = input(
        "Path to an SSH public key for remote login (blank to skip): "
    ).strip()
    ssh_authorized_keys = read_ssh_public_keys(ssh_key_path) if ssh_key_path else []

    windows_dual_boot = prompt_yes_no(
        "Enable Windows dual-boot integration", default=False
    )
    windows = None
    windows_efi_handle = None
    if windows_dual_boot:
        windows_uuid = input("Windows filesystem UUID (blank to skip NTFS mounting): ").strip()
        if windows_uuid:
            windows = {
                "uuid": validate_uuid(windows_uuid),
                "mountPoint": prompt_validated(
                    "Windows mount path", validate_mount_point, "/mnt/windows"
                ),
            }

        efi_handle = input(
            "Windows EFI device handle for a separate ESP "
            "(blank if same ESP or no custom entry): "
        ).strip()
        windows_efi_handle = validate_windows_handle(efi_handle)

    rclone_mounts = []
    count_text = input("Number of rclone mounts to configure [0]: ").strip() or "0"
    if not count_text.isdigit():
        raise ValueError("Enter a non-negative number of rclone mounts.")
    count = int(count_text)
    if count > 32:
        raise ValueError("Configure at most 32 rclone mounts.")
    for index in range(count):
        print(f"Rclone mount {index + 1}")
        remote = prompt_validated("Remote (for example drive:)", validate_remote)
        path = prompt_validated(
            "Mount directory relative to the home directory", validate_home_path
        )
        rclone_mounts.append({"remote": remote, "path": path})

    return {
        "hostname": hostname,
        "username": username,
        "hardwareProfile": hardware_profile,
        "ephemeralRoot": ephemeral_root,
        "secureBoot": secure_boot,
        "windowsDualBoot": windows_dual_boot,
        "windows": windows,
        "windowsEfiDeviceHandle": windows_efi_handle,
        "rcloneMounts": rclone_mounts,
        "sshAuthorizedKeys": ssh_authorized_keys,
    }


def render_settings(settings):
    lines = [
        "{",
        f"  hostname = {nix_string(settings['hostname'])};",
        f"  username = {nix_string(settings['username'])};",
        f"  hardwareProfile = {nix_string(settings['hardwareProfile'])};",
        "  ephemeralRoot = " + ("true" if settings["ephemeralRoot"] else "false") + ";",
        "  secureBoot = " + ("true" if settings.get("secureBoot", False) else "false") + ";",
        "  windowsDualBoot = " + ("true" if settings["windowsDualBoot"] else "false") + ";",
        "",
    ]
    windows = settings["windows"]
    if windows is None:
        lines.append("  windows = null;")
    else:
        lines.extend(
            [
                "  windows = {",
                f"    uuid = {nix_string(windows['uuid'])};",
                f"    mountPoint = {nix_string(windows['mountPoint'])};",
                "  };",
            ]
        )

    handle = settings["windowsEfiDeviceHandle"]
    lines.append(
        "  windowsEfiDeviceHandle = "
        + ("null" if handle is None else nix_string(handle))
        + ";"
    )
    lines.append("  rcloneMounts = [")
    for mount in settings["rcloneMounts"]:
        lines.append(
            "    { "
            f"remote = {nix_string(mount['remote'])}; "
            f"path = {nix_string(mount['path'])}; "
            "}"
        )
    lines.extend(["  ];", "}", ""])
    lines.insert(
        -2,
        "  sshAuthorizedKeys = [ "
        + " ".join(nix_string(key) for key in settings["sshAuthorizedKeys"])
        + " ];",
    )
    return "\n".join(lines)


def generate_hardware_config(target_root, windows_mount_point="/mnt/windows"):
    target_root = Path(target_root).expanduser().resolve()
    if target_root == Path("/"):
        raise ValueError("Refusing to regenerate hardware configuration from the running root.")
    if not target_root.is_dir():
        raise ValueError(f"{target_root} is not a directory.")

    findmnt = shutil.which("findmnt")
    if not findmnt:
        raise RuntimeError("findmnt is required to verify the mounted target root.")
    try:
        subprocess.run(
            [findmnt, "--noheadings", "--mountpoint", str(target_root)],
            check=True,
            stdout=subprocess.DEVNULL,
            stderr=subprocess.DEVNULL,
        )
    except subprocess.CalledProcessError as error:
        raise ValueError(
            f"{target_root} is not a mount point; mount the target root first."
        ) from error

    command_prefix = []
    if os.geteuid() != 0:
        sudo = shutil.which("sudo")
        if not sudo:
            raise RuntimeError("Run as root or install sudo to generate hardware configuration.")
        command_prefix = [sudo]

    nixos_generate_config = shutil.which("nixos-generate-config")
    if not nixos_generate_config:
        raise RuntimeError("nixos-generate-config is required to detect target filesystems.")
    nix = shutil.which("nix")
    if not nix:
        raise RuntimeError("The nix command is required to generate a NixOS Facter report.")
    nix_instantiate = shutil.which("nix-instantiate")
    if not nix_instantiate:
        raise RuntimeError("nix-instantiate is required to validate generated configuration.")

    with tempfile.TemporaryDirectory(prefix="nixos-hardware-") as temporary:
        temporary = Path(temporary)
        generated = temporary / "hardware-configuration.nix"
        facter_report = temporary / "facter.json"

        # Facter describes the live machine. nixos-generate-config is still
        # needed because Facter intentionally does not generate fileSystems.
        subprocess.run(
            command_prefix
            + [nixos_generate_config, "--root", str(target_root), "--dir", str(temporary)],
            check=True,
        )
        if not generated.is_file():
            raise RuntimeError("nixos-generate-config did not create hardware-configuration.nix.")

        generated_text = generated.read_text(encoding="utf-8")
        generated.write_text(
            remove_windows_mount(generated_text, windows_mount_point),
            encoding="utf-8",
        )

        subprocess.run(
            command_prefix + [nix, "run", "nixpkgs#nixos-facter", "--", "-o", str(facter_report)],
            check=True,
        )
        if not facter_report.is_file():
            raise RuntimeError("nixos-facter did not create facter.json.")
        try:
            report = json.loads(facter_report.read_text(encoding="utf-8"))
        except (OSError, json.JSONDecodeError) as error:
            raise RuntimeError(f"nixos-facter produced invalid JSON: {error}") from error
        if not isinstance(report, dict) or not {"version", "system", "hardware"} <= report.keys():
            raise RuntimeError("nixos-facter report is missing required top-level fields.")

        subprocess.run([nix_instantiate, "--parse", str(generated)], check=True)

        timestamp = datetime.now().strftime("%Y%m%d-%H%M%S-%f")
        for destination, name in (
            (HARDWARE_FILE, "hardware-configuration.nix"),
            (FACTER_FILE, "facter.json"),
        ):
            if destination.exists():
                backup = destination.with_name(f"{name}.backup-{timestamp}")
                shutil.copy2(destination, backup)
                print(f"Previous {name} backed up to {backup.name}.")

        shutil.copy2(generated, HARDWARE_FILE)
        shutil.copy2(facter_report, FACTER_FILE)
        print(f"Generated filesystem configuration saved to {HARDWARE_FILE.name}.")
        print(f"NixOS Facter report saved to {FACTER_FILE.name}.")
        print("Review facter.json for hardware identifiers before committing it.")
        print("If this is a Git flake, add hardware/facter.json to the Git index before evaluating.")


def save_settings(settings):
    if SETTINGS_FILE.exists():
        timestamp = datetime.now().strftime("%Y%m%d-%H%M%S-%f")
        backup = SETTINGS_FILE.with_name(f"machine-settings.nix.backup-{timestamp}")
        shutil.copy2(SETTINGS_FILE, backup)
        print(f"Previous machine settings backed up to {backup.name}.")

    temporary = None
    try:
        with tempfile.NamedTemporaryFile(
            "w",
            encoding="utf-8",
            dir=ROOT,
            prefix=".machine-settings-",
            suffix=".tmp",
            delete=False,
        ) as output:
            temporary = Path(output.name)
            output.write(render_settings(settings))
        os.replace(temporary, SETTINGS_FILE)
    finally:
        if temporary is not None:
            temporary.unlink(missing_ok=True)


def main():
    settings = collect_settings()
    if SETTINGS_FILE.exists() and not prompt_yes_no(
        f"Overwrite {SETTINGS_FILE.name}", default=False
    ):
        print("Setup cancelled; no settings were written.")
        return 1

    target_root = None
    if settings["ephemeralRoot"] and prompt_yes_no(
        "Create and mount the ephemeral Btrfs subvolumes automatically", default=False
    ):
        target_root = configure_ephemeral_storage(prompt_yes_no)

    save_settings(settings)
    print(f"Saved machine settings to {SETTINGS_FILE.name}.")

    if prompt_yes_no(
        "Generate filesystem configuration and a NixOS Facter report",
        default=False,
    ):
        default_target = target_root or "/mnt"
        hardware_target = (
            input(f"Target root mount path [{default_target}]: ").strip() or default_target
        )
        windows_mount_point = (
            settings["windows"]["mountPoint"] if settings["windows"] is not None else "/mnt/windows"
        )
        generate_hardware_config(hardware_target, windows_mount_point)

    if target_root is not None:
        copy_repository_to_persist(target_root)

    print("After installing NixOS, run `make rclone-setup` to configure cloud credentials.")
    return 0


if __name__ == "__main__":
    try:
        raise SystemExit(main())
    except (OSError, RuntimeError, subprocess.CalledProcessError, ValueError) as error:
        raise SystemExit(f"my-nixos-setup: {error}")

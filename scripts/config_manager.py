#!/usr/bin/env python3
"""Interactive manager for machine settings and flake maintenance.

Uses only the Python standard library. Run with: make config
"""
from __future__ import annotations

import curses
import json
import os
import re
import shutil
import subprocess
import sys
import tempfile
from datetime import datetime
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
SETTINGS_FILE = ROOT / "hosts/nixos/machine-settings.nix"
LOCK_FILE = ROOT / "flake.lock"
sys.path.insert(0, str(ROOT / "scripts"))
import nixos_setup  # noqa: E402


class Cancelled(Exception):
    pass


def run_command(command: list[str], *, cwd: Path = ROOT) -> int:
    """Run a command outside curses so normal terminal output remains usable."""
    curses.def_prog_mode()
    curses.endwin()
    print("\n$", " ".join(command), flush=True)
    result = subprocess.run(command, cwd=cwd, check=False)
    input("\nPress Enter to return to the manager...")
    curses.reset_prog_mode()
    curses.curs_set(0)
    return result.returncode


def load_settings() -> dict:
    result = subprocess.run(
        ["nix", "eval", "--json", "--file", str(SETTINGS_FILE)],
        cwd=ROOT,
        text=True,
        capture_output=True,
        check=False,
    )
    if result.returncode:
        raise RuntimeError(result.stderr.strip() or "Could not evaluate machine-settings.nix")
    settings = json.loads(result.stdout)
    if not isinstance(settings, dict):
        raise ValueError("machine-settings.nix must evaluate to an attribute set.")
    settings.setdefault("hostname", "nixos")
    settings.setdefault("username", "roe")
    settings.setdefault("hardwareProfile", "generic")
    settings.setdefault("ephemeralRoot", False)
    settings.setdefault("secureBoot", False)
    settings.setdefault("windowsDualBoot", False)
    settings.setdefault("windows", None)
    settings.setdefault("windowsEfiDeviceHandle", None)
    settings["rcloneMounts"] = settings.get("rcloneMounts") or []
    settings["sshAuthorizedKeys"] = settings.get("sshAuthorizedKeys") or []
    return settings


def save_settings(settings: dict) -> Path | None:
    rendered = nixos_setup.render_settings(settings)
    backup = None
    if SETTINGS_FILE.exists():
        stamp = datetime.now().strftime("%Y%m%d-%H%M%S-%f")
        backup = SETTINGS_FILE.with_name(f"machine-settings.nix.backup-{stamp}")
        shutil.copy2(SETTINGS_FILE, backup)
    fd, temporary = tempfile.mkstemp(prefix=".machine-settings-", suffix=".tmp", dir=ROOT)
    try:
        with os.fdopen(fd, "w", encoding="utf-8") as stream:
            stream.write(rendered)
            stream.flush()
            os.fsync(stream.fileno())
        os.replace(temporary, SETTINGS_FILE)
    finally:
        Path(temporary).unlink(missing_ok=True)
    return backup


def flake_inputs() -> list[str]:
    lock = json.loads(LOCK_FILE.read_text(encoding="utf-8"))
    root_node = lock["nodes"][lock["root"]]
    inputs = root_node.get("inputs", {})
    return sorted(name for name in inputs if name != "self")


def insert_flake_input(flake_text: str, name: str, url: str) -> str:
    if not url.strip():
        raise ValueError("A non-empty flake URL is required.")
    if not re.fullmatch(r"[A-Za-z][A-Za-z0-9_-]*", name):
        raise ValueError("Input names must start with a letter and contain only letters, digits, '_' or '-'.")
    nix_url = nixos_setup.nix_string(url)
    if re.search(rf"(?m)^\s*{re.escape(name)}(?:\s*=|\s*\.)", flake_text):
        raise ValueError(f"Flake input '{name}' already exists.")
    lines = flake_text.splitlines(keepends=True)
    for index, line in enumerate(lines):
        if re.match(r"^\s*inputs\s*=\s*\{\s*$", line):
            lines.insert(index + 1, f"    {name}.url = {nix_url};\n")
            return "".join(lines)
    raise ValueError("Could not find the top-level 'inputs = {' block in flake.nix.")

def docs_audit() -> list[str]:
    docs = (ROOT / "INSTALLATION.md").read_text(encoding="utf-8")
    required = {
        "machine-settings.nix": "machine-specific settings",
        "secureBoot": "Secure Boot toggle",
        "windowsDualBoot": "Windows dual-boot toggle",
        "nix flake lock --update-input": "flake input update procedure",
        "make config": "interactive configuration manager",
        "nixos-rebuild dry-build": "pre-switch build validation",
    }
    return [f"INSTALLATION.md is missing documentation for {label} ({token})."
            for token, label in required.items() if token not in docs]


class UI:
    def __init__(self, screen):
        self.screen = screen
        self.screen.keypad(True)
        curses.curs_set(0)

    def draw(self, title: str, lines: list[str], footer: str = "↑↓ Move  Enter Select  q Back"):
        self.screen.erase()
        height, width = self.screen.getmaxyx()
        self.screen.addnstr(0, 2, title, max(0, width - 4), curses.A_BOLD)
        self.screen.addnstr(1, 2, "─" * max(0, width - 4), max(0, width - 4))
        for index, line in enumerate(lines[: max(0, height - 5)], start=3):
            self.screen.addnstr(index, 2, line, max(0, width - 4))
        self.screen.addnstr(height - 2, 2, footer, max(0, width - 4), curses.A_DIM)
        self.screen.refresh()

    def message(self, title: str, message: str):
        self.draw(title, message.splitlines() or [""], "Enter to continue")
        self.screen.getch()

    def choose(self, title: str, options: list[str], *, allow_back: bool = True) -> int | None:
        if not options:
            return None
        selected = 0
        while True:
            self.draw(title, [("› " if i == selected else "  ") + item
                              for i, item in enumerate(options)])
            key = self.screen.getch()
            if key in (curses.KEY_UP, ord("k")):
                selected = (selected - 1) % len(options)
            elif key in (curses.KEY_DOWN, ord("j")):
                selected = (selected + 1) % len(options)
            elif key in (curses.KEY_ENTER, 10, 13):
                return selected
            elif allow_back and key in (27, ord("q")):
                return None

    def multi_select(self, title: str, options: list[str]) -> list[int]:
        selected = set(range(len(options)))
        cursor = 0
        while True:
            lines = [("[x] " if i in selected else "[ ] ") + item
                     for i, item in enumerate(options)]
            self.draw(title, lines, "↑↓ Move  Space Toggle  a All/None  Enter Confirm  q Cancel")
            key = self.screen.getch()
            if key in (curses.KEY_UP, ord("k")):
                cursor = (cursor - 1) % len(options)
            elif key in (curses.KEY_DOWN, ord("j")):
                cursor = (cursor + 1) % len(options)
            elif key == ord(" "):
                if cursor in selected:
                    selected.remove(cursor)
                else:
                    selected.add(cursor)
            elif key == ord("a"):
                selected = set() if len(selected) == len(options) else set(range(len(options)))
            elif key in (curses.KEY_ENTER, 10, 13):
                return sorted(selected)
            elif key in (27, ord("q")):
                raise Cancelled

    def ask_yes_no(self, prompt: str, default: bool) -> bool:
        answer = self.choose(prompt, [f"Yes{'  (default)' if default else ''}",
                                      f"No{'  (default)' if not default else ''}"])
        return default if answer is None else answer == 0

    def text_input(self, prompt: str, default: str = "", *, keep_default_on_empty: bool = True) -> str:
        height, width = self.screen.getmaxyx()
        self.screen.erase()
        self.screen.addnstr(1, 2, prompt, width - 4, curses.A_BOLD)
        self.screen.addnstr(3, 2, f"Current: {default}", width - 4)
        self.screen.addnstr(5, 2, "> ", 2)
        curses.echo()
        curses.curs_set(1)
        raw = self.screen.getstr(5, 4, max(1, width - 6))
        curses.noecho()
        curses.curs_set(0)
        value = raw.decode("utf-8", errors="replace").strip()
        return value if value or not keep_default_on_empty else default


def edit_machine_settings(ui: UI):
    settings = load_settings()
    original = json.dumps(settings, sort_keys=True)
    while True:
        summary = [
            f"Hostname: {settings['hostname']}",
            f"Username: {settings['username']}",
            f"Hardware profile: {settings['hardwareProfile']}",
            f"Ephemeral root: {settings['ephemeralRoot']}",
            f"Secure Boot: {settings['secureBoot']}",
            f"Windows dual-boot: {settings['windowsDualBoot']}",
            "Edit hostname", "Edit username", "Edit hardware profile",
            "Toggle ephemeral root", "Toggle Secure Boot", "Toggle Windows dual-boot",
            "Edit Windows mount / EFI handle", "Save and return", "Discard",
        ]
        action = ui.choose("Machine settings", summary)
        if action is None or action == 14:
            return
        if action == 6:
            value = ui.text_input("Hostname", settings["hostname"])
            try:
                settings["hostname"] = nixos_setup.validate_hostname(value)
            except ValueError as error:
                ui.message("Invalid hostname", str(error))
        elif action == 7:
            value = ui.text_input("Username", settings["username"])
            try:
                settings["username"] = nixos_setup.validate_username(value)
            except ValueError as error:
                ui.message("Invalid username", str(error))
        elif action == 8:
            choice = ui.choose("Hardware profile", ["generic", "ux3405ca"])
            if choice is not None:
                settings["hardwareProfile"] = ["generic", "ux3405ca"][choice]
        elif action == 9:
            enabling = not settings["ephemeralRoot"]
            if enabling and ui.choose(
                "Ephemeral root is intended for a prepared new installation. Enable it?",
                ["Enable", "Cancel"],
            ) != 0:
                continue
            settings["ephemeralRoot"] = enabling
        elif action == 10:
            enabling = not settings["secureBoot"]
            if enabling and ui.choose(
                "Secure Boot requires key creation/enrollment and firmware setup. Enable Lanzaboote configuration?",
                ["Enable", "Cancel"],
            ) != 0:
                continue
            settings["secureBoot"] = enabling
        elif action == 11:
            enabled = not settings["windowsDualBoot"]
            settings["windowsDualBoot"] = enabled
            if not enabled:
                settings["windows"] = None
                settings["windowsEfiDeviceHandle"] = None
        elif action == 12:
            if not settings["windowsDualBoot"]:
                ui.message("Windows integration is disabled",
                           "Enable Windows dual-boot first.")
                continue
            current = settings.get("windows") or {}
            uuid = ui.text_input("Windows NTFS UUID (blank to skip mount)", current.get("uuid", ""), keep_default_on_empty=False)
            if uuid:
                try:
                    settings["windows"] = {
                        "uuid": nixos_setup.validate_uuid(uuid),
                        "mountPoint": nixos_setup.validate_mount_point(
                            ui.text_input("Windows mount point", current.get("mountPoint", "/mnt/windows"))
                        ),
                    }
                except ValueError as error:
                    ui.message("Invalid Windows mount", str(error))
                    continue
            else:
                settings["windows"] = None
            handle = ui.text_input("Windows EFI handle (blank if not needed)",
                                   settings.get("windowsEfiDeviceHandle") or "",
                                   keep_default_on_empty=False)
            try:
                settings["windowsEfiDeviceHandle"] = nixos_setup.validate_windows_handle(handle)
            except ValueError as error:
                ui.message("Invalid EFI handle", str(error))
        elif action == 13:
            if json.dumps(settings, sort_keys=True) == original:
                ui.message("No changes", "Machine settings were not changed.")
                return
            try:
                backup = save_settings(settings)
                ui.message("Settings saved",
                           f"Updated {SETTINGS_FILE.relative_to(ROOT)}\nBackup: {backup.name if backup else 'none'}")
            except Exception as error:
                ui.message("Save failed", str(error))
            return


def add_flake_input(ui: UI):
    flake_file = ROOT / "flake.nix"
    try:
        name = ui.text_input("New flake input name")
        url = ui.text_input("Flake URL (for example github:owner/repository)")
        original_flake = flake_file.read_text(encoding="utf-8")
        updated_flake = insert_flake_input(original_flake, name, url)
    except (OSError, ValueError) as error:
        ui.message("Cannot add input", str(error))
        return
    if ui.choose(f"Add {name} = {url} to flake.nix and resolve flake.lock?", ["Add input", "Cancel"]) != 0:
        return
    stamp = datetime.now().strftime("%Y%m%d-%H%M%S-%f")
    flake_backup = flake_file.with_name(f"flake.nix.backup-{stamp}")
    lock_backup = LOCK_FILE.with_name(f"flake.lock.backup-{stamp}")
    shutil.copy2(flake_file, flake_backup)
    shutil.copy2(LOCK_FILE, lock_backup)
    flake_file.write_text(updated_flake, encoding="utf-8")
    status = run_command(["nix", "flake", "lock"])
    if status:
        shutil.copy2(flake_backup, flake_file)
        shutil.copy2(lock_backup, LOCK_FILE)
        ui.message("Input addition rolled back",
                   f"nix flake lock failed (exit {status}).\nflake.nix and flake.lock were restored.")
        return
    ui.message("Flake input added",
               f"Added {name}.url.\nBackups: {flake_backup.name}, {lock_backup.name}\nReview both files with git diff.")

def update_inputs(ui: UI):
    inputs = flake_inputs()
    if not inputs:
        ui.message("Flake inputs", "No inputs were found in flake.lock.")
        return
    try:
        selected = ui.multi_select("Select flake inputs to update", inputs)
    except Cancelled:
        return
    if not selected:
        ui.message("No inputs selected", "flake.lock was not changed.")
        return
    names = [inputs[index] for index in selected]
    if ui.choose("Update selected inputs?\n" + "\n".join(names), ["Update", "Cancel"]) != 0:
        return
    stamp = datetime.now().strftime("%Y%m%d-%H%M%S-%f")
    backup = LOCK_FILE.with_name(f"flake.lock.backup-{stamp}")
    shutil.copy2(LOCK_FILE, backup)
    for name in names:
        status = run_command(["nix", "flake", "lock", "--update-input", name])
        if status:
            shutil.copy2(backup, LOCK_FILE)
            ui.message("Update rolled back",
                       f"Updating {name} failed (exit {status}).\nflake.lock was restored from {backup.name}.")
            return
    ui.message("Flake inputs updated", "Updated: " + ", ".join(names) +
               f"\nBackup: {backup.name}\nReview flake.lock with git diff before rebuilding.")


def validate(ui: UI):
    checks = [
        ["python3", "-m", "unittest", "discover", "-s", "scripts"],
        ["nix", "flake", "check", "--no-build"],
    ]
    for command in checks:
        status = run_command(command)
        if status:
            ui.message("Validation failed", f"{' '.join(command)}\nExit code: {status}")
            return
    try:
        settings = load_settings()
    except Exception as error:
        ui.message("Settings evaluation failed", str(error))
        return
    status = run_command([
        "nixos-rebuild", "dry-build", "--flake", f".#{settings['hostname']}",
        "--option", "accept-flake-config", "true",
    ])
    ui.message("Validation complete" if status == 0 else "Dry build failed",
               "All checks passed. No system changes were applied." if status == 0
               else f"dry-build exited with {status}. No switch was performed.")


def rebuild_switch(ui: UI):
    try:
        settings = load_settings()
    except Exception as error:
        ui.message("Settings evaluation failed", str(error))
        return
    hostname = settings["hostname"]
    status = run_command([
        "nixos-rebuild", "dry-build", "--flake", f".#{hostname}",
        "--option", "accept-flake-config", "true",
    ])
    if status:
        ui.message("Dry build failed", "Switch was not attempted.")
        return
    if ui.choose(f"Dry build succeeded. Switch to .#{hostname} now?",
                 ["Run sudo nixos-rebuild switch", "Cancel"]) != 0:
        return
    status = run_command([
        "sudo", "nixos-rebuild", "switch", "--flake", f".#{hostname}",
        "--no-reexec", "--option", "accept-flake-config", "true",
    ])
    ui.message("Switch complete" if status == 0 else "Switch failed",
               "NixOS switch finished successfully." if status == 0
               else f"nixos-rebuild exited with {status}. Check the output above.")


def main_menu(screen):
    ui = UI(screen)
    while True:
        choice = ui.choose("my-nixos · Configuration Manager", [
            "Machine settings  (hostname, hardware, Secure Boot, Windows)",
            "Add flake input  (flake.nix + flake.lock)",
            "Update flake inputs  (flake.lock)",
            "Validate configuration  (tests, flake check, dry-build)",
            "Apply configuration  (dry-build → confirmation → switch)",
            "Audit INSTALLATION.md documentation",
            "Exit",
        ])
        if choice is None or choice == 6:
            return
        if choice == 0:
            edit_machine_settings(ui)
        elif choice == 1:
            add_flake_input(ui)
        elif choice == 2:
            update_inputs(ui)
        elif choice == 3:
            validate(ui)
        elif choice == 4:
            rebuild_switch(ui)
        elif choice == 5:
            issues = docs_audit()
            ui.message("Documentation audit",
                       "\n".join(issues) if issues else
                       "Required implementation topics are present in INSTALLATION.md.\nThis is a keyword coverage check, not a semantic proof.")


def main() -> int:
    if not sys.stdin.isatty() or not sys.stdout.isatty():
        print("config-manager requires an interactive terminal.", file=sys.stderr)
        return 2
    try:
        curses.wrapper(main_menu)
    except (OSError, RuntimeError, ValueError, json.JSONDecodeError) as error:
        print(f"my-nixos-config: {error}", file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    raise SystemExit(main())

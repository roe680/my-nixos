import tempfile
import unittest
from pathlib import Path
from subprocess import CalledProcessError
from unittest.mock import patch

from nixos_setup import (
    collect_settings,
    generate_hardware_config,
    hardware_profile_for_model,
    nix_string,
    read_ssh_public_keys,
    remove_windows_mount,
    render_settings,
    validate_home_path,
    validate_hardware_profile,
    validate_mount_point,
    validate_remote,
)
from dmmgameplayer_uri import find_running_player, valid_uri


class SetupTests(unittest.TestCase):
    def test_generated_windows_mount_is_removed_but_other_mounts_remain(self):
        generated = """{
  fileSystems = {
    "/mnt/windows" = {
      device = "/dev/disk/by-uuid/ABCD";
      fsType = "ntfs3";
      options = [ "nofail" ];
    };
    "/" = {
      device = "/dev/disk/by-uuid/ROOT";
      fsType = "btrfs";
    };
  };
}
"""
        filtered = remove_windows_mount(generated)
        self.assertNotIn("/mnt/windows", filtered)
        self.assertIn('"/" = {', filtered)

    def test_windows_efi_handle_is_independent_of_ntfs_mount(self):
        with (
            patch("nixos_setup.prompt_validated", side_effect=["new-host", "roe", "generic"]),
            patch("nixos_setup.detect_hardware_profile", return_value="generic"),
            patch("nixos_setup.prompt_yes_no", side_effect=[False, False, True]),
            patch("builtins.input", side_effect=["", "", "HD0b", "0"]),
        ):
            settings = collect_settings()

        self.assertTrue(settings["windowsDualBoot"])
        self.assertIsNone(settings["windows"])
        self.assertEqual(settings["windowsEfiDeviceHandle"], "HD0b")

    def test_windows_dual_boot_can_be_disabled(self):
        with (
            patch("nixos_setup.prompt_validated", side_effect=["new-host", "roe", "generic"]),
            patch("nixos_setup.detect_hardware_profile", return_value="generic"),
            patch("nixos_setup.prompt_yes_no", side_effect=[False, False, False]),
            patch("builtins.input", side_effect=["", "0"]),
        ):
            settings = collect_settings()

        self.assertFalse(settings["windowsDualBoot"])
        self.assertIsNone(settings["windows"])
        self.assertIsNone(settings["windowsEfiDeviceHandle"])

    def test_nix_string_escapes_quotes_and_backslashes(self):
        self.assertEqual(nix_string('C:\\data\\"disk'), '"C:\\\\data\\\\\\"disk"')

    def test_render_settings_keeps_credentials_out_and_formats_mounts(self):
        rendered = render_settings(
            {
                "hostname": "new-host",
                "username": "roe",
                "hardwareProfile": "ux3405ca",
                "ephemeralRoot": False,
                "secureBoot": True,
                "windowsDualBoot": True,
                "windows": {"uuid": "ABCD1234", "mountPoint": "/mnt/windows"},
                "windowsEfiDeviceHandle": None,
                "rcloneMounts": [{"remote": "drive:", "path": "cloud/drive"}],
                "sshAuthorizedKeys": ["ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIA"],
            }
        )

        self.assertIn('hostname = "new-host";', rendered)
        self.assertIn('hardwareProfile = "ux3405ca";', rendered)
        self.assertIn("ephemeralRoot = false;", rendered)
        self.assertIn("secureBoot = true;", rendered)
        self.assertIn("windowsDualBoot = true;", rendered)
        self.assertIn('mountPoint = "/mnt/windows";', rendered)
        self.assertIn('{ remote = "drive:"; path = "cloud/drive"; }', rendered)
        self.assertIn("ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIA", rendered)
        self.assertNotIn("password", rendered)

    def test_render_settings_enables_ephemeral_root_when_selected(self):
        rendered = render_settings(
            {
                "hostname": "new-host",
                "username": "roe",
                "hardwareProfile": "ux3405ca",
                "ephemeralRoot": True,
                "secureBoot": False,
                "windowsDualBoot": False,
                "windows": None,
                "windowsEfiDeviceHandle": None,
                "rcloneMounts": [],
                "sshAuthorizedKeys": [],
            }
        )

        self.assertIn("ephemeralRoot = true;", rendered)
        self.assertIn("secureBoot = false;", rendered)
        self.assertIn("windowsDualBoot = false;", rendered)

    def test_mount_paths_must_stay_in_their_allowed_roots(self):
        self.assertEqual(validate_mount_point("/mnt/windows"), "/mnt/windows")
        self.assertEqual(validate_home_path("cloud/photos"), "cloud/photos")
        with self.assertRaises(ValueError):
            validate_mount_point("/../../etc")
        with self.assertRaises(ValueError):
            validate_home_path("../outside")

    def test_rclone_remote_requires_remote_name(self):
        self.assertEqual(validate_remote("drive:photos"), "drive:photos")
        with self.assertRaises(ValueError):
            validate_remote("not-a-remote")

    def test_hardware_profile_accepts_only_supported_profiles(self):
        self.assertEqual(validate_hardware_profile("ux3405ca"), "ux3405ca")
        self.assertEqual(validate_hardware_profile("generic"), "generic")
        with self.assertRaises(ValueError):
            validate_hardware_profile("unknown")

    def test_hardware_profile_detection(self):
        self.assertEqual(
            hardware_profile_for_model("ASUSTeK COMPUTER INC.", "Zenbook UX3405CA"),
            "ux3405ca",
        )
        self.assertEqual(
            hardware_profile_for_model("ASUSTeK COMPUTER INC.", "ROG Zephyrus"),
            "generic",
        )
        self.assertEqual(
            hardware_profile_for_model("Acme Computers", "UX3405CA"),
            "generic",
        )

    def test_reads_only_ssh_public_key_files(self):
        with tempfile.TemporaryDirectory() as temporary:
            public_key = Path(temporary) / "id_ed25519.pub"
            public_key.write_text("ssh-ed25519 YWJjZA== test-key\n", encoding="utf-8")
            self.assertEqual(
                read_ssh_public_keys(str(public_key)),
                ["ssh-ed25519 YWJjZA=="],
            )

            public_key.write_text("-----BEGIN OPENSSH PRIVATE KEY-----\n", encoding="utf-8")
            with self.assertRaises(ValueError):
                read_ssh_public_keys(str(public_key))

    def test_dmm_uri_handler_accepts_only_its_scheme(self):
        self.assertTrue(valid_uri("dmmgameplayer://play?id=123"))
        self.assertFalse(valid_uri("https://example.com/"))
        self.assertFalse(valid_uri("dmmgameplayer://["))

    def test_finds_running_player_and_uses_its_prefix(self):
        with tempfile.TemporaryDirectory() as temporary:
            proc_root = Path(temporary)
            process = proc_root / "123"
            process.mkdir()
            (process / "cmdline").write_bytes(
                b"wine\0C:\\Program Files\\DMMGamePlayer\\DMMGamePlayer.exe\0"
            )
            (process / "environ").write_bytes(
                b"WINEPREFIX=/home/test/pfx\0STEAM_COMPAT_DATA_PATH=/home/test\0"
            )

            self.assertEqual(
                find_running_player(proc_root),
                (
                    "C:\\Program Files\\DMMGamePlayer\\DMMGamePlayer.exe",
                    "/home/test/pfx",
                    {
                        "WINEPREFIX": "/home/test/pfx",
                        "STEAM_COMPAT_DATA_PATH": "/home/test",
                    },
                ),
            )

    def test_hardware_generation_validates_then_preserves_previous_file(self):
        with tempfile.TemporaryDirectory() as temporary:
            temp_root = Path(temporary)
            target_root = temp_root / "target"
            target_root.mkdir()
            hardware_file = temp_root / "repo/hardware-configuration.nix"
            hardware_file.parent.mkdir()
            hardware_file.write_text("old hardware config", encoding="utf-8")
            mountpoint_commands = []
            generator_commands = []
            parser_commands = []

            def run(command, check, **kwargs):
                if command[0] == "/usr/bin/findmnt":
                    mountpoint_commands.append(command)
                elif command[0] == "nixos-generate-config":
                    generator_commands.append(command)
                    output_dir = Path(command[command.index("--dir") + 1])
                    (output_dir / "hardware-configuration.nix").write_text(
                        "{ fileSystems.\"/\".device = \"/dev/test\"; }\n",
                        encoding="utf-8",
                    )
                else:
                    parser_commands.append(command)

            with patch("nixos_setup.HARDWARE_FILE", hardware_file), patch(
                "nixos_setup.os.geteuid", return_value=0
            ), patch(
                "nixos_setup.shutil.which",
                side_effect=lambda name: {
                    "findmnt": "/usr/bin/findmnt",
                    "nix-instantiate": "/nix/bin/nix-instantiate",
                }.get(name),
            ), patch("nixos_setup.subprocess.run", side_effect=run):
                generate_hardware_config(target_root)

            self.assertEqual(
                mountpoint_commands[0],
                [
                    "/usr/bin/findmnt",
                    "--noheadings",
                    "--mountpoint",
                    str(target_root.resolve()),
                ],
            )
            self.assertEqual(generator_commands[0][:3], [
                "nixos-generate-config",
                "--root",
                str(target_root.resolve()),
            ])
            self.assertEqual(parser_commands[0][0:2], ["/nix/bin/nix-instantiate", "--parse"])
            self.assertIn('"/dev/test"', hardware_file.read_text(encoding="utf-8"))
            backups = list(hardware_file.parent.glob("hardware-configuration.nix.backup-*"))
            self.assertEqual(len(backups), 1)
            self.assertEqual(backups[0].read_text(encoding="utf-8"), "old hardware config")

    def test_hardware_generation_does_not_replace_config_when_parse_fails(self):
        with tempfile.TemporaryDirectory() as temporary:
            temp_root = Path(temporary)
            target_root = temp_root / "target"
            target_root.mkdir()
            hardware_file = temp_root / "repo/hardware-configuration.nix"
            hardware_file.parent.mkdir()
            hardware_file.write_text("old hardware config", encoding="utf-8")

            def run(command, check, **kwargs):
                if command[0] == "/usr/bin/findmnt":
                    return
                if command[0] == "nixos-generate-config":
                    output_dir = Path(command[command.index("--dir") + 1])
                    (output_dir / "hardware-configuration.nix").write_text(
                        "this is not valid Nix", encoding="utf-8"
                    )
                    return
                raise CalledProcessError(1, command)

            with patch("nixos_setup.HARDWARE_FILE", hardware_file), patch(
                "nixos_setup.os.geteuid", return_value=0
            ), patch(
                "nixos_setup.shutil.which",
                side_effect=lambda name: {
                    "findmnt": "/usr/bin/findmnt",
                    "nix-instantiate": "/nix/bin/nix-instantiate",
                }.get(name),
            ), patch("nixos_setup.subprocess.run", side_effect=run):
                with self.assertRaises(CalledProcessError):
                    generate_hardware_config(target_root)

            self.assertEqual(hardware_file.read_text(encoding="utf-8"), "old hardware config")
            self.assertEqual(
                list(hardware_file.parent.glob("hardware-configuration.nix.backup-*")),
                [],
            )

    def test_hardware_generation_rejects_unmounted_target(self):
        with tempfile.TemporaryDirectory() as temporary:
            target_root = Path(temporary)

            with patch("nixos_setup.os.geteuid", return_value=0), patch(
                "nixos_setup.shutil.which",
                side_effect=lambda name: {
                    "findmnt": "/usr/bin/findmnt",
                    "nix-instantiate": "/nix/bin/nix-instantiate",
                }.get(name),
            ), patch(
                "nixos_setup.subprocess.run",
                side_effect=CalledProcessError(1, ["/usr/bin/findmnt"]),
            ):
                with self.assertRaisesRegex(ValueError, "mount point"):
                    generate_hardware_config(target_root)

    def test_hardware_generation_refuses_running_system_root(self):
        with self.assertRaises(ValueError):
            generate_hardware_config("/")


if __name__ == "__main__":
    unittest.main()

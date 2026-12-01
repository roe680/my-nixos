import tempfile
import unittest
from pathlib import Path

from setup import (
    hardware_profile_for_vendor,
    nix_string,
    read_ssh_public_keys,
    render_settings,
    validate_home_path,
    validate_hardware_profile,
    validate_mount_point,
    validate_remote,
)
from dmmgameplayer_uri import find_running_player, valid_uri


class SetupTests(unittest.TestCase):
    def test_nix_string_escapes_quotes_and_backslashes(self):
        self.assertEqual(nix_string('C:\\data\\"disk'), '"C:\\\\data\\\\\\"disk"')

    def test_render_settings_keeps_credentials_out_and_formats_mounts(self):
        rendered = render_settings(
            {
                "hostname": "new-host",
                "username": "roe",
                "hardwareProfile": "asus",
                "windows": {"uuid": "ABCD1234", "mountPoint": "/mnt/windows"},
                "windowsEfiDeviceHandle": None,
                "rcloneMounts": [{"remote": "drive:", "path": "cloud/drive"}],
                "sshAuthorizedKeys": ["ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIA"],
            }
        )

        self.assertIn('hostname = "new-host";', rendered)
        self.assertIn('hardwareProfile = "asus";', rendered)
        self.assertIn('mountPoint = "/mnt/windows";', rendered)
        self.assertIn('{ remote = "drive:"; path = "cloud/drive"; }', rendered)
        self.assertIn("ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIA", rendered)
        self.assertNotIn("password", rendered)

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
        self.assertEqual(validate_hardware_profile("asus"), "asus")
        self.assertEqual(validate_hardware_profile("generic"), "generic")
        with self.assertRaises(ValueError):
            validate_hardware_profile("unknown")

    def test_hardware_profile_detection(self):
        self.assertEqual(hardware_profile_for_vendor("ASUSTeK COMPUTER INC."), "asus")
        self.assertEqual(hardware_profile_for_vendor("Acme Computers"), "generic")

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


if __name__ == "__main__":
    unittest.main()

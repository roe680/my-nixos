import tempfile
import unittest
from pathlib import Path
from subprocess import CompletedProcess
from unittest.mock import patch

from btrfs_setup import create_ephemeral_subvolumes, migrate_user_data


class BtrfsSetupTests(unittest.TestCase):
    def test_migrates_home_and_old_config_without_deleting_source(self):
        with tempfile.TemporaryDirectory() as temporary:
            source = Path(temporary) / "old-root"
            target = Path(temporary) / "target"
            (source / "home" / "alice").mkdir(parents=True)
            (source / "home" / "alice" / "notes.txt").write_text("keep", encoding="utf-8")
            (source / "etc" / "nixos").mkdir(parents=True)
            (source / "etc" / "nixos" / "configuration.nix").write_text(
                "{ }\n", encoding="utf-8"
            )
            commands = []

            with patch(
                "btrfs_setup.run_privileged",
                side_effect=lambda command, **kwargs: commands.append(command),
            ):
                migrate_user_data(source, target)

            rsync_commands = [command for command in commands if command[0] == "rsync"]
            self.assertEqual(len(rsync_commands), 2)
            self.assertEqual(
                rsync_commands[0][-2:],
                [
                    f"{source}/home/",
                    f"{target}/home/",
                ],
            )
            self.assertEqual(
                rsync_commands[1][-2:],
                [
                    f"{source}/etc/nixos/",
                    f"{target}/persist/etc/nixos-migration-backup/",
                ],
            )
            self.assertEqual(
                (source / "home" / "alice" / "notes.txt").read_text(encoding="utf-8"),
                "keep",
            )

    def test_creates_ephemeral_layout_without_formatting_partitions(self):
        target_root = Path("/mnt/my-nixos-test-target")
        commands = []

        def run_privileged(command, **kwargs):
            commands.append(command)
            return CompletedProcess(command, 0)

        with (
            patch("btrfs_setup.is_block_device", return_value=True),
            patch("btrfs_setup.filesystem_type", side_effect=["btrfs", "vfat"]),
            patch(
                "btrfs_setup.shutil.which",
                side_effect=lambda name: f"/usr/bin/{name}",
            ),
            patch(
                "btrfs_setup.subprocess.run",
                return_value=CompletedProcess([], 1),
            ),
            patch("btrfs_setup.Path.exists", return_value=False),
            patch("btrfs_setup.run_privileged", side_effect=run_privileged),
        ):
            result = create_ephemeral_subvolumes(
                "/dev/test-btrfs",
                "/dev/test-esp",
                target_root,
            )

        self.assertEqual(result, target_root)
        created = [
            command[-1]
            for command in commands
            if command[:3] == ["btrfs", "subvolume", "create"]
        ]
        self.assertEqual(
            [Path(path).name for path in created],
            [
                "@root",
                "@root-blank",
                "@home",
                "@nix",
                "@log",
                "@persist",
                "@snapshots",
            ],
        )
        self.assertFalse(any(command[0] == "mkfs" for command in commands))


if __name__ == "__main__":
    unittest.main()

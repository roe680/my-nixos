import json
import tempfile
import unittest
from pathlib import Path
from unittest.mock import patch

import config_manager


class ConfigManagerTests(unittest.TestCase):
    def test_flake_inputs_reads_root_inputs_only(self):
        with tempfile.TemporaryDirectory() as temporary:
            lock = Path(temporary) / "flake.lock"
            lock.write_text(json.dumps({
                "root": "root-node",
                "nodes": {
                    "root-node": {"inputs": {
                        "nixpkgs": "nixpkgs-node",
                        "home-manager": "hm-node",
                    }},
                    "nixpkgs-node": {"inputs": {"nixpkgs": "other"}},
                    "hm-node": {},
                },
            }), encoding="utf-8")
            with patch.object(config_manager, "LOCK_FILE", lock):
                self.assertEqual(config_manager.flake_inputs(), ["home-manager", "nixpkgs"])

    def test_insert_flake_input_adds_a_simple_url_entry(self):
        flake = """{
  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";
  };
}
"""
        updated = config_manager.insert_flake_input(flake, "my-tool", "github:owner/repository")
        self.assertIn('my-tool.url = "github:owner/repository";', updated)
        self.assertIn('nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";', updated)

    def test_insert_flake_input_rejects_duplicate_or_invalid_names(self):
        flake = """{
  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs";
  };
}
"""
        with self.assertRaises(ValueError):
            config_manager.insert_flake_input(flake, "nixpkgs", "github:owner/repo")
        with self.assertRaises(ValueError):
            config_manager.insert_flake_input(flake, "bad.name", "github:owner/repo")
        with self.assertRaises(ValueError):
            config_manager.insert_flake_input(flake, "new-input", "")

    def test_docs_audit_reports_missing_required_topics(self):
        with tempfile.TemporaryDirectory() as temporary:
            root = Path(temporary)
            (root / "INSTALLATION.md").write_text("secureBoot only", encoding="utf-8")
            with patch.object(config_manager, "ROOT", root):
                issues = config_manager.docs_audit()
            self.assertTrue(any("Windows dual-boot toggle" in issue for issue in issues))
            self.assertTrue(any("flake input update procedure" in issue for issue in issues))

    def test_docs_audit_passes_when_required_topics_are_documented(self):
        with tempfile.TemporaryDirectory() as temporary:
            root = Path(temporary)
            (root / "INSTALLATION.md").write_text(
                "machine-settings.nix secureBoot windowsDualBoot "
                "nix flake lock --update-input make config nixos-rebuild dry-build",
                encoding="utf-8",
            )
            with patch.object(config_manager, "ROOT", root):
                self.assertEqual(config_manager.docs_audit(), [])


if __name__ == "__main__":
    unittest.main()

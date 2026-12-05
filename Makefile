.PHONY: setup config btrfs-setup rclone-setup speaker-tuning-setup

setup:
	@if command -v python3 >/dev/null 2>&1; then \
		python3 ./scripts/nixos_setup.py; \
	elif command -v nix-shell >/dev/null 2>&1; then \
		nix-shell -p python3 --run 'python3 ./scripts/nixos_setup.py'; \
	else \
		echo "setup requires python3 or nix-shell." >&2; exit 1; \
	fi

config:
	@if command -v python3 >/dev/null 2>&1; then \
		python3 ./scripts/config_manager.py; \
	elif command -v nix-shell >/dev/null 2>&1; then \
		nix-shell -p python3 --run 'python3 ./scripts/config_manager.py'; \
	else \
		echo "config requires python3 or nix-shell." >&2; exit 1; \
	fi

btrfs-setup:
	@if command -v python3 >/dev/null 2>&1; then \
		python3 ./scripts/btrfs_setup.py; \
	elif command -v nix-shell >/dev/null 2>&1; then \
		nix-shell -p python3 --run 'python3 ./scripts/btrfs_setup.py'; \
	else \
		echo "btrfs-setup requires python3 or nix-shell." >&2; exit 1; \
	fi

rclone-setup:
	@command -v rclone >/dev/null 2>&1 || { echo "rclone is not installed; install the NixOS configuration first." >&2; exit 1; }
	@rclone config

speaker-tuning-setup:
	@command -v speaker-tuning-setup >/dev/null 2>&1 || { echo "speaker-tuning-setup is not installed; rebuild the NixOS configuration first." >&2; exit 1; }
	@speaker-tuning-setup

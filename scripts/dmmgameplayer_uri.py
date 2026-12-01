#!/usr/bin/env python3
import os
import subprocess
import sys
from pathlib import Path
from urllib.parse import urlsplit


def valid_uri(uri):
    try:
        return urlsplit(uri).scheme.casefold() == "dmmgameplayer" and "\x00" not in uri
    except ValueError:
        return False


def find_running_player(proc_root=Path("/proc")):
    for process in proc_root.iterdir():
        if not process.name.isdigit():
            continue
        try:
            argv = (process / "cmdline").read_bytes().split(b"\0")
            argv = [arg.decode(errors="surrogateescape") for arg in argv if arg]
            environ = (process / "environ").read_bytes().split(b"\0")
        except OSError:
            continue

        executable = next(
            (
                arg
                for arg in argv
                if arg.replace("\\", "/").rsplit("/", 1)[-1].casefold()
                == "dmmgameplayer.exe"
            ),
            None,
        )
        if executable is None:
            continue

        variables = {}
        for item in environ:
            key, separator, value = item.partition(b"=")
            if separator:
                variables[key.decode(errors="replace")] = value.decode(
                    errors="surrogateescape"
                )
        prefix = variables.get("WINEPREFIX")
        if prefix:
            return executable, prefix, variables
    return None


def find_steam_runtime(home=Path.home()):
    steam_roots = [
        home / ".local/share/Steam",
        home / ".steam/root",
        home / ".steam/steam",
    ]
    candidates = set()
    for steam_root in steam_roots:
        runtime_root = steam_root / "steamapps/common"
        candidates.update(
            runtime_root.glob(
                "SteamLinuxRuntime_*/pressure-vessel/bin/steam-runtime-launch-client"
            )
        )
    usable = [path for path in candidates if path.is_file() and os.access(path, os.X_OK)]
    return max(usable, key=lambda path: path.stat().st_mtime) if usable else None


def main(argv=None):
    argv = sys.argv[1:] if argv is None else argv
    if len(argv) != 1 or not valid_uri(argv[0]):
        print("usage: dmmgameplayer-uri dmmgameplayer://...", file=sys.stderr)
        return 2

    player = find_running_player()
    if player is None:
        print(
            "DMMGamePlayer is not running, or its WINEPREFIX could not be found.",
            file=sys.stderr,
        )
        return 1
    executable, prefix, variables = player

    runtime = find_steam_runtime()
    if runtime is None:
        print("Could not find Steam's steam-runtime-launch-client.", file=sys.stderr)
        return 1

    command = [
        str(runtime),
        "--bus-name=com.steampowered.App0",
        "--directory=",
        "--",
        "env",
        f"WINEPREFIX={prefix}",
    ]
    compat_data = variables.get("STEAM_COMPAT_DATA_PATH")
    if compat_data:
        command.append(f"STEAM_COMPAT_DATA_PATH={compat_data}")
    command.extend(["wine", executable, argv[0]])
    try:
        return subprocess.run(command, check=False).returncode
    except OSError as error:
        print(
            f"Could not launch DMMGamePlayer URI through Steam Runtime: {error}",
            file=sys.stderr,
        )
        return 1


if __name__ == "__main__":
    raise SystemExit(main())

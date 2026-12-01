{
  config,
  lib,
  pkgs,
  inputs,
  machineSettings ? { },
  ...
}:
let
  windows = machineSettings.windows or null;
  defaultWindowsRoot =
    if windows == null then "/mnt/windows/Windows" else "${windows.mountPoint}/Windows";
  cfg = config.programs.speaker-tuning-setup;
  python = pkgs.python3.withPackages (
    pythonPackages: with pythonPackages; [
      numpy
      scipy
      rich
      rich-argparse
      argcomplete
    ]
  );
  setup = pkgs.writeShellScriptBin "speaker-tuning-setup" ''
    set -eu
    converter="${inputs.speaker-tuning-to-easyeffects}/dolby_to_easyeffects.py"
    if [ "$#" -gt 0 ]; then
      exec ${python}/bin/python "$converter" "$@"
    fi
    windows="${lib.escapeShellArg cfg.windowsRoot}"
    if [ ! -d "$windows" ]; then
      echo "Windows directory not found at $windows. Mount the Windows partition or pass a driver path/--windows PATH." >&2
      exit 1
    fi
    exec ${python}/bin/python "$converter" --windows "$windows" --autoload
  '';
in
{
  options.programs.speaker-tuning-setup.windowsRoot = lib.mkOption {
    type = lib.types.str;
    default = defaultWindowsRoot;
    description = "Path to the Windows directory containing speaker tuning data.";
  };

  config.home.packages = [ setup ];
}

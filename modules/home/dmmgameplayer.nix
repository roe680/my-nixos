{ config, pkgs, ... }:
{
  xdg.enable = true;
  xdg.mimeApps.enable = true;

  xdg.desktopEntries.dmmgameplayer-uri = {
    name = "DMMGamePlayer URI Handler";
    exec = "${config.home.homeDirectory}/.local/bin/dmmgameplayer-uri %u";
    type = "Application";
    terminal = false;
    noDisplay = true;
    mimeType = [ "x-scheme-handler/dmmgameplayer" ];
  };

  xdg.mimeApps.defaultApplications."x-scheme-handler/dmmgameplayer" = "dmmgameplayer-uri.desktop";

  home.file.".local/bin/dmmgameplayer-uri" = {
    executable = true;
    text = ''
      #!${pkgs.runtimeShell}
      exec ${pkgs.python3}/bin/python ${../../scripts/dmmgameplayer_uri.py} "$@"
    '';
  };
}

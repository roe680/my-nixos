{
  pkgs,
  inputs,
  ...
}:
let
  lineGtk = pkgs.callPackage ./line-gtk.nix { };
in
{
  # home.nix
  imports = [
    inputs.zen-browser.homeModules.beta
    # or inputs.zen-browser.homeModules.twilight
    # or inputs.zen-browser.homeModules.twilight-official
  ];
  services.easyeffects.enable = true;

  xdg.dataFile."applications/mplab-x.desktop".text = ''
    [Desktop Entry]
    Type=Application
    Name=MPLAB X IDE
    GenericName=Microchip IDE
    Exec=${pkgs.mplab-x}/bin/mplab_ide
    Terminal=false
    Categories=Development;IDE;
  '';

  xdg.mimeApps = {
    defaultApplications = {
      "image/png" = "org.gnome.Loupe.desktop";
      "image/jpeg" = "org.gnome.Loupe.desktop";
      "image/webp" = "org.gnome.Loupe.desktop";
    };
  };

  home.packages = with pkgs; [
    lineGtk
    gparted
    rust-rover
    gimp
    music-discord-rpc
    neovide
    ventoy-full-gtk
    loupe
    imv
    losslesscut
    google-chrome
    arduino-ide
    github-desktop
    github-copilot-cli
    obsidian
    freedoom
    gzdoom
    gnome-font-viewer
    aseprite
    blender
    zed-editor
    vlc
    discord
    libreoffice
    thunderbird
    prismlauncher
    warp-terminal
    vscode

    # PICkit2 command-line programmer
    pk2cmd
  ];
  programs.zen-browser = {
    enable = true;
    setAsDefaultBrowser = true;
  };

}

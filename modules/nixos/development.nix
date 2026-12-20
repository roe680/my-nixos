{ lib, pkgs, ... }:

{
  programs.nix-ld = {
    enable = true;
    libraries = with pkgs; [
      libxcursor
      libxrandr
      libxi
      libx11
      stdenv.cc.cc
      glfw
      openal
      zlib
      openssl
      curl
      expat
      icu
      nss
      wayland
      wayland-protocols
      libxkbcommon
      libGL
      vulkan-loader
      alsa-lib
      udev
      dbus
      freetype
      libpng
    ];
  };

  # PICkit2 USB access for pk2cmd without running the programmer as root.
  services.udev.extraRules = ''
    SUBSYSTEM=="usb", ATTR{idVendor}=="04d8", ATTR{idProduct}=="0033", GROUP="users", MODE="0660"
  '';

  environment.sessionVariables = {
    NIX_LDFLAGS = "-fuse-ld=mold";
    PKG_CONFIG_PATH = lib.makeSearchPath "lib/pkgconfig" [
      pkgs.fontconfig.dev
      pkgs.systemd.dev
      pkgs.wayland.dev
      pkgs.libxkbcommon.dev
      pkgs.alsa-lib.dev
      pkgs.openssl.dev
      pkgs.zlib.dev
      pkgs.libpng.dev
      pkgs.freetype.dev
      pkgs.udev.dev
      pkgs.dbus.dev
      pkgs.wayland-protocols
      pkgs.libGL.dev
    ];
    LD_LIBRARY_PATH = lib.makeLibraryPath (
      with pkgs;
      [
        wayland
        libxkbcommon
        vulkan-loader
        libGL
        alsa-lib
        pipewire.jack
        udev
      ]
    );
  };

  environment.systemPackages = with pkgs; [
    pkg-config
    cmake
    ninja
    meson
    gnumake
    binutils
    glibc
    glibc.dev
    zlib
    zlib.dev
    openssl
    openssl.dev
    libffi
    expat
    ncurses
    exfatprogs
    mold
    udev
    udev.dev
    dbus
    libx11
    libxcursor
    libxi
    libxrandr
    libxrender
    libxext
    libxfixes
    libxinerama
    wayland
    wayland.dev
    wayland-protocols
    libxkbcommon
    libxkbcommon.dev
    libGL
    vulkan-loader
    vulkan-headers
    alsa-lib
    alsa-lib.dev
    pulseaudio
    freetype
    freetype.dev
    libpng
    libpng.dev
    libjpeg
    fontconfig
    xz
    bzip2
  ];
}

{ lib
, rustPlatform
, cmake
, pkg-config
, wrapGAppsHook4
, gtk4
, libadwaita
, deno
, ffmpeg
, poppler-utils
, makeWrapper
, makeDesktopItem
}:

let
  version = "0.1.2";
  src = builtins.fetchGit {
    url = "https://github.com/MidnightTale/Line-GTK.git";
    rev = "4b85a0d75ca83338aa8022539a71b807f7eaf4db";
  };

  desktopItem = makeDesktopItem {
    name = "line-gtk";
    desktopName = "LINE";
    genericName = "Messaging";
    comment = "Unofficial native LINE client";
    exec = "line-gtk";
    icon = "chat";
    categories = [ "Network" "InstantMessaging" ];
    terminal = false;
  };
in
rustPlatform.buildRustPackage {
  pname = "line-gtk";
  inherit version src;

  cargoLock.lockFile = "${src}/Cargo.lock";

  # Nixpkgs enables system AWS-LC detection for buildRustPackage by default.
  # This package does not provide a system AWS-LC, so build aws-lc-sys bundled.
  dontCargoUseSystemLibs = true;
  AWS_LC_SYS_USE_SYSTEM = "0";

  nativeBuildInputs = [
    pkg-config
    cmake
    wrapGAppsHook4
    makeWrapper
  ];

  buildInputs = [
    gtk4
    libadwaita
  ];

  postInstall = ''
    install -d "$out/share/line-gtk"
    cp -r protocol "$out/share/line-gtk/"
    install -Dm644 ${desktopItem}/share/applications/line-gtk.desktop \
      "$out/share/applications/line-gtk.desktop"

    wrapProgram "$out/bin/line-gtk" \
      --set LINE_GTK_ROOT "$out/share/line-gtk" \
      --set DENO "${deno}/bin/deno" \
      --prefix PATH : "${lib.makeBinPath [ deno ffmpeg poppler-utils ]}"
  '';

  meta = {
    description = "Unofficial native GTK4 / Libadwaita LINE client";
    homepage = "https://github.com/MidnightTale/Line-GTK";
    license = lib.licenses.gpl3Plus;
    platforms = lib.platforms.linux;
    mainProgram = "line-gtk";
  };
}

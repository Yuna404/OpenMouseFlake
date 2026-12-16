{
  lib,
  stdenv,
  fetchurl,
  autoPatchelfHook,
  addDriverRunpath,
  copyDesktopItems,
  makeBinaryWrapper,
  makeDesktopItem,
  runtimeShell,
  coreutils,
  curl,
  xdg-utils,
  systemdLibs,
  libxcb,
  libxkbcommon,
  libpulseaudio,
  libGL,
  vulkan-loader,
  wayland,
}:

let
  source = lib.importJSON ./sources.json;
in
stdenv.mkDerivation (finalAttrs: {
  pname = "openmouse-desktop";
  inherit (source) version;

  src = fetchurl {
    url = "https://github.com/OpenMouse-Project/Desktop/releases/download/v${finalAttrs.version}/openmouse-desktop-linux-x86_64.tar.gz";
    inherit (source) hash;
  };

  sourceRoot = "openmouse-desktop";

  dontConfigure = true;
  dontBuild = true;
  dontStrip = true;

  nativeBuildInputs = [
    autoPatchelfHook
    copyDesktopItems
    makeBinaryWrapper
  ];

  buildInputs = [
    stdenv.cc.cc.lib
    systemdLibs
    libxcb
    libxkbcommon
    libpulseaudio
  ];

  runtimeDependencies = [
    libGL
    vulkan-loader
    wayland
  ];

  appendRunpaths = [
    "${addDriverRunpath.driverLink}/lib"
  ];

  desktopItems = [
    (makeDesktopItem {
      name = "app.openmouse.desktop";
      desktopName = "OpenMouse Desktop";
      comment = "Configure gaming mice and keyboards";
      exec = "openmouse-desktop";
      icon = "app.openmouse.desktop";
      terminal = false;
      startupWMClass = "app.openmouse.desktop";
      categories = [
        "Settings"
        "HardwareSettings"
      ];
    })
  ];

  installPhase = ''
    runHook preInstall

    install -Dm755 openmouse-desktop "$out/bin/openmouse-desktop"
    install -Dm644 openmouse-app-icon.png "$out/share/pixmaps/app.openmouse.desktop.png"
    install -Dm644 README-LINUX.txt "$out/share/doc/openmouse-desktop/README-LINUX.txt"
    if [ -f LICENSE-goxlr-utility.txt ]; then
      install -Dm644 LICENSE-goxlr-utility.txt "$out/share/licenses/openmouse-desktop/LICENSE-goxlr-utility.txt"
    fi

    install -Dm755 ${./udev/openmouse-desktop-is-mouse} "$out/libexec/openmouse-desktop-is-mouse"
    substituteInPlace "$out/libexec/openmouse-desktop-is-mouse" \
      --replace-fail '#!/bin/sh' $'#!${runtimeShell}\nPATH="${lib.makeBinPath [ coreutils ]}:$PATH"'

    install -Dm644 ${./udev/69-openmouse-desktop.rules} "$out/lib/udev/rules.d/69-openmouse-desktop.rules"
    substituteInPlace "$out/lib/udev/rules.d/69-openmouse-desktop.rules" \
      --replace-fail '/bin/sh /etc/udev/openmouse-desktop-is-mouse' "$out/libexec/openmouse-desktop-is-mouse" \
      --replace-fail '@ACCESS@' 'TAG+="uaccess"'

    wrapProgram "$out/bin/openmouse-desktop" \
      --suffix PATH : "${lib.makeBinPath [ curl xdg-utils ]}"

    runHook postInstall
  '';

  meta = {
    description = "Fast, native desktop app for configuring gaming mice and keyboards";
    homepage = "https://github.com/OpenMouse-Project/Desktop";
    changelog = "https://github.com/OpenMouse-Project/Desktop/releases/tag/v${finalAttrs.version}";
    license = lib.licenses.agpl3Plus;
    platforms = [ "x86_64-linux" ];
    mainProgram = "openmouse-desktop";
    sourceProvenance = [ lib.sourceTypes.binaryNativeCode ];
  };
})

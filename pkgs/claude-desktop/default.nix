# Claude Desktop for Linux (beta): Anthropic's official .deb, repackaged for NixOS.
# Source: Anthropic's apt repository, whose Release file is signed with
# 31DD DE24 DDFA B679 F42D 7BD2 BAA9 29FF 1A7E CACE ("Anthropic Claude Code Release Signing");
# the hash below is the package's SHA-256 from that signed index (./update.sh refreshes both).
# An Electron app with its own Chromium; autoPatchelfHook wires its libraries to Nix ones.
{
  lib,
  stdenv,
  fetchurl,
  dpkg,
  autoPatchelfHook,
  makeWrapper,
  wrapGAppsHook3,
  alsa-lib,
  at-spi2-atk,
  at-spi2-core,
  cairo,
  cups,
  dbus,
  expat,
  glib,
  gtk3,
  libdrm,
  libgbm,
  libGL,
  libcap_ng,
  libseccomp,
  libnotify,
  libpulseaudio,
  libsecret,
  libuuid,
  libxkbcommon,
  nspr,
  nss,
  pango,
  pipewire,
  systemd,
  xorg,
  xdg-utils,
}:

let
  # Debian architecture name and the package's SHA-256 from the signed index, per system.
  debs = {
    aarch64-linux = { arch = "arm64"; sha256 = "78c94bee0a4a305dccc7eaef58f746c52f2d3db9631105e335d509a6973915c9"; };
    x86_64-linux = { arch = "amd64"; sha256 = "524f1235f3d5b49bcd7351569def75c5744155d81db4f1c2d05c42e94f40ea40"; };
  };
  deb = debs.${stdenv.hostPlatform.system} or (throw "claude-desktop: no package for ${stdenv.hostPlatform.system}");
in
stdenv.mkDerivation (finalAttrs: {
  pname = "claude-desktop";
  version = "18.35363.2";

  src = fetchurl {
    url = "https://downloads.claude.ai/claude-desktop/apt/stable/pool/main/c/claude-desktop/claude-desktop_${finalAttrs.version}_${deb.arch}.deb";
    inherit (deb) sha256;
  };

  nativeBuildInputs = [ dpkg autoPatchelfHook makeWrapper wrapGAppsHook3 ];
  dontWrapGApps = true; # one wrapper, below

  buildInputs = [
    alsa-lib at-spi2-atk at-spi2-core cairo cups dbus expat glib gtk3 libdrm libgbm libnotify
    libpulseaudio libsecret libuuid libxkbcommon nspr nss pango pipewire systemd
    xorg.libX11 xorg.libxcb xorg.libXcomposite xorg.libXdamage xorg.libXext xorg.libXfixes
    xorg.libXrandr xorg.libXtst xorg.libxshmfence
    libcap_ng libseccomp # the bundled virtiofsd (Cowork's VM)
  ];

  # Loaded at runtime by Chromium (dlopen), so autoPatchelf can't see them.
  runtimeLibs = lib.makeLibraryPath [ libGL libpulseaudio pipewire systemd libnotify libsecret libdrm libgbm ];

  # Without the setuid bit on chrome-sandbox (not allowed in the store; Chromium uses user
  # namespaces for its sandbox instead).
  unpackPhase = "dpkg-deb --fsys-tarfile $src | tar -x --no-same-owner --no-same-permissions";

  installPhase = ''
    runHook preInstall
    mkdir -p $out/lib $out/bin
    cp -r usr/lib/claude-desktop $out/lib/
    cp -r usr/share $out/share
    # The Debian maintainer scripts (AppArmor profile, apt source, GNOME search provider)
    # don't apply on NixOS and are not run.
    runHook postInstall
  '';

  postFixup = ''
    makeWrapper $out/lib/claude-desktop/claude-desktop $out/bin/claude-desktop \
      "''${gappsWrapperArgs[@]}" \
      --prefix LD_LIBRARY_PATH : ${finalAttrs.runtimeLibs}:$out/lib/claude-desktop \
      --prefix PATH : ${lib.makeBinPath [ xdg-utils ]} \
      --add-flags "--ozone-platform-hint=auto --enable-features=WaylandWindowDecorations --enable-wayland-ime"
    substituteInPlace $out/share/applications/*.desktop --replace-quiet "Exec=claude-desktop" "Exec=$out/bin/claude-desktop"
  '';

  meta = {
    description = "Claude desktop app (Chat, Claude Code), official Linux beta";
    homepage = "https://claude.ai";
    license = lib.licenses.unfree;
    platforms = builtins.attrNames debs;
    mainProgram = "claude-desktop";
  };
})

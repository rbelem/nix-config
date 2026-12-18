# darkline — Darkline PDF viewer/editor CLI (headless PDF tools) + GUI
#
# Darkline is a PDF viewer/editor; this package ships its headless
# `darkline` CLI (the default/main program) and the `darkline-desktop`
# GUI app. Upstream distributes prebuilt tarballs via Anomaly's release
# service and there is no stable GitHub release yet (the stable manifest
# 404s; the install script falls back to the dev channel), so we pin
# the dev manifest:
#   curl -fsSL https://anoma.ly/release/darkline/cli/dev.json | jq
# Bump procedure: fetch that manifest, then update version, the
# per-system URLs and the per-system SRI hashes below together (each URL
# path embeds the manifest sha256hex segment; convert hex to SRI with
# e.g. `nix hash convert --hash-algo sha256 <hex>` or python
# hashlib+base64), then rebuild and paste any "got:" hash if needed.
#
# Platform choice: linux-only (x86_64 + aarch64). The gnu linux-x64 and
# linux-arm64 `darkline` and `darkline-desktop` binaries' readelf
# NEEDED entries are only libdl.so.2, libgcc_s.so.1, libpthread.so.0,
# libm.so.6 and libc.so.6 (verified by inspecting the
# 0.0.0-dev-288 tarballs; arm64 layout is identical to x64), so the
# gnu tarballs + autoPatchelfHook + stdenv.cc.cc.lib suffice for
# DT_NEEDED and the musl static CLI tarballs are unnecessary. The
# desktop binary additionally dlopens libwayland-client/-egl,
# libxkbcommon, libfontconfig, libEGL/libvulkan (wgpu), libasound,
# libpulse-simple, libgstreamer/libgstapp and libsane at runtime
# (proven by a strings scan for lib*.so names), so those libraries
# are put on LD_LIBRARY_PATH by a makeWrapper around
# darkline-desktop; autoAddDriverRunpath adds /run/opengl-driver/lib
# for the EGL/Vulkan drivers libglvnd/vulkan-loader dispatch to.
# Darwin tarballs likely ship a .app bundle layout and were not
# built/verified here, so darwin is not claimed.
# License: omitted -- no LICENSE/COPYING file was found in the tarball
# or the upstream repo (checked the dev branch), so none is invented.

{
  lib,
  stdenv,
  fetchurl,
  autoPatchelfHook,
  autoAddDriverRunpath,
  makeWrapper,
  alsa-lib,
  fontconfig,
  gst_all_1,
  libglvnd,
  libpulseaudio,
  libxkbcommon,
  sane-backends,
  vulkan-loader,
  wayland,
}:

let
  supportedSystems = [
    "x86_64-linux"
    "aarch64-linux"
  ];

  # === CHANGE PER BUMP: version string ===
  version = "0.0.0-dev-288";

  # === CHANGE PER BUMP: per-system tarball URL (embeds manifest sha256hex) ===
  systemToUrl = {
    "x86_64-linux" =
      "https://anoma.ly/release/darkline/files/baf17b1f0f57b760bc71230f8042dc60c7674e127f9c0c6be64e41e8e4abb503/darkline-0.0.0-dev-288-linux-x64.tar.gz";
    "aarch64-linux" =
      "https://anoma.ly/release/darkline/files/fe99fc975c010baf35e8b097857c8ef7873c943e9e6d0bbededd36858e77440f/darkline-0.0.0-dev-288-linux-arm64.tar.gz";
  };

  # === CHANGE PER BUMP: one SRI hash per system (outside pkgs scope) ===
  # manifest sha256hex: x86_64 baf17b1f0f57b760bc71230f8042dc60c7674e127f9c0c6be64e41e8e4abb503
  #                     aarch64 fe99fc975c010baf35e8b097857c8ef7873c943e9e6d0bbededd36858e77440f
  systemToHash = {
    "x86_64-linux" = "sha256-uvF7Hw9Xt2C8cSMPgELcYMdnThJ/nAxr5k5B6OSrtQM=";
    "aarch64-linux" = "sha256-/pn8l1wBC6816LCXhXyO94c8lD6ebQu+3t02hY53RA8=";
  };

  # Libraries dlopened by darkline-desktop at runtime (see top comment).
  # Keep this list and buildInputs in sync.
  runtimeLibs = [
    alsa-lib
    fontconfig
    gst_all_1.gst-plugins-base
    gst_all_1.gstreamer
    libglvnd
    libpulseaudio
    libxkbcommon
    sane-backends
    vulkan-loader
    wayland
  ];
in
stdenv.mkDerivation (finalAttrs: {
  pname = "darkline";
  inherit version;

  src = fetchurl {
    url = systemToUrl.${stdenv.hostPlatform.system};
    hash = systemToHash.${stdenv.hostPlatform.system};
  };

  nativeBuildInputs = [
    autoPatchelfHook
    makeWrapper
    # Bakes /run/opengl-driver/lib into the runpath on NixOS, so
    # libglvnd/libvulkan dispatch to the system GPU drivers.
    autoAddDriverRunpath
  ];

  # DT_NEEDED is only libdl/libgcc_s/libpthread/libm/libc (see top
  # comment). The rest are dlopened by darkline-desktop at
  # runtime (wayland/xkbcommon/fontconfig for the window,
  # EGL/Vulkan for wgpu, ALSA/PulseAudio for audio, GStreamer
  # for clips, SANE for scanning) and never show up in
  # DT_NEEDED, so they are also put on LD_LIBRARY_PATH by the
  # makeWrapper in postFixup.
  buildInputs = [ stdenv.cc.cc.lib ] ++ runtimeLibs;

  dontConfigure = true;
  dontBuild = true;
  # Flat tarball (no top-level dir): unpackPhase would cd into icons/.
  dontUnpack = true;

  # Gnu tarball layout is flat: `darkline` (CLI) beside
  # `darkline-desktop`, a .desktop file and icons/. Ship all of it.
  installPhase = ''
    runHook preInstall
    tar xzf $src
    mkdir -p $out/bin
    install -m 755 darkline $out/bin/darkline
    install -m 755 darkline-desktop $out/bin/darkline-desktop
    install -Dm644 anomaly.darkline.desktop $out/share/applications/anomaly.darkline.desktop
    sed -i -E "s|^Exec=[^[:space:]]+|Exec=$out/bin/darkline-desktop|" $out/share/applications/anomaly.darkline.desktop
    cp -r icons $out/share/
    runHook postInstall
  '';

  # darkline-desktop dlopens its GUI/audio libraries;
  # they are not in DT_NEEDED, so autoPatchelfHook cannot put
  # them in the binary's RUNPATH. The wrapper puts them on
  # LD_LIBRARY_PATH instead. The CLI is left unwrapped.
  postFixup = ''
    wrapProgram $out/bin/darkline-desktop \
      --prefix LD_LIBRARY_PATH : ${lib.makeLibraryPath runtimeLibs}
  '';

  doInstallCheck = true;
  installCheckPhase = ''
    runHook preInstallCheck
    $out/bin/darkline --version | grep -q "${finalAttrs.version}"
    runHook postInstallCheck
  '';

  meta = {
    description = "Headless command-line tools for PDFs (Darkline CLI)";
    homepage = "https://anoma.ly/darkline/";
    sourceProvenance = [ lib.sourceTypes.binaryNativeCode ];
    mainProgram = "darkline";
    platforms = supportedSystems;
  };
})

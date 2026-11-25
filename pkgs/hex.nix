# hex — local-first voice dictation (Linux beta), from anomalyco/hex.
#
# Prebuilt release binary, not a source build: upstream's own nix/package.nix
# compiles transcribe.cpp with Vulkan shaders and runs the Rust test suite,
# which is several GB of build for a ~54 MB asset upstream ships and tests
# anyway. Ported from the devbox global package this machine used before hex
# moved into the nixarchy selection.
{
  lib,
  stdenv,
  fetchurl,
  autoPatchelfHook,
  makeWrapper,
  # Bakes /run/opengl-driver/lib into the runpath on NixOS, the same hook
  # upstream's package.nix uses for the Vulkan driver.
  autoAddDriverRunpath,
  curl,
  wl-clipboard,
  wtype,
  vulkan-loader,
  alsa-lib,
  libxkbcommon,
  openssl,
  wayland,
  fontconfig,
  freetype,
  libx11,
  libxcb,
  libxcursor,
  libxrandr,
  libxi,
  openblas,
  pipewire,
  alsa-plugins,
  symlinkJoin,
}:

stdenv.mkDerivation rec {
  pname = "hex";

  # Upstream's releases ship x86_64-linux only; arm64 has no release asset.
  version = "3.4.0";

  src = fetchurl {
    url = "https://github.com/anomalyco/hex/releases/download/v${version}/hex-${version}-linux-x64";
    hash = "sha256-f4EyoiAjOMG1LDYRPSPXQDz5HyILzb2e7IK8cm9fgCk=";
  };

  # The ELF's own NEEDED entries are libvulkan, libasound, libxkbcommon,
  # libssl/libcrypto and libstdc++; libX11/libxcb/wayland/fontconfig are
  # dlopened by winit and fontconfig when the window opens, so they only have
  # to be present. Same set as upstream's package.nix.
  nativeBuildInputs = [
    autoPatchelfHook
    makeWrapper
    autoAddDriverRunpath
  ];
  buildInputs = [
    vulkan-loader
    alsa-lib
    libxkbcommon
    openssl
    wayland
    fontconfig
    freetype
    libx11
    libxcb
    libxcursor
    libxrandr
    libxi
    stdenv.cc.cc.lib
  ];

  dontUnpack = true;

  installPhase = ''
    runHook preInstall
    install -Dm755 $src $out/bin/hex
    runHook postInstall
  '';

  # Upstream's runtime wrapping: the Vulkan loader is required even when
  # inference falls back to the CPU, and ALSA_PLUGIN_DIR is what makes
  # PipeWire's ALSA compatibility work. curl, wl-copy and wtype are spawned
  # by name.
  postFixup = ''
    wrapProgram $out/bin/hex \
      --prefix PATH : ${
        lib.makeBinPath [
          curl
          wl-clipboard
          wtype
        ]
      } \
      --prefix LD_LIBRARY_PATH : ${
        lib.makeLibraryPath [
          vulkan-loader
          openblas
          alsa-lib
          wayland
          libxkbcommon
          fontconfig
        ]
      } \
      --set ALSA_PLUGIN_DIR ${
        symlinkJoin {
          name = "hex-alsa-plugins";
          paths = [
            "${pipewire}/lib/alsa-lib"
            "${alsa-plugins}/lib/alsa-lib"
          ];
        }
      }
  '';

  meta = {
    description = "Local-first voice dictation (Linux beta)";
    homepage = "https://anoma.ly/hex/";
    license = lib.licenses.mit;
    mainProgram = "hex";
    platforms = [ "x86_64-linux" ];
  };
}

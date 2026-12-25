{ inputs, ... }:
let
  # Cross-compiled systemd v258 from nixos-25.11 (kernel 4.1 compatible).
  # systemd v260+ requires kernel >= 5.10 — BSP kernel is 4.1.51.
  # This wraps the import into a thunk (function) so it's only evaluated
  # when the overlay is actually applied (avoids evaluation on system
  # types where it's not needed, like book3's x86_64-linux).
  mkSystemdOld =
    final:
    import inputs.nixpkgs-old (
      if final.stdenv.buildPlatform.system != final.stdenv.hostPlatform.system then
        {
          # Cross-compilation (e.g. x86_64 → aarch64)
          localSystem = final.stdenv.buildPlatform.system;
          crossSystem = {
            config = final.stdenv.hostPlatform.config;
          };
        }
      else
        {
          # Native compilation
          inherit (final.stdenv.hostPlatform) system;
        }
    );
in
{
  # This one brings our custom packages from the 'pkgs' directory
  additions =
    final: _prev:
    import ../pkgs {
      pkgs = final;
      inherit inputs;
    };

  # This one contains whatever you want to overlay
  # You can change versions, add patches, set compilation flags, anything really.
  # https://nixos.wiki/wiki/Overlays
  modifications = final: prev: {
    # devbox 0.22.0 (nixpkgs unstable still ships 0.18.4).
    # Drop this once nixpkgs catches up.
    devbox = prev.devbox.overrideAttrs (
      finalAttrs: _old: {
        version = "0.22.0";
        src = final.fetchFromGitHub {
          owner = "jetify-com";
          repo = "devbox";
          tag = finalAttrs.version;
          hash = "sha256-/qXHaUubRCVESbPrnxabdXP/0uUk0DSIUGSsWvKV2S0=";
        };
        vendorHash = "sha256-YrE6OR+21Nwf6EFAJkZk7HSN3t+JzA4TgRNH+ziQYYQ=";
        ldflags = [
          "-s"
          "-w"
          "-X go.jetify.com/devbox/internal/build.Version=${finalAttrs.version}"
        ];
      }
    );

    # nixpkgs 27.05pre1143173 bumped proton-vpn to 4.22.0, whose Python
    # distribution is proton-vpn-gtk-app, but kept pname = "proton-vpn".
    # pythonMetadataCheckPhase then fails ("No package metadata was found for
    # proton-vpn"). Keep the attribute/binary name and correct pname until
    # nixpkgs fixes it.
    proton-vpn = prev.proton-vpn.overrideAttrs (_old: {
      pname = "proton-vpn-gtk-app";
    });

    # CPython 3.14.11 sets html_search_scorer to tools/static/search_scorer.js,
    # a path relative to Doc/ that Sphinx opens from the build root, so the
    # docs build fails with FileNotFoundError. Expose Doc/tools beside it.
    python314 = prev.python314.overrideAttrs (old: {
      passthru = (old.passthru or { }) // {
        doc = old.passthru.doc.overrideAttrs (docOld: {
          preBuildSphinx = (docOld.preBuildSphinx or "") + ''
            ln -s Doc/tools tools
          '';
        });
      };
    });
    python3 = final.python314;

    # nixpkgs now defaults clangStdenv to Clang 23, which rejects the
    # Objective-C in gnustep-base 1.29 (the -fconstant-string-class configure
    # probe and __block on an instance variable). Build the GNUstep stack with
    # Clang 21, the compiler it built with before the toolchain bump.
    gnustep-libobjc = prev.gnustep-libobjc.override {
      clangStdenv = prev.llvmPackages_21.stdenv;
    };
    gnustep-make = prev.gnustep-make.override {
      clangStdenv = prev.llvmPackages_21.stdenv;
      gnustep-libobjc = final.gnustep-libobjc;
    };
    gnustep-base = prev.gnustep-base.override {
      clangStdenv = prev.llvmPackages_21.stdenv;
      gnustep-libobjc = final.gnustep-libobjc;
      gnustep-make = final.gnustep-make;
    };
  };

  # Override systemd to v258 from pinned nixpkgs-old (nixos-25.11).
  # Required because systemd v260+ (#501049) requires kernel >= 5.10,
  # but the RT-AX88U BSP kernel must stay at 4.1 to load Broadcom blobs.
  # Only apply this overlay to the rt-ax88u NixOS configuration.
  systemd-old =
    final: prev:
    let
      sd = (mkSystemdOld final).systemd;
    in
    {
      # Old systemd v258 passthru doesn't include all with* attributes that
      # the current NixOS modules (from nixos-unstable) access. Add defaults
      # for missing ones so config evaluation doesn't fail.
      systemd = sd // {
        withLogind = sd.withLogind or true;
        withNspawn = sd.withNspawn or true;
      };
    };
}

#!/usr/bin/env bash
# Executable replacement for the hand-maintained status tables that used to
# live in docs/rt-ax88u-gap-analysis.md. Every assertion below is a fact a
# document previously stated in prose; when a fact flips, the check fails
# instead of the prose silently rotting.
#
# Usage:
#   scripts/verify-port.sh [ROOT]            # code facts + doc anti-rot
#   scripts/verify-port.sh --code-only       # code facts only (nix sandbox)
set -euo pipefail

mode="full"
root="."
for arg in "$@"; do
  case "$arg" in
    --code-only) mode="code" ;;
    *) root="$arg" ;;
  esac
done
cd "$root"

fail=0
ok()   { printf 'ok   %s\n' "$1"; }
bad()  { printf 'FAIL %s\n' "$1"; fail=$((fail + 1)); }

has_file() { [[ -f "$1" ]] && ok "file $1" || bad "missing file $1"; }
has_text() { grep -q -- "$2" "$1" 2>/dev/null && ok "$1 contains '$2'" || bad "$1 missing '$2'"; }
has_not_text() { grep -q -- "$2" "$1" 2>/dev/null && bad "$1 still contains '$2'" || ok "$1 does not contain '$2'"; }

# --- Packages the docs once claimed did not exist -------------------------
has_file pkgs/rt-ax88u-initramfs/default.nix
has_file pkgs/rt-ax88u-firmware-ubi/default.nix
has_text pkgs/default.nix 'rt-ax88u-initramfs ='
has_text pkgs/default.nix 'rt-ax88u-firmware-ubi ='
has_text pkgs/default.nix 'rt-ax88u-bsp-kernel-with-initramfs'
# The UBI image must embed the initramfs (the old TRX path did not).
has_text pkgs/default.nix 'rt-ax88u-bsp-kernel-with-initramfs;'

# --- The systemd/kernel-version incompatibility is handled by an overlay --
has_text overlays/default.nix 'systemd-old'
has_text overlays/default.nix 'nixpkgs-old'

# --- Boot path facts the gap analysis used to get wrong -------------------
has_not_text nixos/hosts/rt-ax88u/default.nix 'generic-extlinux-compatible.enable = true'
has_text nixos/hosts/rt-ax88u/default.nix 'boot.loader.grub.enable = false'
has_text nixos/hosts/rt-ax88u/hardware-configuration.nix 'device = "/dev/sda2"'
has_text nixos/hosts/rt-ax88u/hardware-configuration.nix 'fsType = "ext4"'
has_not_text nixos/hosts/rt-ax88u/hardware-configuration.nix 'root=/dev/mtdblock9'
has_not_text nixos/hosts/rt-ax88u/hardware-configuration.nix 'rootfstype=squashfs'

# --- The validation check the docs describe must actually be wired --------
has_text flake.nix 'rt-ax88u-validation'

# --- Doc anti-rot: reject the specific claims that already went stale -----
if [[ "$mode" == "full" && -d docs ]]; then
  stale_claims=(
    "docs/rt-ax88u-gap-analysis.md:No initramfs"
    "docs/rt-ax88u-gap-analysis.md:No systemd v252 override"
    "docs/rt-ax88u-gap-analysis.md:root=/dev/mtdblock9 rootfstype=squashfs"
    "docs/rt-ax88u-gap-analysis.md:boot.loader = extlinux"
  )
  for entry in "${stale_claims[@]}"; do
    f=$(printf '%s' "$entry" | cut -d: -f1)
    p=$(printf '%s' "$entry" | cut -d: -f2-)
    [[ -f "$f" ]] || continue
    grep -q -- "$p" "$f" && bad "stale claim in $f: '$p'" || ok "no stale claim in $f"
  done
fi

echo "---"
if (( fail > 0 )); then
  echo "$fail check(s) failed"
  exit 1
fi
echo "all checks passed"

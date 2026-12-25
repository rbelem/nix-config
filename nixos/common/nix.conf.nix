{
  inputs,
  outputs,
  lib,
  ...
}:
{
  nix = {
    settings = {
      max-jobs = "auto";
      experimental-features = [
        "nix-command"
        "flakes"
      ];
      system-features = [
        "kvm"
        "big-parallel"
      ];
      auto-optimise-store = true;
      min-free = 5 * 1024 * 1024 * 1024; # 5 GB
      # Leave max-free unset so auto-GC frees all dead store paths once
      # min-free trips. A 10 GB ceiling left enough garbage behind that a
      # full system pre-build still hit ENOSPC (2026-12-25).
    };
    gc = {
      automatic = true;
      dates = "weekly";
      # mkDefault: hosts/zet overrides with its own 30d (VPS, big disk).
      options = lib.mkDefault "--delete-older-than 7d";
    };
  };

  nixpkgs = {
    overlays = [
      outputs.overlays.additions
      outputs.overlays.modifications
    ];
    config.allowUnfree = true;
  };
}

{
  description = "rbelem's NixOS config";

  inputs = {
    # Nixpkgs
    nixpkgs.url = "github:nixos/nixpkgs/nixos-unstable";

    hardware.url = "github:nixos/nixos-hardware";

    # Pinned nixpkgs for systemd v258 (kernel 4.1 compat)
    # systemd v260+ requires kernel >= 5.10, BSP kernel is 4.1.51
    nixpkgs-old.url = "github:NixOS/nixpkgs/nixos-25.11";

    # ASUS GPL source for RT-AX88U (firmware 3.0.0.4.388_24209)
    # Extracted to local filesystem, tracked as a flake path input
    #asus-gpl-rtax88u.url = "path:/home/rodrigo/Workspace/rbelem/RT-AX88U/asuswrt";
    #asus-gpl-rtax88u.flake = false;

    # zet repo — provides .rendered/runtime-config.json (domain, backup S3, etc.)
    # Regenerate with: scripts/fetch_vault.sh (in the zet repo)
    zet-repo = {
      url = "path:/home/rodrigo/Workspace/github.com/rbelem/zet";
      flake = false;
    };

    # OpenLogi — local-first Logitech HID++ peripheral manager (Rust/GPUI).
    # Provides packages.openlogi + nixosModules.default (programs.openlogi).
    openlogi = {
      url = "github:AprilNEA/OpenLogi";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    # Nixarchy — Omarchy vendored for NixOS, used here as a base: its NixOS
    # module provides the desktop, the session (through UWSM), the install
    # menu and the theme engine; hosts import it and carry only
    # machine-specific files. Its nixpkgs follows ours, so its packages are
    # built from this flake's nixpkgs. It fetches the upstream Omarchy tree
    # itself; the direct omarchy input this flake used to carry (for the
    # deleted pkgs/omarchy-shell) is gone with it.
    #
    # Edge is nixarchy's tested development branch: it pins Omarchy's
    # `quattro` branch only after building and booting it on NixOS, so it
    # lags the raw tip by whatever has not passed. Only book3 imports this
    # input (rt-ax88u and zet do not), so following edge here moves book3
    # alone. Back to releases with `.../nixarchy/release`, or to main with a
    # bare url.
    nixarchy = {
      url = "github:olafkfreund/nixarchy/edge";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    # MangoWM - a dwl-based Wayland compositor, tried as an alternative
    # session alongside nixarchy/Hyprland. Its NixOS module adds a mango
    # session entry to the display manager and lives on this flake nixpkgs.
    mangowm = {
      url = "github:mangowm/mango";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    # Shameless plug: looking for a way to nixify your themes and make
    # everything match nicely? Try nix-colors!
    # nix-colors.url = "github:misterio77/nix-colors";
  };

  outputs =
    { self, nixpkgs, ... }@inputs:
    let
      inherit (self) outputs;
      supportedSystems = [
        "x86_64-linux"
        "aarch64-linux"
      ];
      forAllSystems = nixpkgs.lib.genAttrs supportedSystems;
    in
    {
      # Reusable nixos modules
      nixosModules = import ./modules/nixos;

      # Custom packages and modifications, exported as overlays
      overlays = import ./overlays { inherit inputs outputs; };

      # Custom packages
      # Accessible through 'nix build', 'nix shell', etc
      # RT-AX88U packages are cross-compiled to aarch64 from any system
      packages = forAllSystems (
        system:
        import ./pkgs {
          pkgs = nixpkgs.legacyPackages.${system};
          inherit inputs;
        }
      );

      # Devshell for bootstrapping
      devShells = forAllSystems (
        system:
        let
          pkgs = nixpkgs.legacyPackages.${system};
        in
        import ./shell.nix { inherit pkgs; }
      );

      # Validation checks (nix flake check)
      checks = forAllSystems (
        system:
        let
          pkgs = nixpkgs.legacyPackages.${system};
          custom = import ./pkgs { inherit pkgs inputs; };
        in
        {
          rt-ax88u-validation = custom.rt-ax88u-validation or null;

          # Executable replacement for the port-status prose in docs/.
          # Each assertion is a fact a document used to state by hand.
          port-facts =
            pkgs.runCommand "port-facts"
              {
                nativeBuildInputs = [
                  pkgs.bash
                  pkgs.gnugrep
                  pkgs.coreutils
                ];
                src = ./.;
              }
              ''
                bash $src/scripts/verify-port.sh --code-only $src
                touch $out
              '';
        }
      );

      # NixOS configuration entrypoint
      # Available through 'nixos-rebuild --flake .#your-hostname'
      nixosConfigurations = rec {
        # Laptop
        book3 = nixpkgs.lib.nixosSystem {
          system = "x86_64-linux";
          # nixarchy's module reads inputs.self for its own outputs (same
          # wiring the installer's template flake uses), so its inputs come in
          # with nixarchy standing in as self, layered over ours. It carries
          # its own home-manager and disko modules for the desktop's user
          # config and any disko use.
          specialArgs = {
            inherit outputs;
            inputs =
              inputs
              // inputs.nixarchy.inputs
              // {
                nixpkgs = inputs.nixpkgs;
                self = inputs.nixarchy;
              };
          };
          modules = [
            ./nixos/hosts/book3
            # nixarchy-apply writes the app selection here, at the flake root
            ./nixarchy-apps.nix
            inputs.nixarchy.nixosModules.nixarchy
            inputs.mangowm.nixosModules.mango
            inputs.nixarchy.inputs.home-manager.nixosModules.home-manager
            inputs.nixarchy.inputs.disko.nixosModules.disko
            # The additions overlay carries the custom packages.
            { nixpkgs.overlays = [ outputs.overlays.additions ]; }
          ];
        };

        # Router — cross-built from x86_64, runs on aarch64-linux
        rt-ax88u = nixpkgs.lib.nixosSystem {
          system = "aarch64-linux";
          specialArgs = { inherit inputs outputs; };
          modules = [
            ./nixos/hosts/rt-ax88u
            # overlays: additions first (rt-ax88u-bsp-kernel, merlin-web-ui, etc.),
            # then systemd-old (v258 from nixos-25.11 — kernel 4.1 compat)
            {
              nixpkgs.overlays = [
                outputs.overlays.additions
                outputs.overlays.systemd-old
              ];
            }
          ];
        };

        # VPS zet — Hetzner Cloud NixOS host running k3s + Caddy + Tailscale
        zet =
          let
            runtime-config = import ./lib/runtime-config.nix {
              zet-repo = inputs.zet-repo;
            };
          in
          nixpkgs.lib.nixosSystem {
            system = "x86_64-linux";
            specialArgs = { inherit inputs outputs runtime-config; };
            modules = [
              ./nixos/hosts/zet
            ];
          };
      };
    };
}

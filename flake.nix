# Inputs, and outputs built from registry.nix by lib/default.nix. Layout and conventions: README.md.
{
  description = "NixOS and Home Manager configurations for Ahmed's machines";

  inputs = {
    # System
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";

    home-manager = {
      url = "github:nix-community/home-manager";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    sops-nix = {
      url = "github:Mic92/sops-nix";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    disko = {
      url = "github:nix-community/disko";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    # Desktop
    # Dux Modular Shell (formerly DankMaterialShell). Its home-manager module
    # is the only one supporting declarative settings/session/plugin settings.
    dms = {
      url = "github:duxlabs-dev/dux-shell/stable";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    dms-plugin-registry = {
      url = "github:duxlabs-dev/dux-plugin-registry";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    # Plain source (not a flake): locked in flake.lock, bumped by `nix flake update`.
    # Only qt6ct-shenanigans.patch is used, applied on top of nixpkgs' qt6ct.
    qt6ct-kde-aur = {
      # Explicit ref: AUR doesn't advertise HEAD's symref, so Nix would misread HEAD as a branch name.
      url = "git+https://aur.archlinux.org/qt6ct-kde.git?ref=master";
      flake = false;
    };

    nix-flatpak.url = "github:gmodena/nix-flatpak/?ref=latest";

    # Weekly prebuilt nix-index database (command-not-found lookups without a local index run).
    # Only its nix-index-with-db package is used (home/cli.nix); its Home Manager module
    # would enable nix-index for every user.
    nix-index-database = {
      url = "github:nix-community/nix-index-database";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    # Development
    lazyvim.url = "github:pfassina/lazyvim-nix";

    rust-overlay = {
      url = "github:oxalica/rust-overlay";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    # Personal: private AI instructions (fetched with the sops GitHub token, home/git.nix).
    ai-rules = {
      url = "git+https://github.com/alsaghir/ai-rules.git";
      inputs.nixpkgs.follows = "nixpkgs";
    };
  };

  outputs =
    { self, nixpkgs, ... }@inputs:
    let
      lib = import ./lib { inherit (nixpkgs) lib; };
      customOverlays = (import ./overlays) ++ [ inputs.rust-overlay.overlays.default ];
      supportedSystems = [
        "x86_64-linux"
        "aarch64-linux"
        "aarch64-darwin"
      ];
      forAllSystems = nixpkgs.lib.genAttrs supportedSystems;
    in
    {
      # For flakes that build their own registry from these modules (e.g. a private flake
      # holding one host's data): `mkBuilders { registry; usersDir; hostsDir; }` returns
      # the builders below, bound to that registry.
      lib = {
        mkBuilders = args: import ./lib ({ inherit (nixpkgs) lib; } // args);
        mkFetcherCaOverlay = import ./lib/fetcher-ca-overlay.nix;
        # `checks.<system>.lint = mkLintCheck pkgs ./.;` (ci/lint.nix).
        mkLintCheck = pkgs: pkgs.callPackage ./ci/lint.nix { };
      };

      # Every home/ module (off until enabled), with the third-party modules they configure.
      homeManagerModules.default = nixpkgs.lib.modules.importApply ./home { inherit inputs; };

      # The global overlays every host here gets.
      overlays.default = nixpkgs.lib.composeManyExtensions customOverlays;

      # One system per registry host that has hosts/<host>/default.nix.
      nixosConfigurations = lib.mkAllNixosSystems {
        inherit (inputs) nixpkgs;
        inherit self inputs;
        overlays = customOverlays;
        # Every host gets these; hosts/<host>/default.nix enables features (nixConfig.*.enable).
        sharedModules = [
          inputs.disko.nixosModules.disko
          inputs.sops-nix.nixosModules.sops
          ./nixos
          (nixpkgs.lib.modules.importApply ./nixos/core/flake-pinning.nix { inherit inputs; })
        ];
      };

      homeConfigurations = lib.mkAllHomeConfigurations {
        inherit (inputs) nixpkgs home-manager;
        inherit inputs;
        overlays = customOverlays;
        # Every user@host gets these; users/<user>[/<host>] enables features (nixConfig.*.enable).
        sharedModules = [ self.homeManagerModules.default ];
      };

      formatter = forAllSystems (system: nixpkgs.legacyPackages.${system}.nixfmt-tree);

      # This repo's own packages (pkgs/), for `nix build .#<name>` while working on them; hosts
      # get them through the same overlay, built against plain nixpkgs here.
      packages =
        nixpkgs.lib.genAttrs (builtins.filter (nixpkgs.lib.hasSuffix "-linux") supportedSystems)
          (
            system:
            let
              pkgs = nixpkgs.legacyPackages.${system};
            in
            import ./overlays/pkgs.nix pkgs pkgs
          );

      # `nix run .#ci`: the CI pipeline (usage: ci/default.nix).
      apps = forAllSystems (system: {
        ci = {
          type = "app";
          program = nixpkgs.lib.getExe (nixpkgs.legacyPackages.${system}.callPackage ./ci { });
          meta.description = "Check, build every configuration, upload to the binary cache";
        };
        public-terms = {
          type = "app";
          program = nixpkgs.lib.getExe (
            nixpkgs.legacyPackages.${system}.callPackage ./ci/public-terms.nix { }
          );
          meta.description = "Fail if a term of the private denylist appears in this public repository";
        };
      });

      checks = forAllSystems (
        system:
        let
          homeServer = self.nixosConfigurations.home-server;
        in
        {
          composition = import ./tests/composition.nix {
            inherit system nixpkgs;
            inherit (inputs) home-manager sops-nix;
          };
          lint = self.lib.mkLintCheck nixpkgs.legacyPackages.${system} ./.;
          niri-config = nixpkgs.legacyPackages.${system}.callPackage ./ci/niri-config.nix { } ./. (
            nixpkgs.lib.filter (home: home.pkgs.stdenv.hostPlatform.system == system) (
              builtins.attrValues self.homeConfigurations
            )
          );
        }
        # VM test (needs KVM): only on the host's own platform.
        // nixpkgs.lib.optionalAttrs (system == homeServer.pkgs.stdenv.hostPlatform.system) {
          home-server = import ./tests/home-server.nix {
            pkgs = nixpkgs.legacyPackages.${system};
            nixosConfiguration = homeServer;
          };
        }
      );

      devShells = forAllSystems (
        system:
        import ./devshells {
          pkgs = import nixpkgs {
            inherit system;
            overlays = customOverlays;
            config = lib.nixpkgsConfig;
          };
        }
      );
    };
}

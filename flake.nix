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
    plasma-manager = {
      url = "github:nix-community/plasma-manager";
      inputs.nixpkgs.follows = "nixpkgs";
      inputs.home-manager.follows = "home-manager";
    };

    # Temporary workaround for NixOS/nixpkgs#126590 (long XDG_DATA_DIRS slowing down Plasma/Qt);
    # shims affected Plasma wrappers via profile-level lookups. Drop once fixed upstream.
    laminix = {
      url = "github:jackboykin/laminix";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    # Scrollable niri-style KWin tiling script + C++ clipping/focus effects (installed at NixOS
    # level so KWin finds its Qt plugins on QT_PLUGIN_PATH; off until toggled via `kiri-mode`).
    kiri = {
      url = "github:SeniorMatt/kiri";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    # Scrolling column tiling KWin plugin + widgets (enabled on asus-laptop).
    konveyor = {
      url = "github:DevL0rd/Konveyor";
      inputs.nixpkgs.follows = "nixpkgs";
      inputs.home-manager.follows = "home-manager";
      inputs.plasma-manager.follows = "plasma-manager";
    };

    nix-flatpak.url = "github:gmodena/nix-flatpak/?ref=latest";

    # Weekly prebuilt nix-index database (command-not-found lookups without a local index run).
    # Only its nix-index-with-db package is used (home/cli.nix); its Home Manager module
    # would enable nix-index for every user.
    nix-index-database = {
      url = "github:nix-community/nix-index-database";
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
      customOverlays = import ./overlays;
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
          inputs.kiri.nixosModules.default
          inputs.konveyor.nixosModules.default
          inputs.laminix.nixosModules.default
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
            inherit (inputs)
              home-manager
              kiri
              konveyor
              laminix
              sops-nix
              ;
          };
          lint = self.lib.mkLintCheck nixpkgs.legacyPackages.${system} ./.;
        }
        # VM test (needs KVM): only on the host's own platform.
        // nixpkgs.lib.optionalAttrs (system == homeServer.pkgs.stdenv.hostPlatform.system) {
          home-server = import ./tests/home-server.nix {
            pkgs = nixpkgs.legacyPackages.${system};
            nixosConfiguration = homeServer;
          };
        }
      );
    };
}

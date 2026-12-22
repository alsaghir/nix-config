# The composition check (README "Verification without activation"): builds the registry
# machinery against tests/fixtures, without Ahmed's external integrations.
{
  nixpkgs,
  home-manager,
  kiri,
  konveyor,
  laminix,
  sops-nix,
  system,
}:
let
  inherit (nixpkgs) lib;
  pkgs = nixpkgs.legacyPackages.${system};
  registry = {
    users = {
      friend = {
        username = "friend";
        homeDirectory = "/home/friend";
      };
      guest = {
        username = "guest";
        homeDirectory = "/home/guest";
      };
    };
    hosts = {
      first = {
        inherit system;
        primaryUser = "friend";
        desktops = [
          "plasma"
        ];
        userModules = {
          friend = [ ];
          guest = [ ];
        };
      };
      second = {
        inherit system;
        primaryUser = "friend";
        userModules.friend = [
          { home.sessionVariables.PROFILE_HOST = lib.mkForce "registry"; }
        ];
      };
      third = {
        inherit system;
        primaryUser = "friend";
        userModules.friend = [ ];
      };
    };
  };
  builders = import ../lib {
    inherit lib registry;
    usersDir = ./fixtures/users;
    hostsDir = ./fixtures/hosts;
  };
  homes = builders.mkAllHomeConfigurations {
    inherit nixpkgs home-manager;
    inputs = { };
  };
  first = homes."friend@first".config;
  second = homes."friend@second".config;
  third = homes."friend@third".config;
  guest = homes."guest@first".config;
  missingProfile =
    (import ../lib {
      inherit lib;
      usersDir = ./fixtures/users;
      registry = {
        users.ghost = {
          username = "ghost";
          homeDirectory = "/home/ghost";
        };
        hosts.first = {
          inherit system;
          primaryUser = "ghost";
          userModules.ghost = [ ];
        };
      };
    }).mkAllHomeConfigurations
      {
        inherit nixpkgs home-manager;
        inputs = { };
      };
  systems = builders.mkAllNixosSystems {
    inherit nixpkgs;
    inputs = { };
    self.rev = "composition-test";
    sharedModules = [
      kiri.nixosModules.default # mirrors flake.nix; nixos/desktop/plasma.nix sets programs.kiri.enable
      konveyor.nixosModules.default # mirrors flake.nix; hosts/asus-laptop sets programs.konveyor.enable
      laminix.nixosModules.default # mirrors flake.nix; nixos/desktop/plasma.nix sets environment.laminix.*
      sops-nix.nixosModules.sops # mirrors flake.nix; nixos/ modules set sops.* options
      ../nixos
      (lib.modules.importApply ../nixos/core/flake-pinning.nix {
        inputs = {
          inherit nixpkgs;
          notAFlake = { };
        };
      })
    ];
  };
  systemConfig = systems.first;
  sysUsers = systemConfig.config.users.users;
in
assert
  builtins.attrNames homes == [
    "friend@first"
    "friend@second"
    "friend@third"
    "guest@first"
  ];
assert first.home.username == "friend";
assert first.home.homeDirectory == "/home/friend";
assert guest.home.username == "guest";
assert second.home.homeDirectory == "/srv/friend";
assert second.home.sessionVariables.PROFILE_HOST == "registry";
assert
  first.nixConfig.desktops == [
    "plasma"
  ];
assert third.nixConfig.desktops == [ ];
assert
  first.nixConfig.writableConfigDirs == {
    host = "tests/fixtures/users/friend/first/config";
    user = "tests/fixtures/users/friend/config";
  };
assert lib.hasSuffix ".drv" homes."friend@first".activationPackage.drvPath;
assert lib.hasSuffix ".drv" homes."friend@second".activationPackage.drvPath;
assert lib.hasSuffix ".drv" homes."guest@first".activationPackage.drvPath;
assert !(first ? sops);
assert !(first.programs ? ai-rules);
assert !(first.services ? flatpak);
assert
  !(builtins.tryEval (
    lib.deepSeq
      (lib.evalModules {
        modules = [
          ../lib/desktops.nix
          { nixConfig.desktops = [ "not-a-desktop" ]; }
        ];
      }).config.nixConfig.desktops
      true
  )).success;
assert !(builtins.tryEval missingProfile."ghost@first".config.home.username).success;
assert
  pkgs.stdenv.hostPlatform.isLinux
  -> (
    # only hosts with hosts/<host>/default.nix become NixOS systems
    builtins.attrNames systems == [ "first" ]
    && systemConfig.config.networking.hostName == "first"
    && systemConfig.config.nixConfig.primaryUser == "friend"
    && sysUsers.friend.isNormalUser
    && sysUsers.friend.home == "/home/friend"
    && sysUsers.guest.isNormalUser
    && systemConfig.config.system.configurationRevision == "composition-test"
    && systemConfig.pkgs.stdenv.hostPlatform.system == system
    && !systemConfig.config.nix.channel.enable
    # all nixos/ modules import cleanly, are off unless enabled, and take host parameters
    # registry desktops enable their modules; the host's own `enable = false` wins
    && !systemConfig.config.services.desktopManager.plasma6.enable
    && !systemConfig.config.services.openssh.enable
    && systemConfig.config.boot.loader.systemd-boot.enable
    && !systemConfig.config.boot.loader.grub.enable
    && !systemConfig.config.hardware.bluetooth.enable
    && !systemConfig.config.virtualisation.docker.enable
    && !systemConfig.config.virtualisation.libvirtd.enable
    && !systemConfig.config.services.harmonia.cache.enable
    && systemConfig.config.services.jellyfin.enable
    &&
      systemConfig.config.systemd.services.jellyfin.serviceConfig.BindReadOnlyPaths
      == [ "\"/srv/movies:/media/movies\"" ]
    && builtins.attrNames systemConfig.config.nix.registry == [ "nixpkgs" ]
    && systemConfig.config.nix.nixPath == [ "nixpkgs=flake:nixpkgs" ]
    && systemConfig.config.nix.settings.flake-registry == ""
  );
pkgs.runCommandLocal "module-composition-check" { } ''
  touch "$out"
''

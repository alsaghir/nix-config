# nixConfig.checkout: where this repo is cloned on the machine. Everything that acts on the
# live working tree reads it from here: nh (NH_FLAKE), the justfile recipes, and
# nixConfig.writableConfigs (lib/writable-configs.nix), symlinked into the clone here.
# A flake is evaluated from a store copy, so the clone's location can't be detected; it is
# declared per user (users/<user>/default.nix), overridable per host (users/<user>/<host>/).
{ config, lib, ... }:
let
  cfg = config.nixConfig;
in
{
  options.nixConfig.checkout = lib.mkOption {
    type = lib.types.nullOr (lib.types.strMatching "/.+");
    default = null;
    example = "/home/alice/src/nix-config";
    description = "Absolute path of this repository's clone; null if the machine has none.";
  };

  config = {
    programs.nh.flake = lib.mkIf (cfg.checkout != null) cfg.checkout;

    xdg.configFile = lib.mkMerge (
      lib.mapAttrsToList (
        scope: paths:
        lib.genAttrs paths (path: {
          source = config.lib.file.mkOutOfStoreSymlink (
            lib.throwIf (cfg.checkout == null)
              "nixConfig.writableConfigs needs nixConfig.checkout: they are symlinks into the clone."
              "${cfg.checkout}/${cfg.writableConfigDirs.${scope}}/${path}"
          );
        })
      ) cfg.writableConfigs
    );
  };
}

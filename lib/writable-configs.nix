# nixConfig.writableConfigs: paths under ~/.config that apps write at runtime (settings GUIs), kept
# in the repo instead of the store so each change shows up in `git diff` to keep or restore.
# home/checkout.nix links each to the same path under writableConfigDir in the clone; lib/default.nix
# sets writableConfigDir per user@host, so these are never shared between machines.
{ lib, ... }:
let
  relativePath = lib.types.strMatching "[^/].*";
in
{
  options.nixConfig = {
    writableConfigDir = lib.mkOption {
      type = relativePath;
      description = "Repo directory, relative to nixConfig.checkout, mirroring ~/.config for writableConfigs.";
    };
    writableConfigs = lib.mkOption {
      type = lib.types.listOf relativePath;
      default = [ ];
      example = [ "dms/settings.json" ];
      description = "Files or directories under ~/.config linked to the same path in writableConfigDir.";
    };
  };
}

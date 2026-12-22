# nixConfig.writableConfigs: paths under ~/.config that are edited at runtime (settings GUIs, a
# hand-edited editor config), kept in the repo instead of the store so each change shows up in
# `git diff` to keep or restore. home/checkout.nix links each to the same path under the
# matching writableConfigDirs entry in the clone; lib/default.nix sets those directories:
#   host: users/<user>/<host>/config, never shared between machines (e.g. KWin's monitor layout)
#   user: users/<user>/config, shared by all of the user's machines (editor config)
{ lib, ... }:
let
  relativePath = lib.types.strMatching "[^/].*";
  scopes = {
    host = "this machine only";
    user = "all of the user's machines";
  };
in
{
  options.nixConfig = {
    writableConfigDirs = lib.mapAttrs (
      scope: sharedBy:
      lib.mkOption {
        type = relativePath;
        description = "Repo directory, relative to nixConfig.checkout, mirroring ~/.config for writableConfigs.${scope} (${sharedBy}).";
      }
    ) scopes;

    writableConfigs = lib.mapAttrs (
      scope: sharedBy:
      lib.mkOption {
        type = lib.types.listOf relativePath;
        default = [ ];
        example = [ "kwinoutputconfig.json" ];
        description = "Files or directories under ~/.config linked to the same path in writableConfigDirs.${scope} (${sharedBy}).";
      }
    ) scopes;
  };
}

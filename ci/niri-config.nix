# `nix flake check`: every niri user@host's native config (users/<user>/<host>/config/niri,
# linked by nixConfig.writableConfigs) parses in niri together with its generated displays.kdl,
# so a broken hand or DMS edit fails here instead of at login.
{
  lib,
  niri,
  runCommand,
}:
root: homes:
runCommand "niri-config" { nativeBuildInputs = [ niri ]; } (
  lib.concatMapStrings (
    home:
    let
      inherit (home.config.nixConfig) writableConfigDir;
      dir = "$TMPDIR/${writableConfigDir}/niri";
    in
    ''
      mkdir -p "${dir}"
      cp -r ${root + "/${writableConfigDir}/niri"}/. "${dir}"
      chmod -R u+w "${dir}"
      cp ${home.config.xdg.configFile."niri/displays.kdl".source} "${dir}/displays.kdl"
      niri validate -c "${dir}/config.kdl"
    ''
  ) (lib.filter (home: home.config.nixConfig.desktop.niri.enable) homes)
  + ''
    touch $out
  ''
)

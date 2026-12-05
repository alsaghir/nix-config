# `nix flake check`: every niri user@host's native config (users/<user>/<host>/config/niri,
# linked by nixConfig.writableConfigs.host) parses in niri,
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
      writableConfigDir = home.config.nixConfig.writableConfigDirs.host;
      dir = "$TMPDIR/${writableConfigDir}/niri";
    in
    ''
      mkdir -p "${dir}"
      cp -r ${root + "/${writableConfigDir}/niri"}/. "${dir}"
      chmod -R u+w "${dir}"
      niri validate -c "${dir}/config.kdl"
    ''
  ) (lib.filter (home: home.config.nixConfig.desktop.niri.enable) homes)
  + ''
    touch $out
  ''
)

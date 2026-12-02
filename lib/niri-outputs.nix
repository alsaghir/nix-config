# niri `output` nodes from nixConfig.displays (lib/displays.nix), shared by the session
# (home/desktop/niri.nix → ~/.config/niri/displays.kdl) and the login screen (nixos/desktop/dms.nix).
lib: displays:
lib.concatStrings (
  lib.mapAttrsToList (
    name: d:
    let
      refresh = lib.optionalString (d.refresh != null) "@${toString d.refresh}";
    in
    ''
      output "${name}" {
          mode "${toString d.width}x${toString d.height}${refresh}"
          position x=${toString d.x} y=${toString d.y}
      ${lib.optionalString (d.scale != null) "    scale ${toString d.scale}\n"}}
    ''
  ) displays
)

# Off by default; a desktop listed in the registry (lib/desktops.nix) enables itself and its parts.
{
  imports = [
    ./common.nix
    ./dms.nix
    ./fonts.nix
    ./gnome.nix
    ./niri.nix
  ];
}

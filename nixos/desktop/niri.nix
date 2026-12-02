# niri desktop, system side (the session itself: home/desktop/niri.nix).
{ config, lib, ... }:
let
  cfg = config.nixConfig.desktop.niri;
in
{
  options.nixConfig.desktop.niri.enable =
    lib.mkEnableOption "the niri desktop (with the DMS greeter)"
    // {
      default = lib.elem "niri" config.nixConfig.desktops;
    };

  config = lib.mkIf cfg.enable {
    # The rest of this desktop; each can still be switched off individually.
    nixConfig.desktop = {
      common.enable = lib.mkDefault true;
      dms.enable = lib.mkDefault true;
    };

    i18n.inputMethod = {
      enable = true;
      type = "ibus";
    };

    programs.niri.enable = true;
    # programs.niri.useNautilus stays at its default (true): Nautilus backs xdg-desktop-portal-gnome's
    # FileChooser, so file dialogs share the file manager's UI.

    # Nautilus full-text/metadata search. Indexes XDG dirs (Documents, Downloads, Pictures, …) + $HOME top level;
    # ~/Projects is not indexed. Change via dconf org/freedesktop/tracker/miner/files index-recursive-directories.
    # Status: localsearch status
    services.gnome.localsearch.enable = true;
    services.gnome.tinysparql.enable = true; # the store localsearch writes to
  };
}

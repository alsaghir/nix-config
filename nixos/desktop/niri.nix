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

    programs.niri = {
      enable = true;
      # File dialogs come from the KDE portal (home/desktop/niri.nix), so xdg-desktop-portal-gnome
      # doesn't need Nautilus.
      useNautilus = false;
    };
  };
}

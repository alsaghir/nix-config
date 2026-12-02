# ahmed's DMS desktop widget positions on asus-laptop. The widgets themselves are in
# ./config/dms/settings.json (desktopWidgetInstances, editable in the DMS GUI); positions live in the
# generated session.json, keyed by those widget ids. syncPositionAcrossScreens stores one
# "_synced" position, as fractions of the screen, used on every output, including ones not in
# hosts/asus-laptop/displays.nix.
{ config, ... }:
let
  clock = "dw_1794843642879_yxovj2l9a";
  systemMonitor = "dw_1794843747110_p3mp8c4pv";

  # Top-right corner: offsets (px) from the right/top edge, as laid out on DP-1.
  reference = config.nixConfig.displays.DP-1;
  topRight = size: rightOffset: {
    _synced = size // {
      x = rightOffset / (reference.width * 1.0);
      y = 60 / (reference.height * 1.0);
      anchorX = "end";
    };
  };
in
{
  programs.dank-material-shell.session = {
    desktopWidgetInstancePositions = {
      ${clock} = topRight {
        width = 200;
        height = 200;
      } 110;
      ${systemMonitor} = topRight {
        width = 320;
        height = 480;
      } 350;
    };
    desktopWidgetGridSettings.DP-1 = {
      enabled = true;
      size = 30;
    };
  };
}

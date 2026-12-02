# ahmed's DMS preferences on asus-laptop; home/desktop/dms.nix holds the integration.
# These go to the generated session.json (read-only) and plugin settings. Desktop widgets themselves
# are in ./config/dms/settings.json (desktopWidgetInstances, editable in the DMS GUI); their
# positions are here, keyed by those widget ids. syncPositionAcrossScreens stores one "_synced"
# position, as fractions of the screen, used on every output.
{ pluginRegistry }:
{
  config,
  lib,
  pkgs,
  ...
}:
let
  location = {
    name = "القاهرة";
    # Strings: Nix prints floats with 6 significant digits.
    latitude = "30.0443879";
    longitude = "31.2357257";
  };
  wallpaperCycleSeconds = 3 * 60;

  clock = "dw_1794843642879_yxovj2l9a";
  systemMonitor = "dw_1794843747110_p3mp8c4pv";

  # Top-right corner: offsets (px) from the right/top edge, as laid out on a 2560x1440 screen.
  reference = {
    width = 2560;
    height = 1440;
  };
  topRight = size: rightOffset: {
    _synced = size // {
      x = rightOffset / (reference.width * 1.0);
      y = 60 / (reference.height * 1.0);
      anchorX = "end";
    };
  };
in
{
  programs.dank-material-shell = {
    session = {
      weatherLocation = location.name;
      weatherCoordinates = "${location.latitude},${location.longitude}";
      # App ids as DMS records them when pinning (`dms ipc call settings dumpSession`); they are the
      # apps' StartupWMClass or desktop ids.
      dockPins.dock = [
        "firefox"
        "com.mitchellh.ghostty"
        "github-copilot-app"
        "BiglyBT Extreme Mod"
        "microsoft-edge"
        "code"
        "thunderbird"
      ];
      wallpaperPath = "${config.home.homeDirectory}/Pictures/wallpapers/1351306.png";
      wallpaperCyclingEnabled = true;
      wallpaperCyclingInterval = wallpaperCycleSeconds;
      perMonitorWallpaper = true;
      wallpaperTransition = "random";
      includedTransitions = [
        "fade"
        "wipe"
        "disc"
        "stripes"
        "iris bloom"
        "pixelate"
        "portal"
      ];
      # perMonitorWallpaper cycles only the outputs listed here, by connector (`niri msg outputs`).
      monitorCyclingSettings =
        lib.genAttrs
          [
            "DP-1"
            "HDMI-A-1"
            "eDP-1"
          ]
          (_: {
            enabled = true;
            mode = "interval";
            interval = wallpaperCycleSeconds;
          });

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
    clipboardSettings = {
      clearAtStartup = true;
      disabled = false;
      disableHistory = false;
      disablePersist = true;
    };
    # nix eval github:duxlabs-dev/dux-plugin-registry#packages.x86_64-linux --apply builtins.attrNames
    plugins.mediaPlayer = {
      enable = true;
      src = pluginRegistry.packages.${pkgs.stdenv.hostPlatform.system}.mediaPlayer;
      settings.preferredSource = "spotify";
    };
  };
}

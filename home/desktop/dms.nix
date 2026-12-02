# Commands
#
# Restart dms
# dms kill; niri msg action spawn -- dms run
#
# Keys
# Mod+Shift+/
#
# Niri keybindings and commands
# niri msg action show-hotkey-overlay

{ pluginRegistry, qt6ctKdeAur }:
{
  config,
  lib,
  pkgs,
  ...
}:
let
  # DMS matugen writes these from the wallpaper (matugenTemplateGtk / matugenTemplateKcolorscheme
  # in settings.json); gtk and qt below load them, the same imports DMS's "Apply GTK/Qt colors"
  # buttons would set, but declarative (DMS detects and respects the home-manager symlinks).
  gtkPaletteImport = ''@import url("dank-colors.css");'';
  kdeColorScheme = "DankMatugen";

  # nixpkgs' qt6ct + the AUR qt6ct-kde patch. The AUR repo is a flake input,
  # so `nix flake update` bumps it; if the patch stops applying, the build fails before switching.
  qt6ct-kde = pkgs.kdePackages.qt6ct.overrideAttrs (oldAttrs: {
    patches = (oldAttrs.patches or [ ]) ++ [ "${qt6ctKdeAur}/qt6ct-shenanigans.patch" ];
    buildInputs = oldAttrs.buildInputs ++ [ pkgs.kdePackages.qqc2-desktop-style ];
  });

  location = {
    name = "القاهرة";
    # Strings: Nix prints floats with 6 significant digits.
    latitude = "30.0443879";
    longitude = "31.2357257";
  };
  wallpaperCycleSeconds = 3 * 60;
in
{
  options.nixConfig.desktop.dms.enable =
    lib.mkEnableOption "Dux Modular Shell (bar, launcher, notifications)";

  config = lib.mkIf config.nixConfig.desktop.dms.enable {
    # Written by the DMS settings GUI, so it lives in the repo (users/<user>/<host>/config/):
    # `git diff` shows each GUI change to keep or restore.
    nixConfig.writableConfigs = [ "dms/settings.json" ];

    # GTK apps follow the wallpaper colours: gtk.css imports DMS's generated stylesheet.
    # Restart a running GTK app to see new colours. Dark/light is runtime-only (DMS toggle): DMS
    # switches gtk-theme between adw-gtk3 and adw-gtk3-dark and syncs the portal color-scheme, so
    # the theme below is only the login default, and there is no prefer-dark-theme key (it would
    # pin GTK3 to dark).
    gtk = {
      enable = true;
      theme = {
        name = "adw-gtk3-dark";
        package = pkgs.adw-gtk3;
      };
      gtk3.extraCss = gtkPaletteImport;
      gtk4 = {
        theme = null;
        # libadwaita >= 1.6 widgets read --accent-* vars, which its stylesheet binds to the
        # system accent preset (gsettings accent-color, e.g. blue), ignoring our @define-color.
        # Rebinding them here (user priority) makes accents follow the DMS palette.
        extraCss = ''
          ${gtkPaletteImport}
          :root {
            --accent-color: @accent_color;
            --accent-bg-color: @accent_bg_color;
            --accent-fg-color: @accent_fg_color;
          }
        '';
      };
    };

    # Qt apps follow the wallpaper colours through qt6ct-kde: DMS writes a KDE colour scheme
    # (KDE format needs the kde patch) and qt6ct.conf points at it.
    # enable = true also exports QT_PLUGIN_PATH (profile plugins), without which libqt6ct.so is never found.
    # Colours load at app start; restart a running Qt app to see a new palette.
    qt = {
      enable = true;
      platformTheme = {
        name = "qt6ct";
        package = qt6ct-kde; # replaces stock qt6ct (same plugin file, would collide)
      };
      qt6ctSettings.Appearance = {
        style = "Breeze"; # KDE style, honors KDE color schemes; built-in alternative: "Fusion" (plainer)
        custom_palette = true;
        color_scheme_path = "${config.xdg.dataHome}/color-schemes/${kdeColorScheme}.colors";
        icon_theme = "Adwaita"; # same as GTK
        standard_dialogs = "xdgdesktopportal"; # Nautilus file chooser
      };
    };
    home.packages = [ pkgs.kdePackages.breeze ]; # the Qt style above

    programs.dank-material-shell = {
      enable = true;
      enableSystemMonitoring = true;
      enableVPN = true;
      enableDynamicTheming = true;
      enableAudioWavelength = true;
      enableCalendarEvents = true;
      managePluginSettings = true;
      systemd = {
        enable = false; # Systemd service for auto-start
        restartIfChanged = true; # Auto-restart dms.service when dank-material-shell changes
      };
      # settings.json is not generated: see writableConfigs above.
      # session.json stays generated (read-only): it also holds runtime state (current wallpaper,
      # launcher history) that would make the repo noisy. Skip runtime state keys here
      # (monitorWallpapers, launcherQueryHistory, configVersion).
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

        # One entry per display of this host (nixConfig.displays)
        monitorCyclingSettings = lib.mapAttrs (_: _: {
          enabled = true;
          mode = "interval";
          interval = wallpaperCycleSeconds;
        }) config.nixConfig.displays;
      };
      clipboardSettings = {
        clearAtStartup = true;
        disabled = false;
        disableHistory = false;
        disablePersist = true;
      };

      # nix eval github:duxlabs-dev/dux-plugin-registry#packages.x86_64-linux --apply builtins.attrNames
      plugins = {
        mediaPlayer = {
          enable = true;
          src = pluginRegistry.packages.${pkgs.stdenv.hostPlatform.system}.mediaPlayer;
          settings = {
            preferredSource = "spotify";
          };
        };
      };
    };

    home.sessionVariables = {
      DMS_PRIVESC = "sudo";
    };

    # Text and code open in the DMS notepad (editors such as VS Code also claim these).
    # Merged with xdg.mimeApps in home/desktop/common.nix and home/desktop/niri.nix.
    xdg.mimeApps.defaultApplications = lib.genAttrs [
      "text/plain"
      "text/markdown"
      "application/json"
      "application/x-zerosize" # empty files
      "text/x-csrc"
      "text/x-c++src"
      "text/x-python"
      "text/x-shellscript"
    ] (_: "dev.duxlabs.shell.notepad.desktop");
  };
}

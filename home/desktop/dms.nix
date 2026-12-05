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

{ qt6ctKdeAur }:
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
  ghosttyTheme = "dankcolors";

  # nixpkgs' qt6ct + the AUR qt6ct-kde patch. The AUR repo is a flake input,
  # so `nix flake update` bumps it; if the patch stops applying, the build fails before switching.
  qt6ct-kde = pkgs.kdePackages.qt6ct.overrideAttrs (oldAttrs: {
    patches = (oldAttrs.patches or [ ]) ++ [ "${qt6ctKdeAur}/qt6ct-shenanigans.patch" ];
    buildInputs = oldAttrs.buildInputs ++ [ pkgs.kdePackages.qqc2-desktop-style ];
  });

  # Runs `command` when DMS rewrites `file`, for apps that load colours only at start.
  # DMS rewrites each file several times per change (a burst over a few seconds): the delay lets
  # one run cover the whole burst and act on the final colours, and no start limit keeps a burst
  # from failing the unit for the rest of the session.
  onPaletteChange =
    {
      name,
      description,
      file,
      command,
    }:
    {
      paths.${name} = {
        Unit.Description = "Watch DMS colours: ${description}";
        Path.PathChanged = file;
        Install.WantedBy = [ "default.target" ];
      };
      services.${name} = {
        Unit = {
          Description = description;
          StartLimitIntervalSec = 0;
        };
        Service = {
          Type = "oneshot";
          ExecStartPre = "${pkgs.coreutils}/bin/sleep 3";
          ExecStart = command;
        };
      };
    };
in
{
  options.nixConfig.desktop.dms.enable =
    lib.mkEnableOption "Dux Modular Shell (bar, launcher, notifications)";

  config = lib.mkIf config.nixConfig.desktop.dms.enable {
    # Written by the DMS settings GUI, so it lives in the repo (users/<user>/<host>/config/):
    # `git diff` shows each GUI change to keep or restore.
    nixConfig.writableConfigs.host = [ "dms/settings.json" ];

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
        standard_dialogs = "xdgdesktopportal"; # portal file chooser (routed in home/desktop/niri.nix)
      };
    };
    # Qt apps on KDE's platform theme instead (the KDE file chooser, home/desktop/niri.nix) read
    # the same scheme file through kdeglobals, so they follow the wallpaper colours too.
    # KDE writes its own state into ~/.config/kdeglobals (a read-only link fails to lock), so these
    # are system-level defaults under the profile's etc/xdg, which is on XDG_CONFIG_DIRS.
    home.packages = [
      pkgs.kdePackages.breeze # the Qt style above
      (pkgs.writeTextDir "etc/xdg/kdeglobals" (
        lib.generators.toINI { } {
          General.ColorScheme = kdeColorScheme;
          # Breeze icons are recoloured to the scheme; Adwaita's stay dark on a dark scheme.
          Icons.Theme = "breeze";
        }
      ))
    ];
    # Ghostty follows the wallpaper colours and dark/light through DMS's generated theme; its
    # window theme (auto) follows the terminal background, so GTK parts like the scrollbar match.
    programs.ghostty.settings.theme = ghosttyTheme;

    systemd.user = lib.mkMerge [
      # KDE apps reload colours only on KDE's change signal, which DMS doesn't send; the KDE file
      # chooser runs for the whole session, so restart it. A no-op while it isn't running.
      (onPaletteChange {
        name = "kde-portal-palette";
        description = "Restart the KDE file chooser with the new DMS colours";
        file = "${config.xdg.dataHome}/color-schemes/${kdeColorScheme}.colors";
        command = "${pkgs.systemd}/bin/systemctl --user try-restart plasma-xdg-desktop-portal-kde.service";
      })
      # Ghostty doesn't watch theme files; SIGUSR2 reloads its config. Signal whichever process
      # owns its single-instance D-Bus name, however it was started; a no-op when none runs.
      (onPaletteChange {
        name = "ghostty-palette";
        description = "Reload Ghostty with the new DMS colours";
        file = "${config.xdg.configHome}/ghostty/themes/${ghosttyTheme}";
        command = pkgs.writeShellScript "reload-ghostty" ''
          reply=$(${pkgs.systemd}/bin/busctl --user call org.freedesktop.DBus /org/freedesktop/DBus \
            org.freedesktop.DBus GetConnectionUnixProcessID s com.mitchellh.ghostty 2>/dev/null) || exit 0
          kill -USR2 "''${reply#u }"
        '';
      })
    ];

    programs.dank-material-shell = {
      enable = true;
      enableSystemMonitoring = true;
      enableVPN = true;
      enableDynamicTheming = true;
      enableAudioWavelength = true;
      enableCalendarEvents = true;
      managePluginSettings = true;
      # Started by niri (spawn-at-startup in config.kdl), not by its systemd unit (off by default).
      # settings.json is not generated: see writableConfigs above. session.json and plugins are,
      # from the user's host profile (e.g. users/ahmed/asus-laptop/dms.nix): session.json also holds
      # runtime state (current wallpaper, launcher history) that would make the repo noisy. Skip
      # runtime state keys there (monitorWallpapers, launcherQueryHistory, configVersion).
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

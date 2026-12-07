{
  config,
  lib,
  pkgs,
  ...
}:
let
  cfg = config.nixConfig.desktop.niri;
  nemo = pkgs.nemo-with-extensions; # default extensions include nemo-fileroller
in
{
  options.nixConfig.desktop.niri.enable = lib.mkEnableOption "the niri session" // {
    default = lib.elem "niri" config.nixConfig.desktops;
  };

  config = lib.mkIf cfg.enable {
    # The rest of this desktop; each can still be switched off individually.
    nixConfig.desktop = {
      common.enable = lib.mkDefault true;
      dms.enable = lib.mkDefault true;
    };

    services.gnome-keyring.enable = true;
    home.packages = with pkgs; [
      gcr_4

      # Desktop apps GNOME used to provide (image viewer: nomacs, in users/ahmed/asus-laptop/default.nix).
      # File manager: Nemo (default, see mimeApps and FileManager1 below); Thunar as alternative.
      nemo
      (thunar.override { thunarPlugins = [ thunar-archive-plugin ]; })
      # Thunar's companions (an Xfce session would provide them). Each ships its D-Bus and
      # systemd user services, found through the profile like the portals'.
      xfconf # Thunar's preferences store; without it every setting is lost on restart
      tumbler # Thunar's thumbnailer; also runs the .thumbnailer files below, as Nemo does
      xfce4-exo # exo-open, used by Thunar's "Open Terminal Here" (helpers.rc below)
      file-roller # archives; Nemo/Thunar "Extract"/"Compress"
      papers # PDF viewer (also its own PDF thumbnailer)
      glycin-thumbnailer # image thumbnails (same picks as the nixpkgs GNOME module)
      gst-thumbnailers # audio/video thumbnails
      libnotify # notify-send: shell notification previews and scripts
      gnome-calculator
      gnome-tecla # keyboard layout viewer

      nirimod # niri settings GUI; edits the repo-linked config.kdl like any other editor
      xwayland-satellite # niri spawns it on demand for X11 apps

      # Qt client-side decorations (QT_WAYLAND_DECORATION in config.kdl).
      qadwaitadecorations
      qadwaitadecorations-qt6

      kdePackages.plasma-integration # KDE platform theme for the KDE file chooser (below)

      # The KDE file chooser trashes through KIO, which refuses once the trash's apparent size
      # passes 10% of the partition ("The trash is full"), counting sparse torrent files at full
      # size; GNOME's trash has no such limit. A default under the profile's etc/xdg (on
      # XDG_CONFIG_DIRS), so KDE's own settings can still override it in ~/.config/ktrashrc.
      (writeTextDir "etc/xdg/ktrashrc" (
        lib.generators.toINI { } {
          "${config.xdg.dataHome}/Trash".UseSizeLimit = false;
        }
      ))
    ];

    xdg.portal = {
      enable = true;
      xdgOpenUsePortal = true;
      # Home Manager's portal dir replaces the system one, so niri's own portals are listed here
      # too: gnome for screencasting, niri's niri-portals.conf for routing.
      extraPortals = [
        pkgs.xdg-desktop-portal-gtk
        pkgs.xdg-desktop-portal-gnome
        # File chooser only (routed below): its "Open Containing Folder" works on files too.
        pkgs.kdePackages.xdg-desktop-portal-kde
      ];
      configPackages = [
        pkgs.xdg-desktop-portal-gtk
        pkgs.niri
      ];
      config.common = {
        # Explicit rather than "*", so the kde backend only gets what's routed to it.
        default = [
          "gtk"
          "gnome"
        ];
        # gtk as fallback if kde fails to start.
        "org.freedesktop.impl.portal.FileChooser" = [
          "kde"
          "gtk"
        ];
      };
    };

    # The KDE portal is a Qt app itself: under qt6ct (standard_dialogs = xdgdesktopportal) it asks
    # the portal for its FileChooser while the portal waits for it to start, a deadlock until
    # D-Bus's 25 s timeout that leaves no file chooser at all. KDE's own platform theme avoids
    # that; it takes its colours from kdeglobals (home/desktop/dms.nix). Its plugin is in the
    # package list above.
    xdg.configFile."systemd/user/plasma-xdg-desktop-portal-kde.service.d/platform-theme.conf".text = ''
      [Service]
      Environment=QT_QPA_PLATFORMTHEME=kde
    '';

    # "Open Containing Folder" (the file chooser, browsers' downloads) goes through this D-Bus
    # name. Nemo and Thunar both provide it, and D-Bus keeps whichever it finds first; the user
    # services dir is searched first, so this makes Nemo win.
    xdg.dataFile."dbus-1/services/org.freedesktop.FileManager1.service".source =
      "${nemo}/share/dbus-1/services/nemo.FileManager1.service";

    # Thunar quirks with adw-gtk3:
    # - It tints selected icons with the view's :active background when unfocused, which adw-gtk3
    #   leaves at the dark view colour, so they turn black; match the focused tint instead.
    # - It paints selections with theme_selected_bg_color at full opacity when focused (half when
    #   unfocused); adw-gtk3 sets it to the solid accent, which hides the label on light accents.
    #   Named colours are global, but adw-gtk3 itself only defines this one for legacy apps.
    gtk.gtk3.extraCss = lib.mkAfter ''
      .thunar .view:active {
        background-color: alpha(@accent_bg_color, 0.25);
      }
      @define-color theme_selected_bg_color alpha(@accent_bg_color, 0.5);
    '';
    # Adwaita's full-colour places icons (home, recent) are dark-on-dark here; symbolic ones
    # follow the text colour, as in Nemo.
    xfconf.settings.thunar.misc-symbolic-icons-in-sidepane = true;

    # exo-open's terminal without Xfce's settings manager (xfce4-mime-helper): it runs this
    # program in the target folder.
    xdg.configFile."xfce4/helpers.rc".text = ''
      TerminalEmulator=ghostty
    '';

    # GTK 4 and Qt (qt6ct's standard_dialogs, home/desktop/dms.nix) use the portal's file dialog
    # on their own. Don't force it with GDK_DEBUG=portals or GTK_USE_PORTAL=1: that also forces
    # the GTK portal backends to query the portal itself, which deadlocks portal startup for
    # D-Bus's 25 s timeout and delays DMS and other apps after login.
    programs.firefox.policies.Preferences."widget.use-xdg-desktop-portal.file-picker" = {
      Value = 1;
      Status = "default";
    };

    # Nemo's "Open in Terminal" otherwise runs gnome-terminal.
    dconf.settings."org/cinnamon/desktop/applications/terminal".exec = "ghostty";

    # Merged with xdg.mimeApps in home/desktop/common.nix
    xdg.mimeApps = {
      defaultApplications = {
        "inode/directory" = "nemo.desktop"; # VS Code and Thunar also claim folders
        "x-scheme-handler/trash" = "nemo.desktop"; # DMS dock's default runs `xdg-open trash:///`
        "application/pdf" = "org.gnome.Papers.desktop"; # browsers, LibreOffice Draw, Krita also claim PDF
      };
      # nemo.desktop doesn't list x-scheme-handler/trash in MimeType=, so xdg-desktop-portal
      # sees zero registered apps unless it is also in [Added Associations].
      associations.added."x-scheme-handler/trash" = "nemo.desktop";
    };

    home.sessionVariables = {
      NIXOS_OZONE_WL = "1";
    };

    # Native niri config, edited in place (niri reloads on save) and by the DMS GUI (dms/*.kdl:
    # keybinds, layout, cursor, …), tracked in users/<user>/<host>/config/niri/.
    nixConfig.writableConfigs.host = [
      "niri/config.kdl"
      "niri/dms"
    ];
  };
}

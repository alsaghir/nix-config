{
  config,
  lib,
  pkgs,
  ...
}:
let
  cfg = config.nixConfig.desktop.niri;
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
      # File manager: Dux Files (programs.dux-files below); Nemo and Thunar as alternatives.
      nemo-with-extensions # default extensions include nemo-fileroller
      (thunar.override { thunarPlugins = [ thunar-archive-plugin ]; })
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
    ];

    xdg.portal = {
      enable = true;
      xdgOpenUsePortal = true;
      # Home Manager's portal dir replaces the system one, so niri's own portals are listed here
      # too: gnome for screencasting, niri's niri-portals.conf for routing.
      extraPortals = [
        pkgs.xdg-desktop-portal-gtk
        pkgs.xdg-desktop-portal-gnome
      ];
      configPackages = [
        pkgs.xdg-desktop-portal-gtk
        pkgs.niri
      ];
      config.common = {
        default = [
          "gtk"
          "*"
        ];
        # gtk as fallback if dfiles fails to start.
        "org.freedesktop.impl.portal.FileChooser" = [
          "dfiles"
          "gtk"
        ];
      };
    };

    programs.dux-files = {
      enable = true;
      systemd.enable = true; # kept running, so windows and file dialogs open instantly
      portal.enable = true; # routed above; its own portal.preferred would drop the gtk fallback
    };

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
    xdg.mimeApps.defaultApplications = {
      "inode/directory" = "dev.duxlabs.files.desktop"; # VS Code, Nemo and Thunar also claim folders
      "application/pdf" = "org.gnome.Papers.desktop"; # browsers, LibreOffice Draw, Krita also claim PDF
    };

    home.sessionVariables = {
      NIXOS_OZONE_WL = "1";
    };

    # Native niri config, edited in place (niri reloads on save) and by the DMS GUI (dms/*.kdl:
    # keybinds, layout, cursor, …), tracked in users/<user>/<host>/config/niri/.
    nixConfig.writableConfigs = [
      "niri/config.kdl"
      "niri/dms"
    ];
  };
}

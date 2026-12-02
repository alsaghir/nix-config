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
      nautilus # file manager + portal file chooser (programs.niri.useNautilus in nixos/desktop/niri.nix)
      file-roller # archives; Nautilus "Extract"/"Compress"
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
      config.common.default = [
        "gtk"
        "*"
      ];
    };

    # Merged with xdg.mimeApps in home/desktop/common.nix
    xdg.mimeApps.defaultApplications = {
      "inode/directory" = "org.gnome.Nautilus.desktop"; # VS Code also claims folders
      "application/pdf" = "org.gnome.Papers.desktop"; # browsers, LibreOffice Draw, Krita also claim PDF
    };

    home.sessionVariables = {
      NIXOS_OZONE_WL = "1";
    };

    # Written to ~/.config/environment.d, read by the systemd user manager at login.
    # greetd's login doesn't export XDG_SESSION_CLASS (GDM did), and localsearch-3.service has
    # ConditionEnvironment=XDG_SESSION_CLASS=user, so without this the indexer never starts.
    systemd.user.sessionVariables.XDG_SESSION_CLASS = "user";

    # Native niri config, edited in place (niri reloads on save) and by the DMS GUI (dms/*.kdl:
    # keybinds, layout, cursor, …), tracked in users/<user>/<host>/config/niri/.
    nixConfig.writableConfigs = [
      "niri/config.kdl"
      "niri/dms"
    ];
  };
}

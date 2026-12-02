{
  config,
  lib,
  pkgs,
  ...
}:
let
  cfg = config.nixConfig.desktop.niri;
  inherit (config.nixConfig) displays;
  connectors = internal: builtins.attrNames (lib.filterAttrs (_: d: d.internal == internal) displays);
  internals = connectors true;
  externals = connectors false;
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

      # Qt client-side decorations (QT_WAYLAND_DECORATION in config.kdl).
      qadwaitadecorations
      qadwaitadecorations-qt6
      nirimod
      xwayland-satellite # niri spawns it on demand for X11 apps
      gnome-tecla
      gnome-calculator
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

    # Monitors from nixConfig.displays (hosts/<host>/displays.nix), included by config.kdl.
    # To let DMS manage monitors instead (Settings → Displays + profiles): include dms/outputs.kdl
    # in config.kdl instead of this file, remove services.kanshi below, and set
    # displayProfileAutoSelect = true in DMS settings (config/dms/settings.json).
    xdg.configFile."niri/displays.kdl".text = import ../../lib/niri-outputs.nix lib displays;

    # Runtime output profiles, picked by which monitors are connected (exact set match).
    # docked: every external connected → internal panels off. mobile: internals only.
    # Only toggles internals; modes/positions stay in displays.kdl above.
    # Enabled only on hosts that have both internal and external displays.
    # Session-only: the greeter is a separate niri instance, so the panel stays on at login.
    # Remove when using DMS display profiles (see the displays.kdl comment above); never run both.
    services.kanshi = {
      enable = internals != [ ] && externals != [ ];
      settings = [
        {
          profile.name = "docked";
          profile.outputs =
            map (criteria: { inherit criteria; }) externals
            ++ map (criteria: {
              inherit criteria;
              status = "disable";
            }) internals;
        }
        {
          # Without this, unplugging the externals would leave the panel disabled (black screen).
          profile.name = "mobile";
          profile.outputs = map (criteria: {
            inherit criteria;
            status = "enable";
          }) internals;
        }
      ];
    };
  };
}

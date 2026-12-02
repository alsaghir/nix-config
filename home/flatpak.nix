{
  config,
  lib,
  ...
}:
{
  options.nixConfig.flatpak.enable = lib.mkEnableOption "declarative Flatpak (remotes, overrides, background install)";

  config = lib.mkIf config.nixConfig.flatpak.enable {
    services.flatpak = {
      enable = true;

      # Explicit remotes; flathub is added by default if you don't override, but
      # declaring keeps intent clear and allows extension later.
      remotes = [
        {
          name = "flathub";
          location = "https://dl.flathub.org/repo/flathub.flatpakrepo";
        }
      ];

      # Apps: services.flatpak.packages in the user profiles (e.g. users/ahmed/asus-laptop).

      update = {
        onActivation = false;
        auto = {
          enable = true;
          onCalendar = "weekly"; # systemd OnCalendar expression
        };
      };

      # Only manage declared packages/remotes (default). Switch to true to prune
      # anything installed manually.
      uninstallUnmanaged = false;

      overrides = {
        global = {
          Context = {
            filesystems = [
              "/nix/store:ro"
              "/run/current-system/sw/bin:ro"
              "xdg-config/fontconfig:ro"
              "xdg-config/gtkrc:ro"
              "xdg-config/gtkrc-2.0:ro"
              "xdg-config/gtk-2.0:ro"
              "xdg-config/gtk-3.0:ro"
              "xdg-config/gtk-4.0:ro"
              "xdg-data/themes:ro"
              "xdg-data/icons:ro"
            ];
            talk-name = [
              "org.freedesktop.portal.Trash"
              "org.gtk.vfs.*"
            ];
          };
          # No GTK_THEME here: set globally (e.g. "Adwaita:dark") it corrupts the apps' environment;
          # set it per app (overrides.<app-id>) if one needs it.
          Environment = {
            # Wrong cursor in flatpaks fix
            XCURSOR_PATH = "/run/host/user-share/icons:/run/host/share/icons";
            QT_SCALE_FACTOR = "1.3";
            QT_FONT_DPI = "120"; # 96 DPI is default, 120 DPI is 125% scaling then 144 and so on
          };
        };
      };
    };

    # This makes the Flatpak install/update run in the background
    # so 'nh os switch' doesn't wait for downloads.
    systemd.user.services.flatpak-managed-install = {
      Install = {
        WantedBy = lib.mkForce [ "default.target" ];
      };
      Unit = {
        Before = lib.mkForce [ ];
      };
      Service = {
        TimeoutStartSec = "0";
      };
    };
  };
}

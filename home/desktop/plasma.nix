# KDE Plasma 6 session settings via plasma-manager (system side: nixos/desktop/plasma.nix).
#
# plasma-manager writes only the keys declared here (overrideConfig stays false), so settings
# changed in System Settings survive unless they are also set below.
# Apps shipped by the NixOS plasma6 module (Dolphin, Okular, Konsole, Spectacle, Ark, Gwenview,
# KWalletManager, plasma-browser-integration, kde-gtk-config, breeze-gtk) are not repeated here.
{
  config,
  lib,
  pkgs,
  ...
}:
{
  options.nixConfig.desktop.plasma.enable =
    lib.mkEnableOption "the KDE Plasma 6 session settings"
    // {
      default = lib.elem "plasma" config.nixConfig.desktops;
    };

  config = lib.mkIf config.nixConfig.desktop.plasma.enable {
    nixConfig.desktop.common.enable = lib.mkDefault true;

    # kde-gtk-config rewrites gtk-{3,4}.0/settings.ini and ~/.gtkrc-2.0 from Plasma's settings;
    # Home Manager's read-only copies of those files would break that sync.
    gtk.enable = false;

    home.sessionVariables.NIXOS_OZONE_WL = "1";

    programs.firefox.nativeMessagingHosts = [ pkgs.kdePackages.plasma-browser-integration ];

    xdg.mimeApps.defaultApplications = {
      # VS Code also claims folders.
      "inode/directory" = "org.kde.dolphin.desktop";
      "application/pdf" = "okularApplication_pdf.desktop";
    };

    home.packages = with pkgs; [
      klassy
      kdePackages.krohnkite # installed only; toggle on/off in System Settings → KWin Scripts
      kdePackages.kcolorchooser
      kdePackages.filelight
      kdePackages.kcharselect
      kdePackages.kcalc
      wl-clipboard
      kwi

      # KIO refuses to trash once the trash's apparent size passes 10% of the partition
      # ("The trash is full"), counting sparse torrent files at full size. Ship a default under
      # etc/xdg (on XDG_CONFIG_DIRS) so KDE's own ~/.config/ktrashrc can still override it.
      (writeTextDir "etc/xdg/ktrashrc" (
        lib.generators.toINI { } {
          "${config.xdg.dataHome}/Trash".UseSizeLimit = false;
        }
      ))
    ];

    programs.plasma = {
      enable = true;

      workspace = {
        theme = "breeze-dark";
        colorScheme = "BreezeDark";
        iconTheme = "breeze-dark";
        cursor.theme = "breeze_cursors";
        windowDecorations = {
          library = "org.kde.klassy";
          theme = "Klassy";
        };
        wallpaperSlideShow = {
          path = [
            "${pkgs.kdePackages.plasma-workspace-wallpapers}/share/wallpapers/"
            "${config.home.homeDirectory}/Pictures/wallpapers/"
          ];
          interval = 300;
        };
      };

      kwin = {
        virtualDesktops.rows = 1;
        effects.desktopSwitching.navigationWrapping = true;
      };

      panels = [
        {
          location = "right";
          screen = [
            0
            1
          ]; # Use "all" for all monitors
          lengthMode = "fit";
          # https://nix-community.github.io/plasma-manager/options.xhtml#opt-programs.plasma.panels._.widgets
          widgets = [
            { kickerdash = { }; }
            {
              pager.general = {
                showApplicationIconsOnWindowOutlines = true;
                navigationWrapsAround = true;
              };
            }
            { iconTasks = { }; }
            "org.kde.plasma.marginsseparator"
            { systemTray = { }; }
            "org.kde.plasma.showdesktop"
          ];
        }

        {
          location = "top";
          screen = [
            0
          ]; # Use "all" for all monitors
          lengthMode = "fit";
          alignment = "left";
          hiding = "windowsgobelow";
          # https://nix-community.github.io/plasma-manager/options.xhtml#opt-programs.plasma.panels._.widgets
          widgets = [
            {
              digitalClock = {
                time.format = "12h";
                date.position = "besideTime";
              };
            }
          ];
        }
      ];

      input.keyboard = {
        layouts = [
          { layout = "us"; }
          {
            layout = "ara";
            variant = "basic";
          }
        ];
        repeatDelay = 300;
        numlockOnStartup = "on";
      };

      powerdevil.AC = {
        autoSuspend.idleTimeout = 900;
        dimDisplay = {
          enable = true;
          idleTimeout = 600;
        };
        turnOffDisplay = {
          idleTimeout = 900;
          idleTimeoutWhenLocked = 120;
        };
      };

      shortcuts = {
        # An xkb grp:* toggle would also fire on Alt+Shift+Arrow.
        # Component/action names from kwin's src/keyboard_layout.cpp.
        "KDE Keyboard Layout Switcher"."Switch to Next Keyboard Layout" = "Meta+Shift+Space";

        kwin = {
          "Window Maximize" = "Meta+F";
          "MoveMouseToCenter" = "Meta+F6";
          "MoveMouseToFocus" = "Meta+F5";
          "Window to Next Screen" = "Meta+Shift+Right";
          "Window to Previous Screen" = "Meta+Shift+Left";
          "Window One Desktop Down" = "Meta+Ctrl+Shift+Down";
          "Window One Desktop Up" = "Meta+Ctrl+Shift+Up";
          "Window One Desktop to the Left" = "Meta+Ctrl+Shift+Left";
          "Window One Desktop to the Right" = "Meta+Ctrl+Shift+Right";
          "Switch to Next Screen" = "Meta+]";
          "Switch to Previous Screen" = "Meta+[";
        };
      };

      configFile = {
        kwinrc = {
          Plugins = {
            blurEnabled = false;
            desktopchangeosdEnabled = true;
          };
          "Effect-slide".SlideBackground = false;
          Windows = {
            FocusPolicy = "FocusFollowsMouse";
            PerOutputVirtualDesktops = true;
          };
        };

        kdeglobals = {
          KDE.AnimationDurationFactor = 0.5;
          General.accentColorFromWallpaper = true;
          WM = {
            frame = "61,174,233";
            inactiveFrame = "239,240,241";
          };
        };

        /*
          "klassy/klassyrc".WindowOutlineStyle = {
            WindowOutlineCustomColorActive = "61,174,233";
            WindowOutlineCustomColorInactive = "239,240,241";
            WindowOutlineStyleActive = "WindowOutlineAccentColor";
            WindowOutlineThickness = 4.0;
          };
        */

        # Filename-only indexing; skip heavy build/torrent churn directories.
        baloofilerc = {
          "Basic Settings"."Indexing-Enabled" = true;
          General = {
            "only basic indexing" = true;
            "exclude folders[$e]" = "$HOME/Projects,$HOME/Downloads";
          };
        };
      };
    };

    # Rebuild KDE's KSycoca cache on switch so newly installed HM/Flatpak apps appear in
    # Kickoff and KRunner immediately without logging out.
    home.activation.refreshPlasmaMenu = lib.hm.dag.entryAfter [ "installPackages" ] ''
      if [[ -v DBUS_SESSION_BUS_ADDRESS ]]; then
        run ${pkgs.kdePackages.kservice}/bin/kbuildsycoca6 --noincremental || true
      fi
    '';
  };
}

# Compositor-agnostic GUI base: browser, terminal, editor, GTK and browser MIME defaults.
# Personal app picks live in the user profiles (users/<user>/<host>/default.nix).
{
  config,
  lib,
  pkgs,
  ...
}:
{
  options.nixConfig.desktop.common.enable =
    lib.mkEnableOption "compositor-agnostic GUI base (browser, terminal, editor, theming)";

  config = lib.mkIf config.nixConfig.desktop.common.enable {
    programs.firefox = {
      enable = true;
      configPath = "${config.xdg.configHome}/mozilla/firefox";
      nativeMessagingHosts = [
        pkgs.firefoxpwa
      ];
    };

    programs.ghostty = {
      enable = true;
      settings = {
        font-family = "Hack Nerd Font";
        font-size = 12;
      };
    };

    programs.vscode = {
      enable = true;
      # Secret Service API (KWallet serves it). Pinned rather than detected from XDG_CURRENT_DESKTOP,
      # where KDE selects VS Code's separate kwallet backend and stored logins would not carry over.
      argvSettings = {
        password-store = "gnome-libsecret";
        enable-crash-reporter = false;
      };
    };

    # ~/.config/mimeapps.list is now Nix-owned (read-only). Only list types claimed by several apps;
    # a type with a single claimant already resolves on its own. More defaults (merged) in
    # home/desktop/plasma.nix and the user profiles.
    # Find claimants:  grep -l '<mime>' ~/.nix-profile/share/applications/*.desktop
    # Current default: xdg-mime query default <mime>
    # If an app fails to register a handler at runtime, add its line here.
    xdg.mimeApps = {
      enable = true;
      defaultApplications = {
        "x-scheme-handler/http" = "firefox.desktop";
        "x-scheme-handler/https" = "firefox.desktop";
        "text/html" = "firefox.desktop";
      };
    };
    # Plasma and desktop apps atomically rewrite mimeapps.list into a regular file,
    # replacing HM's symlink; force-reclaim it on switch so activation never fails.
    xdg.configFile."mimeapps.list".force = true;

    home.packages = with pkgs; [
      adwaita-icon-theme
      adwaita-fonts
    ];

    # The session bus reads D-Bus service files only at startup or on reload, so services from
    # newly installed packages (xfconf, tumbler, portals) would stay unknown until next login, and
    # xfconfSettings could not reach xfconfd.
    home.activation.reloadDbus = lib.hm.dag.entryBetween [ "xfconfSettings" ] [ "installPackages" ] ''
      if [[ -v DBUS_SESSION_BUS_ADDRESS ]]; then
        run ${pkgs.systemd}/bin/busctl --user call org.freedesktop.DBus /org/freedesktop/DBus \
          org.freedesktop.DBus ReloadConfig
      fi
    '';
  };
}

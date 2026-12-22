# ahmed on asus-laptop (desktops: registry.nix): personal apps, Flatpak, AI CLIs, personal SSH keys.
{ ... }:
{
  config,
  lib,
  pkgs,
  ...
}:
let
  wrappers = import ../../../lib/wrappers.nix { inherit lib; };
in
{
  imports = [
    ./justfile.nix
  ];

  nixConfig = {
    ai.enable = true;
    # Extra TLS root CA (encrypted in ./extra-ca.yaml) for intercepting networks:
    # populates SSL_CERT_FILE, GIT_SSL_CAINFO, NODE_EXTRA_CA_CERTS, etc. for CLI/Electron apps.
    certs = {
      enable = true;
      runtimeCertificateFiles = [ config.sops.secrets.extra_ca.path ];
    };
    flatpak.enable = true;
    # Personal keys (age key: sops.age.keyFile in ../default.nix).
    ssh-keys = {
      sopsFile = ./ssh-keys.yaml;
      files = {
        id_ed25519.key = "ssh_private_key";
        "id_ed25519.pub".key = "ssh_public_key";
        id_rsa.key = "rsa_ssh_private_key";
        "id_rsa.pub".key = "rsa_ssh_public_key";
      };
    };
  };

  programs = {
    antigravity.enable = true;
    foliate.enable = true;
    gh.enable = true;
    mpv.enable = true;
    thunderbird.enable = true;
    vesktop.enable = true;
  };

  sops.secrets.extra_ca = {
    sopsFile = ./extra-ca.yaml;
    key = "ca_cert";
  };

  # Firefox trusts the decrypted extra CA automatically without manual import.
  programs.firefox.policies.Certificates.Install = [ config.sops.secrets.extra_ca.path ];

  # Rebuild ~/.local/state/ca-bundle.pem and sync ~/.pki/nssdb (Edge/Chromium) right after
  # sops-nix decrypts extra_ca at login or on `nh home switch`.
  systemd.user.services.ca-bundle-sync = {
    Unit = {
      Description = "Rebuild user CA bundle and sync NSS DB with extra CA";
      After = [ "sops-nix.service" ];
    };
    Service = {
      Type = "oneshot";
      ExecStart = toString (
        pkgs.writeShellScript "ca-bundle-sync" ''
          set -euo pipefail
          ${lib.getExe config.nixConfig.certs.rebuildPackage}
          ca=${lib.escapeShellArg config.sops.secrets.extra_ca.path}
          if [ -s "$ca" ]; then
            nssdb="$HOME/.pki/nssdb"
            mkdir -p "$nssdb"
            if [ ! -f "$nssdb/cert9.db" ]; then
              ${pkgs.nssTools}/bin/certutil -d "sql:$nssdb" -N --empty-password
            fi
            ${pkgs.nssTools}/bin/certutil -d "sql:$nssdb" -D -n "extra-ca" 2>/dev/null || true
            ${pkgs.nssTools}/bin/certutil -d "sql:$nssdb" -A -t "C,," -n "extra-ca" -i "$ca"
          fi
        ''
      );
    };
    Install.WantedBy = [
      "default.target"
      "sops-nix.service"
    ];
  };

  services.remmina.enable = true;
  # HM's unit has Requires= but no After=graphical-session.target, so it starts in parallel
  # with the compositor, finds no WAYLAND_DISPLAY ("cannot open display") and hits the start limit.
  systemd.user.services.remmina.Unit.After = [ "graphical-session.target" ];

  # BiglyBT under Wayland reports `java BiglyBT Extreme Mod`, so KWin doesn't match it to
  # biglybt.desktop and falls back to the generic Wayland icon in Alt+Tab / taskbar.
  programs.plasma.window-rules = [
    {
      description = "BiglyBT desktop file mapping";
      match.window-class = {
        value = "BiglyBT Extreme Mod";
        type = "substring";
        match-whole = false;
      };
      apply.desktopfile = {
        value = "biglybt";
        apply = "force";
      };
    }
  ];

  xdg.configFile."autostart/vesktop.desktop" = {
    force = true;
    text = ''
      [Desktop Entry]
      Name=Vesktop
      Exec=vesktop %U
      Icon=vesktop
      Type=Application
      X-KDE-autostart-phase=2
    '';
  };

  # Merged with home/desktop/common.nix (browser) and the active desktop module.
  xdg.mimeApps.defaultApplications = {
    "x-scheme-handler/discord" = "vesktop.desktop";
    "x-scheme-handler/slack" = "slack.desktop";
    # Written at runtime by their tools into ~/.local/share/applications
    "x-scheme-handler/jetbrains" = "jetbrainsd.desktop";
    "x-scheme-handler/claude-cli" = "claude-code-url-handler.desktop";
  }
  // lib.genAttrs [
    "image/png"
    "image/jpeg"
    "image/gif"
    "image/webp"
    "image/bmp"
    "image/tiff"
  ] (_: "org.nomacs.ImageLounge.desktop");

  home.packages = with pkgs; [
    (wrappers.mkGSettingsApp {
      inherit pkgs;
      pkg = nomacs;
    })
    ente-auth
    biglybt
    mission-center
    microsoft-edge
    smplayer
    vlc
    haruna
    slack
    (wrappers.mkCleanGtk {
      inherit pkgs;
      pkg = pkgs.libreoffice;
    })
    _7zz-rar
    unrar
    jetbrains-toolbox
    proton-vpn
    github-copilot-app
    # Registers its own browser host (~/.mozilla, Edge, ...) at every start, with its current
    # store path. Don't also list it in programs.firefox.nativeMessagingHosts: the app writes
    # through home-manager's symlink into the read-only store and fails.
    misterdownloadmanager

    # KWin auto-tiling scripts (off until enabled in System Settings → KWin Scripts / Desktop Effects)
    hyprkwin
    tessellate

    # GPU / input diagnostics
    mesa-demos
    vulkan-tools
    libinput
  ];

  services.flatpak.packages = [
    "com.getpostman.Postman"
    "com.github.IsmaelMartinez.teams_for_linux"
    "com.github.tchx84.Flatseal"
  ];
}

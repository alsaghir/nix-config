# KDE Plasma 6 desktop, system side (the session itself: home/desktop/plasma.nix).
#
# Secrets: KWallet, not gnome-keyring. The plasma6 module enables pam_kwallet on `login`, which
# the plasmalogin PAM stack includes, so the wallet unlocks with the login password. KWallet
# also serves org.freedesktop.secrets, so libsecret clients (VS Code, Electron) work unchanged.
#
# Remote desktop (remoteDesktop.enable): headless Wayland RDP via KRdp on TCP 3389.
# Because KRdp shares an active Wayland session (unlike gnome-remote-desktop's system mode),
# this enables auto-login for primaryUser, loads `vkms` for a headless virtual output, and
# runs krdpserver as a user service authenticated with the host's SOPS rdp.yaml secrets
# (rdp_username, rdp_password, rdp_tls_cert, rdp_tls_key).
{
  config,
  lib,
  options,
  pkgs,
  ...
}:
let
  cfg = config.nixConfig.desktop.plasma;
  primaryUser = config.nixConfig.primaryUser;
  rdpSecret = {
    sopsFile = cfg.remoteDesktop.sopsFile;
    owner = primaryUser;
    mode = "0400";
  };
in
{
  options.nixConfig.desktop.plasma = {
    enable = lib.mkEnableOption "the KDE Plasma 6 desktop (with Plasma Login Manager)" // {
      default = lib.elem "plasma" config.nixConfig.desktops;
    };
    remoteDesktop = {
      enable = lib.mkEnableOption "headless Wayland RDP via KRdp (auto-login + vkms)";
      sopsFile = lib.mkOption {
        type = lib.types.path;
        description = "SOPS file with rdp_username, rdp_password, rdp_tls_cert, rdp_tls_key.";
      };
    };
  };

  config = lib.mkIf cfg.enable (
    lib.mkMerge [
      {
        nixConfig.desktop.common.enable = lib.mkDefault true;

        services.desktopManager.plasma6.enable = true;
        services.displayManager.plasma-login-manager.enable = true;

        # Music player (mpv/VLC/Haruna cover media) and Discover (Nix + nix-flatpak manage packages).
        environment.plasma6.excludePackages = [
          pkgs.kdePackages.elisa
          pkgs.kdePackages.discover
          pkgs.kdePackages.konsole
        ];

        # Drops Akonadi, MariaDB, KMail, Kontact, and Merkuro (Thunderbird is used instead).
        programs.kde-pim.enable = false;

        # Unlike the Home Manager service, this also opens KDE Connect's firewall ports.
        programs.kdeconnect.enable = true;

        # Installs Kiri's KWin script and C++ effects into the system QT_PLUGIN_PATH so KWin
        # loads the per-monitor clipping effect; stays off until toggled via `kiri-mode toggle`.
        programs.kiri = {
          enable = true;
          # Workaround: onColumnRemoved never clamps scrollX when closing the rightmost column
          # under LazyScroller ("Scroll only as needed"), leaving empty desktop space on the
          # right until the next scroll/click. Drop once fixed upstream in SeniorMatthew/kiri.
          package = options.programs.kiri.package.default.overrideAttrs (old: {
            postInstall = (old.postInstall or "") + ''
              substituteInPlace "$out/share/kwin/scripts/kiri/contents/code/main.js" \
                --replace-fail \
                  'this.desktop.setScroll(returnTo.scrollX, false);' \
                  'this.desktop.setScroll(returnTo.scrollX, false); } else { this.desktop.setScroll(this.desktop.getScrollX(), false);'
            '';
          });
        };

        # Temporary workaround for NixOS/nixpkgs#126590 (long XDG_DATA_DIRS slowing down Plasma/Qt);
        # drop once fixed upstream. pruneProfiles stays false because HM is standalone (~/.nix-profile).
        environment.laminix = {
          enable = true;
          plasma = "full";
          pruneProfiles = false;
        };
      }
      (lib.mkIf cfg.remoteDesktop.enable {
        # Virtual KMS output so kwin_wayland starts without a physical monitor plugged in.
        boot.kernelModules = [ "vkms" ];

        # KRdp streams an active Wayland session; auto-login starts primaryUser's session on boot.
        services.displayManager.autoLogin = {
          enable = true;
          user = primaryUser;
        };

        environment.systemPackages = [ pkgs.kdePackages.krdp ];
        networking.firewall.allowedTCPPorts = [ 3389 ];

        sops.secrets = {
          rdp_username = rdpSecret;
          rdp_password = rdpSecret;
          rdp_tls_cert = rdpSecret;
          rdp_tls_key = rdpSecret;
        };

        systemd.user.services.krdpserver = {
          description = "KDE Plasma Remote Desktop Server (KRdp)";
          wantedBy = [ "plasma-workspace.target" ];
          after = [ "plasma-workspace.target" ];
          partOf = [ "plasma-workspace.target" ];
          serviceConfig = {
            Restart = "on-failure";
            RestartSec = 5;
          };
          script = ''
            user_file="${config.sops.secrets.rdp_username.path}"
            pass_file="${config.sops.secrets.rdp_password.path}"
            cert_file="${config.sops.secrets.rdp_tls_cert.path}"
            key_file="${config.sops.secrets.rdp_tls_key.path}"

            for f in "$user_file" "$pass_file" "$cert_file" "$key_file"; do
              if [ ! -r "$f" ]; then
                echo "KRdp secret $f missing or unreadable; skipping startup." >&2
                exit 0
              fi
            done

            # Pre-authorize KRdp in xdg-desktop-portal's permission store so
            # xdg-desktop-portal-kde does not block on an interactive headless approval dialog.
            ${pkgs.flatpak}/bin/flatpak permission-set kde-authorized remote-desktop org.kde.krdpserver yes || true
            ${pkgs.flatpak}/bin/flatpak permission-set kde-authorized remote-desktop "" yes || true

            exec ${pkgs.kdePackages.krdp}/bin/krdpserver \
              --port 3389 \
              --certificate "$cert_file" \
              --certificate-key "$key_file" \
              --username "$(cat "$user_file")" \
              --password "$(cat "$pass_file")"
          '';
        };
      })
    ]
  );
}

# DMS greeter (login screen, runs its own niri instance). Enabled by nixConfig.desktop.niri.
{ config, lib, ... }:
{
  options.nixConfig.desktop.dms.enable = lib.mkEnableOption "the DMS greeter (login screen)";

  config = lib.mkIf config.nixConfig.desktop.dms.enable {
    # nixpkgs module (formerly programs.dank-material-shell.greeter from the DMS flake)
    services.displayManager.dux-greeter = {
      enable = true;
      # Copies this user's DMS settings/session/colors at each greetd start, so the login screen
      # matches the desktop (theme, wallpaper, greeterWidgetInstances in the user's DMS settings.json).
      configHome = config.nixConfig.users.${config.nixConfig.primaryUser}.homeDirectory;
      compositor = {
        name = "niri";
        # Greeter config (separate niri instance). DMS display profiles and kanshi don't apply here,
        # so every display stays on at login.
        customConfig = ''
          input {
              keyboard {
                  numlock
              }
          }
          ${import ../../lib/niri-outputs.nix lib config.nixConfig.displays}'';
      };
    };

    security.pam.services.greetd.enableGnomeKeyring = true;

    # The module's preStart runs `chown *`, which skips dotfiles, so a .cache left by an older
    # greeter (different UID) blocks "Extracting embedded UI". Z = recursive chown at every boot.
    systemd.tmpfiles.settings."10-dms-greeter"."/var/lib/dms-greeter".Z = {
      user = "dms-greeter";
      group = "dms-greeter";
    };
  };
}

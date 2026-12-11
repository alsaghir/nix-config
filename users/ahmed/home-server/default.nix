# ahmed on home-server: KDE Plasma over KRdp (desktop apps via home/desktop/common.nix),
# the server's own SSH key (not the laptop's personal keys).
{ ... }:
{ lib, ... }:
{
  nixConfig = {
    # Age key: sops.age.keyFile in ../default.nix.
    ssh-keys = {
      sopsFile = ./ssh-keys.yaml;
      files = {
        id_ed25519.key = "ssh_private_key";
        "id_ed25519.pub".key = "ssh_public_key";
      };
    };
  };

  # Always-on headless server: never lock, dim, sleep, blank the virtual display, or index files.
  programs.plasma = {
    kscreenlocker.autoLock = false;
    configFile.baloofilerc."Basic Settings"."Indexing-Enabled" = lib.mkForce false;
    powerdevil.AC = {
      autoSuspend = {
        action = lib.mkForce "nothing";
        idleTimeout = lib.mkForce null;
      };
      dimDisplay = {
        enable = lib.mkForce false;
        idleTimeout = lib.mkForce null;
      };
      turnOffDisplay = {
        idleTimeout = lib.mkForce "never";
        idleTimeoutWhenLocked = lib.mkForce null;
      };
    };
  };
}

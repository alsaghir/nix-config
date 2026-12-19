# Single source of truth for who and what exists: users, hosts, and who uses which host.
# Read only by lib/default.nix, which builds every flake output from it.
#
# Adding a host:
#   1. an entry under `hosts` below
#   2. hosts/<host>/default.nix              NixOS entry point (omit for Home-Manager-only hosts)
#   3. users/<user>/<host>/default.nix       optional per-host Home Manager profile
{
  users = {
    ahmed = {
      username = "ahmed";
      fullName = "Ahmed";
      homeDirectory = "/home/ahmed";
      shell = "zsh"; # attribute name in pkgs
      extraGroups = [
        "networkmanager"
        "wheel"
        "i2c"
        "video"
        "render"
        "input"
        "docker"
        "libvirtd"
        "kvm"
      ];
      # Public (not secret): the laptop's ~/.ssh/id_ed25519.pub, whose private half is in sops.
      sshAuthorizedKeys = [
        "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIPnRRZqnglLzE+UpigRoVjIIvtNCUHv2EpEA7d97UaoH ahmedalsaghirxyz@gmail.com"
      ];
    };
  };

  hosts = {
    asus-laptop = {
      system = "x86_64-linux";
      primaryUser = "ahmed";
      # Users with an account on this host. Each gets a Home Manager configuration from
      # users/<user> + optional users/<user>/<host>, plus the extra modules listed here.
      userModules = {
        ahmed = [ ];
      };
      # Desktops (lib/desktops.nix): enables their NixOS and Home Manager halves for every user here.
      desktops = [
        "plasma"
      ];
      # Overlays for this host only, on top of the global overlays/default.nix.
      # Applied to both its NixOS and Home Manager package sets.
      extraOverlays = [ ./overlays/github-copilot-app-igpu ];
    };

    # Always-on LAN box: media (Jellyfin), KDE Plasma over KRdp.
    home-server = {
      system = "x86_64-linux";
      primaryUser = "ahmed";
      userModules = {
        ahmed = [ ];
      };
      desktops = [ "plasma" ];
    };
  };
}

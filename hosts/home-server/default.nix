# NixOS entry point for home-server (built because registry.nix lists it and this file exists).
# ASUS P8Z68-V GEN3, i7-2600K, Intel HD 3000, 16 GB. Always-on LAN box: Jellyfin,
# KDE Plasma reachable over KRdp. Installed with nixos-anywhere (README: "Installing a new host").
{ ... }:
{
  imports = [
    ./hardware-configuration.nix
    ./disko.nix
    ./jellyfin.nix
    ./storage.nix
  ];

  nixConfig = {
    # Firmware (BIOS 3603, the last) panics Linux booted via UEFI: initrd is never loaded.
    core.boot.loader = "grub-bios";
    desktop.plasma.remoteDesktop = {
      enable = true;
      sopsFile = ./rdp.yaml;
    };
    services = {
      lan-cache = {
        enable = true;
        peers = [ "asus-laptop.local" ];
      };
      openssh.enable = true;
    };
  };

  # A server never sleeps (PowerDevil / display manager idle timers stay inert).
  systemd.targets = {
    sleep.enable = false;
    suspend.enable = false;
    hibernate.enable = false;
    hybrid-sleep.enable = false;
  };

  zramSwap.enable = true;

  system.stateVersion = "26.11";
}

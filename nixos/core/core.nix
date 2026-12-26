# Baseline of every NixOS host: boot, Nix daemon settings and caches, shell, git.
# Garbage collection is nh's (programs.nh.clean in home/cli.nix).
{ pkgs, ... }:
{
  boot.tmp.cleanOnBoot = true;
  boot.tmp.useTmpfs = true;

  nix.settings = {
    eval-cache = true;
    narinfo-cache-negative-ttl = 0;
    connect-timeout = 2; # was 15; keeps offline LAN substituters from stalling builds
    stalled-download-timeout = 30; # was 300: a dropped request costs 30 s, not 5 min
    download-attempts = 3; # was 5
    http-connections = 10;
    experimental-features = [
      "nix-command"
      "flakes"
    ]; # Use modern CLI + flakes
    auto-optimise-store = true; # Deduplicate store paths
    keep-derivations = true; # Better caching/debugging
    keep-outputs = true;
    # Keep build outputs referenced
    substituters = [
      "https://cache.nixos.org"
      "https://nix-community.cachix.org"
      "https://numtide.cachix.org"
    ];
    trusted-public-keys = [
      "cache.nixos.org-1:6NCHdD59X431o0gWypbMrAURkbJ16ZPMQFGspcDShjY="
      "nix-community.cachix.org-1:mB9FSh9qf2dCimDSUo8Zy7bkq5CX+/rkCWyvRCYg3Fs="
      "numtide.cachix.org-1:2ps1kLBUWjxIneOy1Ik6cQjb41X0iXVXeHigyw8lox0="
    ];
    max-jobs = "auto";
    cores = 0;
  };

  nix.optimise = {
    # Enables the systemd timer for full store optimization.
    automatic = true;
  };

  # Enable zsh system-wide (required if any user’s shell = zsh)
  programs.zsh.enable = true;

  # Every host is managed from a git flake (git+https inputs shell out to git), also before
  # the first home-manager activation.
  programs.git.enable = true;

  environment.shellAliases = {
    rm = "rm -i";
  };

  # Base tools common to all machines (keep minimal and generic)
  environment.systemPackages = with pkgs; [
    pciutils # lspci et al. for hardware inspection; helpful everywhere
    tree # directory viewer
  ];
}

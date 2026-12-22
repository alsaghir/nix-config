# The LAN binary caches: every host in `servers` runs Harmonia and queries the others
# (nixos/services/lan-cache.nix); machines outside it only query them (home/lan-cache.nix).
rec {
  servers = [
    "asus-laptop"
    "home-server"
  ];

  port = 5000;

  # Lower wins: ahead of cache.nixos.org (40) and the B2 cache (60). Harmonia advertises it in
  # nix-cache-info, so URLs carry no ?priority= and match their trusted-substituters entry.
  priority = 10;

  # Seconds before a client without NixOS skips an unreachable server (off, or away from home);
  # NixOS hosts set the same value globally in nixos/core/core.nix.
  connectTimeout = 2;

  # Attempts for non-NixOS clients (Nix's default is 5; NixOS hosts use per-URI ?retry-attempts=1).
  downloadAttempts = 2;

  # Avahi mDNS name (nixos/core/networking.nix).
  url = host: "http://${host}.local:${toString port}";
}

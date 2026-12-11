# Bidirectional LAN Nix binary cache via Harmonia (Rust).
#
# Serves this host's /nix/store over HTTP on the LAN and queries listed `peers` at higher
# priority than cache.nixos.org (40) and the B2 cache (60), saving internet bandwidth for
# paths already present on another LAN host. Paths already signed by cache.nixos.org or B2
# verify with their existing signatures (no extra signing key needed).
#
# `connect-timeout` stays short so builds fall back to cache.nixos.org quickly when a peer
# is powered off or the laptop is away from home.
{
  config,
  lib,
  ...
}:
let
  cfg = config.nixConfig.services.lan-cache;
in
{
  options.nixConfig.services.lan-cache = {
    enable = lib.mkEnableOption "the LAN Nix binary cache (Harmonia)";
    port = lib.mkOption {
      type = lib.types.port;
      default = 5000;
      description = "TCP port Harmonia listens on and peers connect to.";
    };
    priority = lib.mkOption {
      type = lib.types.int;
      default = 10;
      description = "Substituter priority (lower wins; cache.nixos.org is 40).";
    };
    peers = lib.mkOption {
      type = lib.types.listOf lib.types.str;
      default = [ ];
      example = [ "home-server.local" ];
      description = "LAN peer hostnames (e.g. Avahi *.local) to query as binary caches.";
    };
    connectTimeout = lib.mkOption {
      type = lib.types.int;
      default = 3;
      description = "Seconds before Nix skips an unreachable peer and falls back upstream.";
    };
  };

  config = lib.mkIf cfg.enable {
    services.harmonia.cache = {
      enable = true;
      settings = {
        bind = "[::]:${toString cfg.port}";
        inherit (cfg) priority;
      };
    };

    networking.firewall.allowedTCPPorts = [ cfg.port ];

    nix.settings = {
      substituters = map (
        peer: "http://${peer}:${toString cfg.port}?priority=${toString cfg.priority}"
      ) cfg.peers;
      connect-timeout = lib.mkDefault cfg.connectTimeout;
      fallback = lib.mkDefault true;
    };
  };
}

# Bidirectional LAN Nix binary cache via Harmonia (Rust), on every host in lib/lan-cache.nix.
#
# Serves this host's /nix/store over HTTP on the LAN and queries the other servers ahead of
# cache.nixos.org and the B2 cache, saving internet bandwidth for paths already present on
# another LAN host. Paths already signed by cache.nixos.org or B2 verify with their existing
# signatures (no extra signing key needed).
{
  config,
  lib,
  ...
}:
let
  cfg = config.nixConfig.services.lan-cache;
  cache = import ../../lib/lan-cache.nix;
in
{
  options.nixConfig.services.lan-cache.enable =
    lib.mkEnableOption "the LAN Nix binary cache (Harmonia)"
    // {
      default = lib.elem config.networking.hostName cache.servers;
      defaultText = lib.literalExpression "builtins.elem config.networking.hostName (import lib/lan-cache.nix).servers";
    };

  config = lib.mkIf cfg.enable {
    services.harmonia.cache = {
      enable = true;
      settings = {
        bind = "[::]:${toString cache.port}";
        inherit (cache) priority;
      };
    };

    networking.firewall.allowedTCPPorts = [ cache.port ];

    nix.settings = {
      # Single attempt per LAN peer (1 × connect-timeout = 2 s) so an offline host fails fast
      # without dropping retries for internet caches (cache.nixos.org, B2).
      substituters = map (h: "${cache.url h}?retry-attempts=1") (
        lib.remove config.networking.hostName cache.servers
      );
      fallback = true;
    };
  };
}

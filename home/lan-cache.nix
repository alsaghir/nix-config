# The LAN binary caches (lib/lan-cache.nix) for a machine without NixOS, which cannot run
# nixos/services/lan-cache.nix. The Nix daemon only honours substituters it trusts, so the
# machine's root-owned nix.conf needs, once, `trusted-substituters = <the same URLs>`.
{
  config,
  lib,
  pkgs,
  ...
}:
let
  cache = import ../lib/lan-cache.nix;
in
{
  options.nixConfig.lan-cache.enable = lib.mkEnableOption "querying the LAN binary caches";

  config = lib.mkIf config.nixConfig.lan-cache.enable {
    # Only validates the generated nix.conf; nothing is installed.
    nix.package = lib.mkDefault pkgs.nix;

    nix.settings = {
      extra-substituters = map cache.url cache.servers;
      connect-timeout = cache.connectTimeout;
      download-attempts = cache.downloadAttempts;
      fallback = true;
    };
  };
}

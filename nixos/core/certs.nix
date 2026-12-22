# Extra TLS roots for nix-daemon, so substituters and fetches work behind a TLS-intercepting
# network. The daemon reads a bundle under /run (the public roots plus the files below) that
# activation rewrites on every boot and switch, after sops-nix has installed its secrets.
# User-level TLS trust is home/certs.nix.
{
  config,
  lib,
  pkgs,
  ...
}:
let
  cfg = config.nixConfig.core.certs;
  bundlePath = "/run/nix-daemon/ca-bundle.crt";

  rebuild = import ../../lib/ca-bundle.nix { inherit pkgs lib; } {
    name = "nix-daemon-ca-bundle";
    inherit bundlePath;
    inherit (cfg) runtimeCertificateFiles;
  };
in
{
  options.nixConfig.core.certs.runtimeCertificateFiles = lib.mkOption {
    type = lib.types.listOf lib.types.str;
    default = [ ];
    example = [ "/run/secrets/extra_ca" ];
    description = "Absolute paths of PEM files outside the store that nix-daemon trusts when present.";
  };

  config = lib.mkIf (cfg.runtimeCertificateFiles != [ ]) {
    system.activationScripts.nixDaemonCaBundle = {
      deps = lib.optional (config.system.activationScripts ? setupSecrets) "setupSecrets";
      # On failure the daemon keeps the public roots rather than a missing file that fails all TLS.
      text = ''
        ${lib.getExe rebuild} || {
          mkdir -p ${dirOf bundlePath}
          ln -sfn ${pkgs.cacert}/etc/ssl/certs/ca-bundle.crt ${bundlePath}
        }
      '';
    };

    nix.settings.ssl-cert-file = bundlePath;
  };
}

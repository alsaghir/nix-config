# TLS trust for interactive tools behind a TLS-intercepting network or for local CAs.
#
# The bundle is layered: an immutable Nix-built base (nixpkgs' public roots plus
# `extraCertificateFiles`) and, on top, `runtimeCertificateFiles`: mutable PEM files outside
# the store (e.g. a CA a local cluster generates at install time). Every TLS variable
# points at the derived file, rewritten whole on activation and by `ca-bundle-rebuild`
# (run it after changing a runtime file), so it always exists and is never half-written.
#
# Nix build sandboxes use nixpkgs' `cacert`, not this bundle; for fetchers use the
# flake's `lib.mkFetcherCaOverlay`.
{
  config,
  lib,
  pkgs,
  ...
}:
let
  cfg = config.nixConfig.certs;

  # Chromium-based browsers ignore the PEM bundle and read only this NSS database.
  nssImport = ''
    nssdb="$HOME/.pki/nssdb"
    mkdir -p "$nssdb"
    if [ ! -f "$nssdb/cert9.db" ]; then
      certutil -d "sql:$nssdb" -N --empty-password
    fi
    for f in ${lib.escapeShellArgs (map (f: "${f}") cfg.extraCertificateFiles)} "''${runtime[@]}"; do
      nick="nix-config $(basename "$f")"
      certutil -d "sql:$nssdb" -D -n "$nick" 2>/dev/null || true
      if [ -s "$f" ]; then certutil -d "sql:$nssdb" -A -t "C,," -n "$nick" -i "$f"; fi
    done
  '';

  rebuild = import ../lib/ca-bundle.nix { inherit pkgs lib; } {
    name = "ca-bundle-rebuild";
    inherit (cfg) bundlePath extraCertificateFiles runtimeCertificateFiles;
    postBuild = lib.optionalString cfg.nssDatabase nssImport;
    runtimeInputs = lib.optional cfg.nssDatabase pkgs.nssTools;
  };
in
{
  options.nixConfig.certs = {
    enable = lib.mkEnableOption "a user CA bundle behind SSL_CERT_FILE and the other TLS variables";

    extraCertificateFiles = lib.mkOption {
      type = lib.types.listOf lib.types.path;
      default = [ ];
      description = "PEM files added to the base bundle at build time.";
    };

    runtimeCertificateFiles = lib.mkOption {
      type = lib.types.listOf lib.types.str;
      default = [ ];
      example = [ "/home/alice/.config/cluster/ca.pem" ];
      description = "Absolute paths of mutable PEM files appended by `ca-bundle-rebuild` when present.";
    };

    bundlePath = lib.mkOption {
      type = lib.types.str;
      default = "${config.xdg.stateHome}/ca-bundle.pem";
      defaultText = lib.literalExpression ''"''${config.xdg.stateHome}/ca-bundle.pem"'';
      description = "The derived bundle every TLS variable points at.";
    };

    nssDatabase = lib.mkEnableOption "importing the extra and runtime certificates (one per file) into ~/.pki/nssdb, which Chromium-based browsers read";

    rebuildPackage = lib.mkOption {
      type = lib.types.package;
      readOnly = true;
      default = rebuild;
      description = "`ca-bundle-rebuild`, for scripts that update a runtime certificate file.";
    };
  };

  config = lib.mkIf cfg.enable {
    home.packages = [ rebuild ];

    home.sessionVariables = lib.genAttrs [
      "SSL_CERT_FILE"
      "NIX_SSL_CERT_FILE"
      "CURL_CA_BUNDLE"
      "GIT_SSL_CAINFO"
      "REQUESTS_CA_BUNDLE"
      "NODE_EXTRA_CA_CERTS"
    ] (_: cfg.bundlePath);

    # After sops-nix and reloadSystemd (when imported): reloadSystemd restarts a newly
    # added or updated sops-nix.service, so runtime files that are sops secrets are current
    # before the bundle reads them.
    home.activation.caBundle =
      lib.hm.dag.entryAfter
        [
          "writeBoundary"
          "sops-nix"
          "reloadSystemd"
        ]
        ''
          run ${lib.getExe rebuild}
        '';
  };
}

# Writer of a CA bundle: nixpkgs' public roots plus build-time PEM files (copied into the
# store) plus runtime PEM files outside the store (appended when present, e.g. sops secrets).
# The bundle is rewritten whole and swapped in atomically, so readers never see a partial file.
# Used by home/certs.nix (the user's TLS variables) and nixos/core/certs.nix (nix-daemon).
{ pkgs, lib }:
{
  name,
  bundlePath,
  extraCertificateFiles ? [ ],
  runtimeCertificateFiles ? [ ],
  # Shell run after the swap, with "$bundle" and the "${runtime[@]}" array in scope.
  postBuild ? "",
  runtimeInputs ? [ ],
}:
let
  # Interpolated, not toString'ed, so the PEM files are copied into the store.
  base = pkgs.runCommand "ca-bundle.crt" { } ''
    cat ${pkgs.cacert}/etc/ssl/certs/ca-bundle.crt ${
      lib.concatMapStringsSep " " (f: "${f}") extraCertificateFiles
    } > $out
  '';
in
pkgs.writeShellApplication {
  inherit name;
  runtimeInputs = [ pkgs.coreutils ] ++ runtimeInputs;
  text = ''
    bundle=${lib.escapeShellArg bundlePath}
    runtime=(${lib.escapeShellArgs runtimeCertificateFiles})
    mkdir -p "$(dirname "$bundle")"
    tmp="$(mktemp "$bundle.XXXXXX")"
    cat ${base} > "$tmp"
    for f in "''${runtime[@]}"; do
      if [ -s "$f" ]; then
        printf '\n' >> "$tmp"
        cat "$f" >> "$tmp"
      fi
    done
    chmod 0644 "$tmp"
    mv -f "$tmp" "$bundle"
    ${postBuild}
  '';
}

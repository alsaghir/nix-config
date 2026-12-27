# The CI pipeline as one command, so it runs the same on GitHub Actions
# (.github/workflows/build.yml) and on any machine with this repo (e.g. during a GitHub
# outage). Run from the repository:
#
#   nix run .#ci                    check + build every host and user@host (nothing uploaded)
#   nix run .#ci -- --push          ... then upload to the binary cache
#   nix run .#ci -- --push --prune  ... then delete cached builds this revision doesn't use
#   nix run .#ci -- --update-lock   update flake.lock and pkgs/*, check, build, upload, then
#                                   push to main (the weekly job)
#
# First, `public-terms` (ci/public-terms.nix) checks the tree against the private denylist.
# Uploads decrypt .github/secrets.yaml with sops (locally: your age key
# ~/.config/sops/age/keys.txt; CI: SOPS_AGE_KEY). The private ai-rules input needs git+https
# access (locally: the git credential helper of home/git.nix; CI: a read-only token).
#
# Upload filter: closure paths that are neither content-addressed (sources and other
# fixed-output downloads; hosts substitute the built package instead), nor tiny (< 64 KiB,
# built locally in milliseconds), nor on an upstream cache, minus `vendorPackages`.
# Re-running resumes: paths already in the bucket are skipped.
#
# --prune deletes for good, judging only by the revision it runs on, so CI passes it on main
# only. Anything uploaded in the last 7 days stays, for hosts that haven't updated yet, except
# `vendorPackages`, which go at once.
{
  lib,
  stdenv,
  writeShellApplication,
  coreutils,
  curl,
  findutils,
  git,
  gnugrep,
  gnused,
  jq,
  nix-update,
  rclone,
  sops,
}:
let
  cache = import ../lib/binary-cache.nix;

  upstreamCaches = lib.attrNames (import ../lib/upstream-caches.nix);

  # Vendor binaries nixpkgs only unpacks: large to store, quick for a host to build from the
  # vendor's download. One missing here is cached like any other path.
  vendorPackages = [
    "antigravity-cli"
    "antigravity-ide"
    "claude-code"
    "cloudflare-warp"
    "copilot-language-server"
    "github-copilot-app"
    "github-copilot-cli"
    "jetbrains-toolbox"
    "microsoft-edge"
    "nvidia-x11"
    "slack"
    "vscode"
  ];
  vendorPattern = "/nix/store/[a-z0-9]{32}-(${lib.concatStringsSep "|" vendorPackages})-[0-9]";
in
writeShellApplication {
  name = "ci";
  # nix is the caller's (installed Nix), not pinned here; git uses the caller's credentials.
  runtimeInputs = [
    coreutils
    curl
    findutils
    git
    gnugrep
    gnused
    jq
    nix-update
    rclone
    sops
  ];
  text = ''
    usage() {
      echo "usage: nix run .#ci [-- [--push | --update-lock] [--prune]]  (see ci/default.nix)"
    }

    push=false
    update_lock=false
    prune=false
    for arg in "$@"; do
      case "$arg" in
        --push) push=true ;;
        --update-lock) update_lock=true push=true ;;
        --prune) prune=true push=true ;;
        -h | --help) usage; exit 0 ;;
        *) usage >&2; exit 2 ;;
      esac
    done

    cd "$(git rev-parse --show-toplevel)"

    if $update_lock; then
      # The update commits must hold only the updates, and the build must match them.
      if [ -n "$(git status --porcelain)" ]; then
        echo "ci: working tree is not clean" >&2
        exit 1
      fi
      nix flake update --commit-lock-file
      for pkg in $(nix eval --json ".#packages.${stdenv.hostPlatform.system}" --apply builtins.attrNames | jq -r '.[]'); do
        # --build: a release that doesn't compile is skipped too, and can't hold back the lock.
        if ! nix-update --flake --build --commit "$pkg"; then
          echo "::warning::ci: could not update $pkg, keeping its current version"
          git reset --quiet --hard
        fi
      done
    fi

    nix run .#public-terms
    nix flake check

    # Every registry host and user@host; nothing to edit here when one is added.
    targets=()
    for host in $(nix eval --json .#nixosConfigurations --apply builtins.attrNames | jq -r '.[]'); do
      targets+=(".#nixosConfigurations.$host.config.system.build.toplevel")
    done
    for home in $(nix eval --json .#homeConfigurations --apply builtins.attrNames | jq -r '.[]'); do
      targets+=(".#homeConfigurations.\"$home\".activationPackage")
    done
    outputs=$(nix build --no-link --print-out-paths "''${targets[@]}")

    $push || exit 0

    # Command substitutions (not <(...)) so a failing command aborts the script.
    closure=$(xargs nix path-info --recursive --json --json-format 1 <<<"$outputs")
    # Tiny paths are generated files (.desktop, etc, wrappers): building one is quicker than
    # looking it up and downloading it.
    mapfile -t candidates < <(jq -r 'to_entries[] | select(.value.ca == null and .value.narSize >= 65536) | .key' <<<"$closure")
    # One narinfo lookup per path against every upstream cache, 32 in parallel (`nix path-info
    # --store` asks one at a time); 200 on any = skip, 404 on all = upload, anything else aborts.
    # shellcheck disable=SC2016 # $1 etc. belong to the inner sh
    missing=$(printf '%s\n' "''${candidates[@]}" | xargs -P 32 -n 1 sh -c '
      hash=$(basename "$1" | cut -d- -f1)
      for base in ${lib.concatStringsSep " " upstreamCaches}; do
        code=$(curl -s -o /dev/null -w "%{http_code}" --retry 3 "$base/$hash.narinfo")
        case "$code" in
          200) exit 0 ;;
          404) ;;
          *) echo "ci: $base answered $code for $1" >&2; exit 255 ;;
        esac
      done
      echo "$1"' _)
    mapfile -t wanted < <(sort <<<"$missing" | sed '/^$/d' | grep -vE '^${vendorPattern}' || true)
    upload=("''${wanted[@]}")
    echo "ci: caching ''${#wanted[@]} of ''${#candidates[@]} closure paths (the rest are on upstream caches or vendor binaries)"

    if [ "''${#upload[@]}" -gt 0 ] || $prune; then
      secrets=$(sops decrypt --output-type json .github/secrets.yaml)
      work=$(umask 077 && mktemp -d)
      trap 'rm -rf "$work"' EXIT
      jq -j .cache_signing_key <<<"$secrets" >"$work/key"
      AWS_ACCESS_KEY_ID=$(jq -r .b2_key_id <<<"$secrets")
      AWS_SECRET_ACCESS_KEY=$(jq -r .b2_application_key <<<"$secrets")
      export AWS_ACCESS_KEY_ID AWS_SECRET_ACCESS_KEY
      export RCLONE_CONFIG_B2_TYPE=s3 RCLONE_CONFIG_B2_PROVIDER=Other \
        RCLONE_CONFIG_B2_ENV_AUTH=true RCLONE_CONFIG_B2_NO_CHECK_BUCKET=true \
        RCLONE_CONFIG_B2_ENDPOINT=${cache.endpoint} RCLONE_CONFIG_B2_REGION=${cache.region}
      bucket=b2:${cache.bucket}
    fi

    if [ "''${#upload[@]}" -gt 0 ]; then
      # Resume: drop paths whose narinfo is already in the bucket.
      have=$(rclone lsf --files-only --include '*.narinfo' "$bucket")
      mapfile -t upload < <(printf '%s\n' "''${upload[@]}" |
        grep -v -F -f <(sed -n 's|^\(.*\)\.narinfo$|/nix/store/\1-|p' <<<"$have") || true)
      echo "ci: ''${#upload[@]} of them are not in the bucket yet"
    fi

    if [ "''${#upload[@]}" -gt 0 ]; then
      # A binary cache only accepts a path whose references it already holds, but the
      # references here mostly live on upstream caches (hosts fetch them from there). So
      # sign into a local cache seeded with stub narinfos for every other closure path,
      # then upload only the real files.
      mkdir "$work/cache"
      # shellcheck disable=SC2016 # $ARGS is jq's
      jq -r '
        ($ARGS.positional | map({(.): true}) | add) as $up
        | to_entries[] | select($up[.key] | not)
        | [(.key | ltrimstr("/nix/store/") | .[0:32]), .key, .value.narHash, .value.narSize]
        | @tsv' --args "''${upload[@]}" <<<"$closure" |
        while IFS=$'\t' read -r hash path narHash narSize; do
          printf 'StorePath: %s\nURL: stub\nNarHash: %s\nNarSize: %s\n' \
            "$path" "$narHash" "$narSize" >"$work/cache/$hash.narinfo"
        done
      nix copy --no-recursive \
        --to "file://$work/cache?compression=zstd&compression-level=9&secret-key=$work/key" "''${upload[@]}"

      # NARs before narinfos, so the bucket never advertises a missing NAR. Few parallel
      # transfers: B2 answers bursts with 503 SlowDown.
      rclone copy --ignore-existing --transfers 4 "$work/cache/nar" "$bucket/nar"
      { echo nix-cache-info; for p in "''${upload[@]}"; do
        echo "$(basename "$p" | cut -c1-32).narinfo"; done; } >"$work/files"
      rclone copy --ignore-existing --transfers 4 --files-from "$work/files" \
        "$work/cache" "$bucket"
    fi

    if $update_lock; then
      git push origin HEAD:main
    fi

    if $prune; then
      if [ "''${#wanted[@]}" -eq 0 ]; then
        echo "ci: no path to keep, refusing to empty the cache" >&2
        exit 1
      fi
      # B2's own API: a delete through its S3 API only hides the file, which still uses storage.
      export RCLONE_CONFIG_B2PRUNE_TYPE=b2 RCLONE_CONFIG_B2PRUNE_HARD_DELETE=true \
        RCLONE_CONFIG_B2PRUNE_ACCOUNT="$AWS_ACCESS_KEY_ID" \
        RCLONE_CONFIG_B2PRUNE_KEY="$AWS_SECRET_ACCESS_KEY"
      prune_bucket=b2prune:${cache.bucket}

      # Vendor packages are recognised by the store path inside each narinfo, which also finds
      # versions this revision no longer has.
      mkdir "$work/narinfos"
      rclone copy --include '/*.narinfo' "$prune_bucket" "$work/narinfos"
      (cd "$work/narinfos" && grep -rlE '^StorePath: ${vendorPattern}' . || true) |
        sed 's|^\./||' >"$work/vendor-narinfos"

      # Narinfos before NARs, so the bucket never advertises a missing NAR.
      if [ -s "$work/vendor-narinfos" ]; then
        rclone delete -v --files-from "$work/vendor-narinfos" "$prune_bucket"
      fi
      { for p in "''${wanted[@]}"; do
        echo "- /$(basename "$p" | cut -c1-32).narinfo"; done
        printf '%s\n' '+ /*.narinfo' '- *'; } >"$work/prune-narinfos"
      rclone delete -v --min-age 7d --filter-from "$work/prune-narinfos" "$prune_bucket"

      # Paths can share a NAR: keep every one a remaining narinfo names.
      nar_urls() { (cd "$work/narinfos" && xargs -r sed -n 's|^URL: ||p') | sort -u; }
      rclone lsf --files-only --include '/*.narinfo' "$prune_bucket" >"$work/kept-narinfos"
      nar_urls <"$work/kept-narinfos" >"$work/kept-nars"
      nar_urls <"$work/vendor-narinfos" | comm -23 - "$work/kept-nars" >"$work/vendor-nars"
      if [ -s "$work/vendor-nars" ]; then
        rclone delete -v --files-from "$work/vendor-nars" "$prune_bucket"
      fi
      { sed 's|^|- /|' "$work/kept-nars"; printf '%s\n' '+ /nar/**' '- *'; } >"$work/prune-nars"
      rclone delete -v --min-age 7d --filter-from "$work/prune-nars" "$prune_bucket"
      rclone size "$prune_bucket"
    fi
  '';
}

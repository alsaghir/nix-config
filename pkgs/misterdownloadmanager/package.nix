# Written to nixpkgs conventions so it can move as is to
# pkgs/by-name/mi/misterdownloadmanager/package.nix; overlays/pkgs.nix loads it until then.
{
  lib,
  stdenv,
  rustPlatform,
  fetchFromGitHub,
  copyDesktopItems,
  makeBinaryWrapper,
  makeDesktopItem,
  cmake,
  gitMinimal,
  perl,
  pkg-config,
  aws-lc,
  cacert,
  dejavu_fonts,
  fontconfig,
  glib,
  gtk3,
  makeFontsConf,
  nix-update-script,
  libayatana-appindicator,
  libGL,
  libx11,
  libxcursor,
  libxi,
  libxkbcommon,
  libxrandr,
  vulkan-loader,
  versionCheckHook,
  wayland,
  xdg-utils,
}:
let
  # Upstream's Linux release builds these crates (tools/installer/build-linux.sh), not the
  # whole workspace (lab servers, dev tools).
  cargoPackages = [
    "mdm-app"
    "mdm-cli"
    "mdm-mcp"
    "mdm-nmhost"
  ];
  cargoPackageFlags = lib.concatMap (p: [
    "-p"
    p
  ]) cargoPackages;
in
rustPlatform.buildRustPackage (finalAttrs: {
  pname = "misterdownloadmanager";
  version = "0.6.1";

  src = fetchFromGitHub {
    # Version in the name changes the store path on every bump, so a stale hash fails instead of reusing the old source
    name = "${finalAttrs.pname}-${finalAttrs.version}-source";
    owner = "anefzaoui";
    repo = "misterdownloadmanager";
    tag = "v${finalAttrs.version}";
    hash = "sha256-Gkg4uNnQ7q0V7jtV/kG6fTowvBcS9koZmLYXpM/1bWM=";
  };

  cargoHash = "sha256-uCIObl5ltonpX69V8GBNVTvsjrUmgE9zC60ThvEz3gw=";

  cargoBuildFlags = cargoPackageFlags;
  cargoTestFlags = cargoPackageFlags;

  patches = [
    # Browser manifests and the login autostart entry record the program's own path. Record the
    # profile's link instead: a store path keeps an old version in use after an upgrade, then
    # breaks once it is garbage-collected.
    ./profile-paths.patch
  ];

  postPatch = ''
    substituteInPlace crates/ipc/src/lib.rs --replace-fail '@storeDir@' '${builtins.storeDir}'
    # Font lookup runs fc-match from PATH, which NixOS doesn't guarantee; without it the app
    # loses its symbol and non-Latin fonts.
    substituteInPlace crates/app/src/theme.rs \
      --replace-fail 'Command::new("fc-match")' 'Command::new("${lib.getExe' fontconfig "fc-match"}")'
    # The self-updater treats a binary no package manager claims as the .tar.gz release and
    # replaces it in place, which the read-only store refuses; leave updates to Nix, as for
    # /usr/bin.
    substituteInPlace crates/tools/src/update.rs \
      --replace-fail '|| exe.parent() == Some(Path::new("/usr/bin"))' \
                     '|| exe.parent() == Some(Path::new("/usr/bin")) || exe.starts_with("${builtins.storeDir}")'
    # Test-only: the Nix sandbox's /bin/sh is busybox (multi-call), which refuses to run
    # when copied under the helper's name; bash (stdenv.shell) runs under any argv[0].
    substituteInPlace crates/app/src/unix.rs \
      --replace-fail 'std::fs::read("/bin/sh")' 'std::fs::read("${stdenv.shell}")'
  '';

  strictDeps = true;

  nativeBuildInputs = [
    copyDesktopItems
    makeBinaryWrapper
    pkg-config
    # aws-lc-sys and btls-sys generate bindings via libclang.
    rustPlatform.bindgenHook
    # btls-sys (added in 0.6.x via wreq) builds its bundled BoringSSL with CMake/Perl
    # and runs `git init` on the checkout.
    cmake
    gitMinimal
    perl
  ];

  buildInputs = [
    # rustls' crypto; nixpkgs' cargo hook sets AWS_LC_SYS_USE_SYSTEM=1 instead of the vendored copy.
    aws-lc
    # rfd (file dialogs) and tray-icon link GTK.
    gtk3
  ];

  # The glyph test checks the UI marks against the fonts fontconfig finds; DejaVu Sans has
  # them all. Languages whose script font is absent are skipped by the test itself.
  # The build sandbox has no system CA store (reqwest tests load SSL_CERT_FILE), and sets
  # TMP/TEMP/TMPDIR=/build, which makes nmhost treat the build tree under /build as a
  # temporary folder and refuse to register; point temp vars at a sibling directory instead.
  preCheck = ''
    export FONTCONFIG_FILE=${makeFontsConf { fontDirectories = [ dejavu_fonts ]; }}
    export SSL_CERT_FILE=${cacert}/etc/ssl/certs/ca-bundle.crt
    tmp=$(mktemp -d)
    export TMPDIR="$tmp" TMP="$tmp" TEMP="$tmp" XDG_CACHE_HOME="$tmp"
  '';

  desktopItems = [
    (makeDesktopItem {
      name = "misterdownloadmanager";
      desktopName = "Mister Download Manager";
      comment = finalAttrs.meta.description;
      exec = "misterdownloadmanager %U";
      icon = "misterdownloadmanager";
      startupWMClass = "misterdownloadmanager";
      categories = [
        "Network"
        "FileTransfer"
      ];
      mimeTypes = [
        "x-scheme-handler/magnet"
        "application/x-bittorrent"
      ];
      keywords = [
        "mdm"
        "download manager"
      ];
    })
  ];

  # Browser extension bridge: upstream's generator writes system-wide manifests naming
  # /usr/bin/misterdownloadmanager-nmhost; point them at this package. Firefox (and
  # programs.firefox.nativeMessagingHosts) reads lib/mozilla/native-messaging-hosts.
  postInstall = ''
    for size in 16 24 32 48 64 128 256; do
      install -Dm644 "crates/app/assets/icons/app/mdm-$size.png" \
        "$out/share/icons/hicolor/''${size}x''${size}/apps/misterdownloadmanager.png"
    done
    # Monochrome tray icon (unix.rs TRAY_SYMBOLIC), drawn in the panel's colour on KDE/GNOME.
    install -Dm644 "crates/app/assets/icons/app/mdm-symbolic.svg" \
      "$out/share/icons/hicolor/scalable/apps/misterdownloadmanager-symbolic.svg"

    hosts=$(mktemp -d)
    "$out/bin/misterdownloadmanager-nmhost" --package-manifests "$hosts"
    # Not `find -exec`: substituteInPlace is a shell function, and find ignores that it can't run it.
    readarray -d "" manifests < <(find "$hosts" -name '*.json' -print0)
    substituteInPlace "''${manifests[@]}" \
      --replace-fail /usr/bin/misterdownloadmanager-nmhost "$out/bin/misterdownloadmanager-nmhost"
    mkdir -p "$out/lib"
    cp -r "$hosts/usr/lib/mozilla" "$out/lib/"
    if [ -d "$hosts/etc" ]; then cp -r "$hosts/etc" "$out/"; fi
  '';

  # winit, glow/wgpu and the tray load these with dlopen, so the linker never records them.
  # Wrap PATH (not LD_LIBRARY_PATH) for desktop helpers invoked by crates/app/src/unix.rs
  # (gdbus, gsettings, gio, xdg-settings, xdg-mime).
  postFixup = ''
    patchelf --add-rpath ${
      lib.makeLibraryPath [
        libayatana-appindicator
        libGL
        libx11
        libxcursor
        libxi
        libxkbcommon
        libxrandr
        vulkan-loader
        wayland
      ]
    } "$out/bin/misterdownloadmanager"
    wrapProgram "$out/bin/misterdownloadmanager" \
      --suffix PATH : ${
        lib.makeBinPath [
          glib
          xdg-utils
        ]
      }
  '';

  nativeInstallCheckInputs = [ versionCheckHook ];
  # mainProgram is the GUI; the CLI prints the same version without a display.
  versionCheckProgram = "${placeholder "out"}/bin/misterdownloadmanager-cli";
  doInstallCheck = true;
  postInstallCheck = ''
    if grep -rF /usr/bin "$out/lib/mozilla" "$out/etc"; then
      echo "browser manifests still name /usr/bin" >&2
      exit 1
    fi

    # Registering from a profile must record the profile's link, not the store path.
    user=$(mktemp -d)
    mkdir -p "$user/home/.mozilla/firefox" "$user/profile"
    ln -s "$out" "$user/profile/current"
    HOME="$user/home" XDG_CONFIG_HOME="$user/home/.config" PATH="$user/profile/current/bin:$PATH" \
      "$out/bin/misterdownloadmanager-nmhost" --register
    grep -F "\"$user/profile/current/bin/misterdownloadmanager-nmhost\"" \
      "$user/home/.mozilla/native-messaging-hosts/com.misterdownloadmanager.host.json"
  '';

  passthru.updateScript = nix-update-script { };

  meta = {
    description = "Download manager with torrent support and browser integration";
    homepage = "https://github.com/anefzaoui/misterdownloadmanager";
    changelog = "https://github.com/anefzaoui/misterdownloadmanager/releases/tag/v${finalAttrs.version}";
    license = with lib.licenses; [
      gpl3Plus
      # crates/geo/data: DB-IP's IP to Country Lite database, and the flag icons.
      cc-by-40
      mit
    ];
    mainProgram = "misterdownloadmanager";
    platforms = lib.platforms.linux;
    maintainers = [ ];
  };
})

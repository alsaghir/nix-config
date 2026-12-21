# COSMIC-inspired automatic tiling KWin script for KDE Plasma 6.
# Auto-exposed as pkgs.tessellate via overlays/pkgs.nix (packagesFromDirectoryRecursive).
{
  lib,
  stdenvNoCC,
  fetchurl,
  unzip,
}:
stdenvNoCC.mkDerivation (finalAttrs: {
  pname = "tessellate";
  version = "1.1.1";

  src = fetchurl {
    name = "tessellate-${finalAttrs.version}.kwinscript";
    url = "https://github.com/AndyEveritt/tessellate/releases/download/v${finalAttrs.version}/tessellate.kwinscript";
    hash = "sha256-KNfTohmOCIIZEeSBieM9e1kq8ns0NMpHJTMWW6KDsYQ=";
  };

  dontUnpack = true;
  nativeBuildInputs = [ unzip ];

  installPhase = ''
    runHook preInstall
    mkdir -p "$out/share/kwin/scripts/tessellate"
    unzip -q "$src" -d "$out/share/kwin/scripts/tessellate"
    runHook postInstall
  '';

  meta = {
    description = "COSMIC-inspired automatic tiling KWin script for KDE Plasma 6";
    homepage = "https://github.com/AndyEveritt/tessellate";
    changelog = "https://github.com/AndyEveritt/tessellate/releases/tag/v${finalAttrs.version}";
    license = lib.licenses.gpl2Plus;
    platforms = lib.platforms.linux;
  };
})

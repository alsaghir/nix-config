# Hyprland-style automatic tiling KWin script and companion animation effect for KDE Plasma 6.
# Auto-exposed as pkgs.hyprkwin via overlays/pkgs.nix (packagesFromDirectoryRecursive).
{
  lib,
  stdenvNoCC,
  fetchFromGitHub,
}:
stdenvNoCC.mkDerivation (finalAttrs: {
  pname = "hyprkwin";
  version = "1.2.0";

  src = fetchFromGitHub {
    name = "${finalAttrs.pname}-${finalAttrs.version}-source";
    owner = "DGBooth";
    repo = "HyprKwin";
    tag = "v${finalAttrs.version}";
    hash = "sha256-I64kgP2zy6Ddx6xVnTo+eyde5FRt4F0vv7JiRqFg5c0=";
  };

  dontBuild = true;

  installPhase = ''
    runHook preInstall
    mkdir -p "$out/share/kwin/scripts/hyprkwin" "$out/share/kwin/effects/hyprkwinanimations"
    cp -r package/. "$out/share/kwin/scripts/hyprkwin/"
    cp -r package-effect/. "$out/share/kwin/effects/hyprkwinanimations/"
    runHook postInstall
  '';

  meta = {
    description = "Hyprland-style automatic tiling KWin script and animation effect for KDE Plasma 6";
    homepage = "https://github.com/DGBooth/HyprKwin";
    changelog = "https://github.com/DGBooth/HyprKwin/releases/tag/v${finalAttrs.version}";
    license = lib.licenses.gpl3Plus;
    platforms = lib.platforms.linux;
  };
})

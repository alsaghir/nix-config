# Public binary caches (URL -> signing key): read by every host (nixos/core/core.nix) and by
# CI (.github/workflows/build.yml); ci/default.nix uploads nothing they already hold.
{
  "https://cache.nixos.org" = "cache.nixos.org-1:6NCHdD59X431o0gWypbMrAURkbJ16ZPMQFGspcDShjY=";
  "https://nix-community.cachix.org" =
    "nix-community.cachix.org-1:mB9FSh9qf2dCimDSUo8Zy7bkq5CX+/rkCWyvRCYg3Fs=";
  "https://numtide.cachix.org" = "numtide.cachix.org-1:2ps1kLBUWjxIneOy1Ik6cQjb41X0iXVXeHigyw8lox0=";
}

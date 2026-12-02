{
  config,
  lib,
  pkgs,
  ...
}:

let
  ai = pkgs.appimageTools.defaultFhsEnvArgs;
  sr = pkgs.steam-run.args;
in
{
  options.nixConfig.services.nix-ld.enable =
    lib.mkEnableOption "nix-ld with AppImage/Steam runtime libraries, for unpatched binaries";

  config = lib.mkIf config.nixConfig.services.nix-ld.enable {
    # See also why we need this
    # https://github.com/NixOS/nixpkgs/issues/240444#issuecomment-1988645885
    programs.nix-ld.enable = true;

    # The libraries AppImages and Steam-runtime binaries link against (their FHS envs' multiPkgs).
    # A binary failing with a missing .so: `ldd <binary> | grep "not found"`, add its package below.
    programs.nix-ld.libraries =
      (ai.multiPkgs pkgs)
      ++ (sr.multiPkgs pkgs)
      ++ [
        pkgs.libsecret
        pkgs.nspr
      ];
  };
}

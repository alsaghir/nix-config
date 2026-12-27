# Toolchains come from project devshells; only machine-wide cargo settings live here.
{
  config,
  lib,
  pkgs,
  ...
}:
{
  options.nixConfig.rust.enable = lib.mkEnableOption "shared Rust compilation cache (sccache)";

  config = lib.mkIf config.nixConfig.rust.enable {
    home.packages = [ pkgs.sccache ];

    # Incremental stays on: sccache skips workspace crates and caches the dependencies.
    home.file.".cargo/config.toml".source = (pkgs.formats.toml { }).generate "cargo-config.toml" {
      build.rustc-wrapper = lib.getExe pkgs.sccache;
    };
  };
}

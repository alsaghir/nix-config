# `justfile.recipes`: modules append recipes; the result is the global justfile
# ~/.config/just/justfile, run with `j <recipe>` (`just --global-justfile`).
{
  config,
  lib,
  pkgs,
  ...
}:
{
  options.justfile.recipes = lib.mkOption {
    type = lib.types.lines;
    default = "";
    description = "Accumulated recipes for the global justfile";
  };

  config = {
    home.packages = [ pkgs.just ];
    home.shellAliases.j = "just --global-justfile";

    # just runs the first recipe when none is given; module merge order doesn't fix which
    # contribution comes first, so `default` is prepended here rather than merged.
    xdg.configFile."just/justfile".text = ''
      default:
          @just --justfile {{justfile()}} --list

    ''
    + config.justfile.recipes;
  };
}

# LazyVim (Neovim). Nix provides Neovim and the tools its config expects; the config itself is a
# writable config shared by all of the user's machines (users/<user>/config/nvim, the LazyVim
# starter layout), with plugins installed by lazy.nvim and pinned by its lazy-lock.json.
# Language toolchains (cargo, rust-analyzer, codelldb) come from the project devshell.
{
  config,
  lib,
  pkgs,
  ...
}:
let
  cfg = config.nixConfig.lazyvim;

  # What Mason would install; Mason is disabled because its prebuilt binaries don't run on NixOS.
  tools =
    with pkgs;
    [
      # Language servers, formatters and linters of LazyVim and the extras in lazyvim.json
      lua-language-server
      stylua
      shfmt
      nixd
      nixfmt
      statix
      vscode-langservers-extracted
      marksman
      markdownlint-cli2
      markdown-toc
      prettier
      copilot-language-server

      # LazyVim's :checkhealth requirements
      git
      ripgrep
      fd
      fzf
      lazygit
      curl
      # Wayland clipboard provider for the + and * registers; over SSH nvim falls back to OSC 52
      wl-clipboard
      # nvim-treesitter downloads parser sources (curl, tar) and compiles them (tree-sitter, cc)
      gnutar
      tree-sitter
      gcc

      # markdown-preview.nvim server (lua/plugins/markdown-preview.lua)
      nodejs

      # Mermaid diagrams in snacks.image previews
      mermaid-cli
    ]
    ++ lib.optional cfg.java.enable jdt-language-server;

  # Appended to PATH, so a project devshell's versions of the same tools win, and kept off the
  # login PATH (gcc, language servers).
  neovim = pkgs.symlinkJoin {
    name = "neovim-${pkgs.neovim-unwrapped.version}";
    paths = [ pkgs.neovim-unwrapped ];
    nativeBuildInputs = [ pkgs.makeWrapper ];
    postBuild = ''
      wrapProgram $out/bin/nvim \
        --suffix PATH : ${lib.makeBinPath tools} \
        ${lib.optionalString cfg.java.enable "--set LOMBOK_JAR ${pkgs.lombok}/share/java/lombok.jar"}
    '';
    meta.mainProgram = "nvim";
  };
in
{
  options.nixConfig.lazyvim = {
    enable = lib.mkEnableOption "LazyVim (Neovim) with Nix-provided tooling";

    # For reading and navigating Java code; builds and debugging stay in the IDE.
    # lua/config/lazy.lua enables the Java extra when jdtls is on PATH.
    java.enable = lib.mkEnableOption "Java support (jdtls, with the Lombok agent via LOMBOK_JAR)";
  };

  config = lib.mkIf cfg.enable {
    home.packages = [ neovim ];

    nixConfig.writableConfigs.user = [ "nvim" ];

    # Treesitter parsers are rebuilt after either, to match the plugin versions.
    justfile.recipes = ''
      # Reset plugins to the committed lazy-lock.json.
      lazyvim-restore:
          nvim --headless "+Lazy! restore" "+lua require('nvim-treesitter').update():wait(300000)" +qa

      # Bump plugins and lazy-lock.json; commit the lockfile.
      lazyvim-sync:
          nvim --headless "+Lazy! sync" "+lua require('nvim-treesitter').update():wait(300000)" +qa

    '';
  };
}

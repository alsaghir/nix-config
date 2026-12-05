-- LazyVim's build downloads a prebuilt server that runs on NixOS only with nix-ld; this is
-- upstream's documented alternative, run by Node (on Neovim's PATH, home/lazyvim.nix).
return {
  {
    "iamcco/markdown-preview.nvim",
    optional = true,
    build = "cd app && npx --yes yarn install",
  },
}

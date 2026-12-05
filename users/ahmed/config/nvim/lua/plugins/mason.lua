-- Mason's prebuilt binaries don't run on NixOS; Nix puts the tools on Neovim's PATH instead
-- (home/lazyvim.nix).
return {
  { "mason-org/mason.nvim", enabled = false },
  { "mason-org/mason-lspconfig.nvim", enabled = false },
  { "jay-babu/mason-nvim-dap.nvim", enabled = false },
}

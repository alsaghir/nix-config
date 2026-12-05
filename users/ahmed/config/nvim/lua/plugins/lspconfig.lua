return {
  {
    "neovim/nvim-lspconfig",
    opts = {
      servers = {
        nixd = {},
        -- lang.nix configures nil_ls too; nixd (flake-aware) is the only one installed
        nil_ls = { enabled = false },
      },
    },
  },
}

-- Parsers for languages without a LazyVim extra
return {
  {
    "nvim-treesitter/nvim-treesitter",
    opts = {
      ensure_installed = {
        "go",
        "templ", -- Go templ files
        "wgsl", -- WebGPU Shading Language
      },
    },
  },
}

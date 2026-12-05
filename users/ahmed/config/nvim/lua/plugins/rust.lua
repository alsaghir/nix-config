return {
  {
    "mrcjkb/rustaceanvim",
    optional = true,
    opts = function(_, opts)
      local codelldb_symlink = vim.fn.exepath("codelldb")
      if codelldb_symlink ~= "" then
        local codelldb_real = vim.uv.fs_realpath(codelldb_symlink) or codelldb_symlink
        local liblldb_path = codelldb_real:gsub("adapter/codelldb$", "lldb/lib/liblldb.so")
        local cfg = require("rustaceanvim.config")
        opts.dap = opts.dap or {}
        opts.dap.adapter = cfg.get_codelldb_adapter(codelldb_real, liblldb_path)
      else
        vim.notify("codelldb not found on PATH — Rust debugging disabled", vim.log.levels.WARN)
      end
      return opts
    end,
  },
}

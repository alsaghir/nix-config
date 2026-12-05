-- Close the DAP UI when a debug session ends and restore the explorer width it squeezed.
return {
  {
    "rcarriga/nvim-dap-ui",
    optional = true,
    opts = function(_, opts)
      local dap = require("dap")

      local function reset_explorer_width()
        vim.defer_fn(function()
          for _, win in ipairs(vim.api.nvim_list_wins()) do
            local buf = vim.api.nvim_win_get_buf(win)
            if vim.bo[buf].filetype == "snacks_picker_list" then
              vim.api.nvim_win_set_width(win, 30)
            end
          end
        end, 100)
      end

      local function on_end()
        require("dapui").close()
        reset_explorer_width()
      end

      dap.listeners.before.event_terminated["close_dapui"] = on_end
      dap.listeners.before.event_exited["close_dapui"] = on_end
      return opts
    end,
  },
}

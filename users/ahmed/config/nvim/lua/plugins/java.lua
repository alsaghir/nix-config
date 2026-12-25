-- Without the Lombok agent, generated members (@Getter, @Slf4j, ...) are unresolved symbols.
-- LOMBOK_JAR is set by the Neovim wrapper when nixConfig.lazyvim.java.enable (home/lazyvim.nix).
return {
  {
    "mfussenegger/nvim-jdtls",
    -- Declared on every machine: lazy.nvim keeps the lazy-lock.json entry of a plugin disabled by
    -- `cond`, but drops that of an undeclared one, so machines without Java would unpin it.
    cond = vim.fn.executable("jdtls") == 1,
    opts = function(_, opts)
      opts.jdtls = function(config)
        config.cmd = config.cmd or {}
        if vim.env.LOMBOK_JAR then
          table.insert(config.cmd, "--jvm-arg=-javaagent:" .. vim.env.LOMBOK_JAR)
        end
        config.settings = vim.tbl_deep_extend("force", config.settings or {}, {
          java = {
            -- Ask before re-importing a changed build file (a Gradle model build can be slow)
            configuration = { updateBuildConfiguration = "interactive" },
            import = { gradle = { enabled = true } },
          },
        })
        return config
      end
      return opts
    end,
  },
}

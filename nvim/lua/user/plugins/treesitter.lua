return {
  "nvim-treesitter/nvim-treesitter",
  build = ":TSUpdate",
  opts = {
    ensure_installed = { "lua", "typescript", "tsx", "javascript", "json", "bash", "markdown", "sql" },
    highlight = { enable = true },
    indent = { enable = true },
    incremental_selection = { enable = true },
  },
  config = function(_, opts)
    require("nvim-treesitter.configs").setup(opts)
  end,
}

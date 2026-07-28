return {
  {
    "nvim-lualine/lualine.nvim",
    dependencies = { "nvim-tree/nvim-web-devicons" },
    opts = {
      -- catppuccin.nvim ships per-flavour lualine themes (catppuccin-mocha,
      -- -latte, ...); there is no bare "catppuccin" theme file.
      options = { theme = "catppuccin-mocha", globalstatus = true },
    },
  },
  {
    "folke/which-key.nvim",
    event = "VeryLazy",
    opts = {},
  },
}

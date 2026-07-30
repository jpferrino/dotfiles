return {
  "lmilojevicc/herdr-splits.nvim",
  cond = vim.env.HERDR_ENV == "1",
  event = "VeryLazy",
  config = function()
    require("herdr-splits").setup({
      default_amount = 0.03,
      neovim_amount = 3,
      at_edge = "wrap",
    })
  end,
  keys = {
    { "<C-h>", function() require("herdr-splits").move_cursor_left() end, desc = "Pane a la izquierda" },
    { "<C-j>", function() require("herdr-splits").move_cursor_down() end, desc = "Pane abajo" },
    { "<C-k>", function() require("herdr-splits").move_cursor_up() end, desc = "Pane arriba" },
    { "<C-l>", function() require("herdr-splits").move_cursor_right() end, desc = "Pane a la derecha" },
    { "<M-h>", function() require("herdr-splits").resize_left() end, desc = "Resize izquierda" },
    { "<M-j>", function() require("herdr-splits").resize_down() end, desc = "Resize abajo" },
    { "<M-k>", function() require("herdr-splits").resize_up() end, desc = "Resize arriba" },
    { "<M-l>", function() require("herdr-splits").resize_right() end, desc = "Resize derecha" },
  },
}

return {
  "mrjones2014/smart-splits.nvim",
  lazy = false,
  keys = {
    { "<C-h>", function() require("smart-splits").move_cursor_left() end, desc = "Pane a la izquierda" },
    { "<C-j>", function() require("smart-splits").move_cursor_down() end, desc = "Pane abajo" },
    { "<C-k>", function() require("smart-splits").move_cursor_up() end, desc = "Pane arriba" },
    { "<C-l>", function() require("smart-splits").move_cursor_right() end, desc = "Pane a la derecha" },
  },
}

local wezterm = require("wezterm")

return {
  font = wezterm.font_with_fallback({ "JetBrainsMono Nerd Font" }),
  font_size = 12.0,
  color_scheme = "Catppuccin Mocha",
  enable_tab_bar = false,
  window_close_confirmation = "AlwaysPrompt",
  window_padding = { left = 4, right = 4, top = 4, bottom = 4 },
  keys = {
    {
      key = "p",
      mods = "SUPER",
      action = wezterm.action.SpawnCommandInNewWindow({
        args = { os.getenv("HOME") .. "/.local/bin/herdr-worktree-launch" },
      }),
    },
  },
}

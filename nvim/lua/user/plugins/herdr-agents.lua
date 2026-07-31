local inside_herdr = vim.env.HERDR_SOCKET_PATH and vim.env.HERDR_SOCKET_PATH ~= ""

return {
  "ctbaum/herdr-agents.nvim",
  cond = inside_herdr,
  lazy = false,
  dependencies = {
    { "coder/claudecode.nvim", dependencies = { "folke/snacks.nvim" } },
    { "ishiooon/codex.nvim", dependencies = { "folke/snacks.nvim" } },
  },
  opts = {
    claude = { enabled = true },
    codex = { enabled = true },
  },
}

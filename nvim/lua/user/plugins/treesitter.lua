local ensure_installed = { "lua", "typescript", "tsx", "javascript", "json", "bash", "markdown", "sql" }
-- FileType patterns for autocmd (bash parser handles 'sh' and 'bash' filetypes)
local filetypes = { "lua", "typescript", "tsx", "javascript", "json", "sh", "bash", "markdown", "sql" }

return {
  "nvim-treesitter/nvim-treesitter",
  build = ":TSUpdate",
  config = function()
    require("nvim-treesitter").install(ensure_installed)

    vim.api.nvim_create_autocmd("FileType", {
      pattern = filetypes,
      callback = function()
        vim.treesitter.start()
        vim.bo.indentexpr = "v:lua.require'nvim-treesitter'.indentexpr()"
      end,
    })
  end,
}

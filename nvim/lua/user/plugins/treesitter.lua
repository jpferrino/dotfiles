local ensure_installed = { "lua", "typescript", "tsx", "javascript", "json", "bash", "markdown", "sql" }
-- FileType patterns for autocmd (note: some parsers have different names than filetypes)
-- bash parser -> sh/bash filetypes; tsx parser -> typescriptreact filetype
local filetypes = { "lua", "typescript", "typescriptreact", "javascript", "json", "sh", "bash", "markdown", "sql" }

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

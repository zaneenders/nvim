return {
  "nvim-treesitter/nvim-treesitter",
  init = function()
    vim.filetype.add({ extension = { blood = "blood" } })
    vim.api.nvim_create_autocmd("User", {
      pattern = "TSUpdate",
      callback = function()
        require("nvim-treesitter.parsers").blood = {
          install_info = {
            url = "https://github.com/anomalyco/tree-sitter-blood",
            queries = "queries",
          },
        }
      end,
    })
  end,
  opts = { ensure_installed = { "blood" } },
}

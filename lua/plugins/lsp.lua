return {
  "neovim/nvim-lspconfig",
  init = function()
    require("config.diagnostics").setup()
  end,
  ---@class PluginLspOpts
  opts = {
    diagnostics = {
      virtual_text = false,
      virtual_lines = { current_line = true },
    },
    ---@type lspconfig.options
    servers = {
      blood = {
        mason = false,
        enabled = vim.fn.executable("blood") == 1,
        cmd = { "blood", "lsp" },
        filetypes = { "blood" },
        root_markers = { "workspace.blood", "package.blood", ".git" },
      },
      cssls = {},
      html = {},
      sourcekit = {
        -- SourceKit comes from the Swift toolchain on macOS or Linux.
        mason = false,
        enabled = vim.fn.executable("sourcekit-lsp") == 1,
      },
      clangd = {
        -- Prefer an existing toolchain; let Mason install clangd when needed.
        mason = vim.fn.executable("clangd") == 0,
      },
    },
  },
}

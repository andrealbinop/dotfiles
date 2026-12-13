return {
  {
    "nvim-treesitter/nvim-treesitter",
    branch = "main",
    lazy = false,
    build = ":TSUpdate",
    config = function()
      local ts = require("nvim-treesitter")
      ts.setup({})

      if vim.fn.executable("tree-sitter") == 1 then
        ts.install({
          "markdown",
          "markdown_inline",
          "yaml",
          "toml",
          "python",
          "javascript",
          "go",
          "gomod",
          "gosum",
          "lua",
          "vim",
          "vimdoc",
          "bash",
          "zsh",
          "fish",
          "json",
        })
      end

      vim.api.nvim_create_autocmd("FileType", {
        callback = function(args)
          if pcall(vim.treesitter.start, args.buf) then
            vim.bo[args.buf].indentexpr = "v:lua.require'nvim-treesitter'.indentexpr()"
          end
        end,
      })
    end,
  },
}

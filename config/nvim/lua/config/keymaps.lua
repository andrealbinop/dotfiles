local map = vim.keymap.set

-- Clear search highlights
map("n", "<Esc>", "<cmd>nohlsearch<cr>", { desc = "Clear search highlight" })

-- Save current file
map("n", "<leader>s", "<cmd>w<cr>", { desc = "Save current file" })

-- Window navigation
map("n", "<C-h>", "<C-w>h", { desc = "Move to left window" })
map("n", "<C-j>", "<C-w>j", { desc = "Move to lower window" })
map("n", "<C-k>", "<C-w>k", { desc = "Move to upper window" })
map("n", "<C-l>", "<C-w>l", { desc = "Move to right window" })

-- Buffer navigation
map("n", "<S-h>", "<cmd>bprevious<cr>", { desc = "Previous buffer" })
map("n", "<S-l>", "<cmd>bnext<cr>", { desc = "Next buffer" })

-- Stay in indent mode when indenting in visual mode
map("v", "<", "<gv")
map("v", ">", ">gv")

-- Floating cheatsheet of configured shortcuts
local function show_cheatsheet()
  local lines = {
    "  Neovim Shortcuts (<Space> = <leader>)",
    "",
    "  Files & Explorer",
    "    Space s        Save current file",
    "    Space e        Toggle file tree",
    "    u (in tree)    Refresh file tree",
    "    Y (in tree)    Copy relative path",
    "    Ctrl+p         Find files (also Space ff)",
    "    Space fa       Find all files (incl. gitignored)",
    "    Space fg       Live grep (search text)",
    "    Space fb       Switch open buffers",
    "",
    "  Git & Diff",
    "    Space gs       Git changed files (Ctrl+d = diff)",
    "    Space hd       Diff current file",
    "    ]c / [c        Next / previous git hunk",
    "    Space hp / hr  Preview / reset git hunk",
    "",
    "  Windows & Buffers",
    "    Ctrl+h/j/k/l   Move between windows (Ctrl+h = tree)",
    "    Shift+h / l    Previous / next buffer",
    "    Esc            Clear search highlight",
    "",
    "  Copy (syncs to macOS clipboard)",
    "    v -> y         Select & copy",
    "    yy / :%y       Copy line / entire file",
    "",
    "  Press q or Esc to close",
  }

  local buf = vim.api.nvim_create_buf(false, true)
  vim.api.nvim_buf_set_lines(buf, 0, -1, false, lines)
  vim.bo[buf].modifiable = false
  vim.bo[buf].bufhidden = "wipe"

  local width = 56
  local height = #lines
  local win = vim.api.nvim_open_win(buf, true, {
    relative = "editor",
    width = width,
    height = height,
    row = math.max(0, math.floor((vim.o.lines - height) / 2) - 1),
    col = math.max(0, math.floor((vim.o.columns - width) / 2)),
    style = "minimal",
    border = "rounded",
    title = " Shortcuts ",
    title_pos = "center",
  })

  local close = function()
    if vim.api.nvim_win_is_valid(win) then
      vim.api.nvim_win_close(win, true)
    end
  end
  vim.keymap.set("n", "q", close, { buffer = buf, nowait = true })
  vim.keymap.set("n", "<Esc>", close, { buffer = buf, nowait = true })
end

map("n", "<leader>?", show_cheatsheet, { desc = "Show shortcuts cheatsheet" })

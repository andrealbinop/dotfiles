local opt = vim.opt

-- Line numbers
opt.number = true
opt.relativenumber = true

-- Indentation
opt.tabstop = 2
opt.shiftwidth = 2
opt.expandtab = true
opt.smartindent = true

-- Search
opt.ignorecase = true
opt.smartcase = true

-- Appearance
opt.termguicolors = true
opt.signcolumn = "yes"
opt.cursorline = true
opt.wrap = false
opt.scrolloff = 8

-- Splits
opt.splitright = true
opt.splitbelow = true

-- System clipboard & mouse
opt.clipboard = "unnamedplus"
opt.mouse = "a"

local ok_osc52, osc52 = pcall(require, "vim.ui.clipboard.osc52")
if ok_osc52 then
  -- Use OSC 52 for copy, and pbpaste (or unnamed register) for paste to avoid
  -- hanging on terminal OSC 52 read queries.
  local function paste()
    if vim.fn.executable("pbpaste") == 1 then
      return {
        vim.fn.systemlist("pbpaste"),
        vim.fn.getregtype(""),
      }
    end
    return {
      vim.fn.split(vim.fn.getreg('"'), "\n"),
      vim.fn.getregtype('"'),
    }
  end

  vim.g.clipboard = {
    name = "OSC 52",
    copy = {
      ["+"] = osc52.copy("+"),
      ["*"] = osc52.copy("*"),
    },
    paste = {
      ["+"] = paste,
      ["*"] = paste,
    },
  }
end

-- Performance & persistence
opt.updatetime = 250
opt.undofile = true
opt.swapfile = false

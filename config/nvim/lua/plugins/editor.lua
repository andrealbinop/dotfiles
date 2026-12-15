local function resolve_item_path(item)
  if not item or not item.file then
    return nil
  end
  if item.cwd and not vim.startswith(item.file, "/") then
    return vim.fs.joinpath(item.cwd, item.file)
  end
  return item.file
end

local function close_git_diff()
  local has_diff = false
  for _, win in ipairs(vim.api.nvim_tabpage_list_wins(0)) do
    if vim.wo[win].diff then
      has_diff = true
      if #vim.api.nvim_tabpage_list_wins(0) > 1 then
        local bname = vim.api.nvim_buf_get_name(vim.api.nvim_win_get_buf(win))
        if vim.startswith(bname, "git://") or vim.startswith(bname, "gitsigns://") then
          vim.api.nvim_win_close(win, true)
        end
      end
    end
  end
  if has_diff then
    vim.cmd("diffoff!")
  end
end

local function open_git_diff_split(path)
  vim.cmd("edit " .. vim.fn.fnameescape(path))
  local file_win = vim.api.nvim_get_current_win()
  local file_buf = vim.api.nvim_get_current_buf()
  local dir = vim.fs.dirname(path)

  local root_res = vim.system({ "git", "rev-parse", "--show-toplevel" }, { cwd = dir, text = true }):wait()
  if root_res.code ~= 0 then
    vim.notify("Not in a git repository", vim.log.levels.WARN)
    return
  end
  local root = vim.trim(root_res.stdout)

  local rel_res = vim.system({ "git", "ls-files", "--full-name", "--", path }, { cwd = root, text = true }):wait()
  local git_path = vim.trim(rel_res.stdout)
  if rel_res.code ~= 0 or git_path == "" then
    vim.notify("Untracked file (no git base to diff)", vim.log.levels.INFO)
    return
  end

  local show_res = vim.system({ "git", "show", ":" .. git_path }, { cwd = root, text = true }):wait()
  if show_res.code ~= 0 then
    show_res = vim.system({ "git", "show", "HEAD:" .. git_path }, { cwd = root, text = true }):wait()
  end
  if show_res.code ~= 0 then
    vim.notify("Could not load git revision for " .. git_path, vim.log.levels.WARN)
    return
  end

  local ft = vim.bo[file_buf].filetype
  local lines = vim.split(show_res.stdout, "\n", { plain = true })
  if lines[#lines] == "" then
    table.remove(lines)
  end

  vim.cmd("leftabove vnew")
  local diff_buf = vim.api.nvim_get_current_buf()
  vim.api.nvim_buf_set_lines(diff_buf, 0, -1, false, lines)
  vim.bo[diff_buf].buftype = "nofile"
  vim.bo[diff_buf].bufhidden = "wipe"
  vim.bo[diff_buf].swapfile = false
  vim.bo[diff_buf].modifiable = false
  vim.bo[diff_buf].filetype = ft
  pcall(vim.api.nvim_buf_set_name, diff_buf, "git://" .. git_path)
  vim.keymap.set("n", "<leader>hd", close_git_diff, { buffer = diff_buf, desc = "Close diff" })
  vim.cmd("diffthis")

  vim.api.nvim_set_current_win(file_win)
  vim.cmd("diffthis")
end

local function open_item_diff(picker, item, close_picker)
  local path = resolve_item_path(item)
  if not path or item.dir then
    return
  end
  if close_picker then
    picker:close()
  elseif picker.main and vim.api.nvim_win_is_valid(picker.main) then
    vim.api.nvim_set_current_win(picker.main)
  else
    vim.cmd("wincmd l")
  end
  vim.schedule(function()
    open_git_diff_split(path)
  end)
end

return {
  -- File tree with reliable split & mouse support
  {
    "nvim-tree/nvim-tree.lua",
    lazy = false,
    dependencies = {
      "nvim-tree/nvim-web-devicons",
    },
    init = function()
      vim.g.loaded_netrw = 1
      vim.g.loaded_netrwPlugin = 1
    end,
    keys = {
      { "<leader>e", "<cmd>NvimTreeToggle<cr>", desc = "Toggle File Explorer" },
    },
    opts = function()
      return {
        hijack_netrw = true,
        sync_root_with_cwd = true,
        update_focused_file = {
          enable = true,
        },
        git = {
          enable = true,
          ignore = false,
        },
        filters = {
          dotfiles = false,
          custom = { "^\\.git$" },
        },
        on_attach = function(bufnr)
          local api = require("nvim-tree.api")
          local function opts(desc)
            return { desc = "nvim-tree: " .. desc, buffer = bufnr, noremap = true, silent = true, nowait = true }
          end

          api.config.mappings.default_on_attach(bufnr)

          local function open_tree_node()
            local node = api.tree.get_node_under_cursor()
            if node and node.type == "file" then
              close_git_diff()
            end
            api.node.open.edit()
          end

          -- Single left-click release opens files / toggles folders after cursor moves
          vim.keymap.set("n", "<LeftRelease>", open_tree_node, opts("Open"))
          vim.keymap.set("n", "<2-LeftMouse>", open_tree_node, opts("Open"))
          vim.keymap.set("n", "<CR>", open_tree_node, opts("Open"))
          vim.keymap.set("n", "o", open_tree_node, opts("Open"))
          vim.keymap.set("n", "u", api.tree.reload, opts("Refresh"))

          vim.keymap.set("n", "Y", function()
            local node = api.tree.get_node_under_cursor()
            if not node or not node.absolute_path then
              return
            end
            local rel_path = vim.fn.fnamemodify(node.absolute_path, ":.")
            vim.fn.setreg("+", rel_path)
            vim.fn.setreg('"', rel_path)
            vim.notify("Copied: " .. rel_path)
          end, opts("Copy relative path"))

          vim.keymap.set("n", "<leader>hd", function()
            local node = api.tree.get_node_under_cursor()
            if not node or node.type ~= "file" or not node.absolute_path then
              return
            end
            vim.cmd("wincmd l")
            open_git_diff_split(node.absolute_path)
          end, opts("Git diff"))
        end,
      }
    end,
  },

  -- Fuzzy file/grep/git picker
  {
    "folke/snacks.nvim",
    priority = 1000,
    lazy = false,
    dependencies = {
      "nvim-tree/nvim-web-devicons",
    },
    ---@type snacks.Config
    opts = {
      explorer = {
        enabled = false,
      },
      picker = {
        enabled = true,
        win = {
          input = {
            keys = {
              ["<CR>"] = { "confirm_close_diff", mode = { "n", "i" } },
            },
          },
          list = {
            keys = {
              ["<CR>"] = "confirm_close_diff",
              ["<2-LeftMouse>"] = "confirm_close_diff",
            },
          },
        },
        actions = {
          confirm_close_diff = function(picker, item, action)
            close_git_diff()
            if not picker.main or not vim.api.nvim_win_is_valid(picker.main) then
              for _, win in ipairs(vim.api.nvim_tabpage_list_wins(0)) do
                local buf = vim.api.nvim_win_get_buf(win)
                if vim.bo[buf].buftype == "" then
                  picker.main = win
                  break
                end
              end
            end
            return Snacks.picker.actions.confirm(picker, item, action)
          end,
        },
        sources = {
          files = {
            hidden = true,
          },
          git_status = {
            win = {
              input = {
                keys = {
                  ["<c-d>"] = { "git_open_diff", mode = { "n", "i" } },
                },
              },
              list = {
                keys = {
                  ["<c-d>"] = "git_open_diff",
                },
              },
            },
            actions = {
              git_open_diff = function(picker, item)
                open_item_diff(picker, item, true)
              end,
            },
          },
        },
      },
    },
    keys = {
      { "<C-p>", function() Snacks.picker.files() end, desc = "Find Files" },
      { "<leader>ff", function() Snacks.picker.files() end, desc = "Find Files" },
      {
        "<leader>fa",
        function()
          Snacks.picker.files({
            hidden = true,
            ignored = true,
            exclude = { "**/.git", "**/.git/**" },
          })
        end,
        desc = "Find All Files (incl. gitignored)",
      },
      { "<leader>fg", function() Snacks.picker.grep() end, desc = "Live Grep" },
      { "<leader>gs", function() Snacks.picker.git_status() end, desc = "Git Changed Files" },
      { "<leader>fb", function() Snacks.picker.buffers() end, desc = "Buffers" },
    },
  },

  -- Inline git diff gutter indicators & hunk actions
  {
    "lewis6991/gitsigns.nvim",
    event = { "BufReadPre", "BufNewFile" },
    opts = {
      on_attach = function(bufnr)
        local gs = package.loaded.gitsigns
        local function map(mode, lhs, rhs, desc)
          vim.keymap.set(mode, lhs, rhs, { buffer = bufnr, desc = desc })
        end

        map("n", "]c", function()
          if vim.wo.diff then
            vim.cmd.normal({ "]c", bang = true })
          else
            gs.nav_hunk("next")
          end
        end, "Next git hunk")

        map("n", "[c", function()
          if vim.wo.diff then
            vim.cmd.normal({ "[c", bang = true })
          else
            gs.nav_hunk("prev")
          end
        end, "Previous git hunk")

        map("n", "<leader>hp", gs.preview_hunk, "Preview git hunk")
        map("n", "<leader>hr", gs.reset_hunk, "Reset git hunk")
        map("n", "<leader>hd", function()
          if vim.wo.diff then
            close_git_diff()
          else
            gs.diffthis()
          end
        end, "Toggle diff this")
      end,
    },
  },
}

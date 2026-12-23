local uv = vim.uv or vim.loop

local function resolve_herdr_bin()
  local bin_path = vim.env.HERDR_BIN_PATH
  if bin_path and bin_path ~= "" and vim.fn.executable(bin_path) == 1 then
    return bin_path
  end
  if vim.fn.executable("herdr") == 1 then
    return "herdr"
  end
  return nil
end

if vim.g.herdr_enabled == false or vim.env.HERDR_ENV ~= "1" then
  return {}
end

local workspace_id = vim.env.HERDR_WORKSPACE_ID
local tab_id = vim.env.HERDR_TAB_ID
if not workspace_id or workspace_id == "" or not tab_id or tab_id == "" then
  return {}
end

local herdr_bin = resolve_herdr_bin()
if not herdr_bin then
  return {}
end

local state_dir = vim.fn.stdpath("state") .. "/herdr-tabs"
local safe_tab_id = tab_id:gsub("[^%w%-_]", "_")
local state_file = state_dir .. "/" .. safe_tab_id .. ".json"
local is_spawned = vim.env.HERDR_NVIM_SPAWNED == "1"
local is_pane_split = vim.env.HERDR_NVIM_PANE_SPLIT == "1"

local state = {
  governed_buf = nil,
  governed_file = nil,
  last_written_file = nil,
  last_tab_label = nil,
  initial_tab_label = nil,
  pending_tab_label = nil,
  -- Wait for startup `tab get` before sending the first rename so we capture the shell tab's original label.
  probing_initial_label = not is_spawned,
}

local function canonical_path(path)
  if not path or path == "" then
    return nil
  end
  local abs = vim.fn.fnamemodify(path, ":p")
  return uv.fs_realpath(abs) or abs
end

local function is_real_file_buf(buf)
  if not buf or not vim.api.nvim_buf_is_valid(buf) then
    return false
  end
  if vim.bo[buf].buftype ~= "" then
    return false
  end
  local name = vim.api.nvim_buf_get_name(buf)
  if name == "" then
    return false
  end
  if vim.startswith(name, "git://") or vim.startswith(name, "gitsigns://") then
    return false
  end
  return vim.fn.isdirectory(name) == 0
end

local function display_filename(path, winid)
  if winid and vim.api.nvim_win_is_valid(winid) then
    local ok, res = pcall(vim.api.nvim_eval_statusline, "%f", { winid = winid })
    if ok and res and res.str ~= "" and res.str ~= "[No Name]" then
      return vim.fn.fnamemodify(res.str, ":~:.")
    end
  end
  if not path or path == "" then
    return nil
  end
  return vim.fn.fnamemodify(path, ":~:.")
end

local function find_governed_window(preferred_win)
  if preferred_win and vim.api.nvim_win_is_valid(preferred_win) then
    local buf = vim.api.nvim_win_get_buf(preferred_win)
    if is_real_file_buf(buf) then
      return preferred_win, buf, canonical_path(vim.api.nvim_buf_get_name(buf))
    end
  end

  for _, win in ipairs(vim.api.nvim_tabpage_list_wins(0)) do
    if vim.api.nvim_win_get_config(win).relative == "" then
      local buf = vim.api.nvim_win_get_buf(win)
      if is_real_file_buf(buf) then
        return win, buf, canonical_path(vim.api.nvim_buf_get_name(buf))
      end
    end
  end

  return nil, nil, nil
end

local function get_governed_file(preferred_win)
  local _, _, path = find_governed_window(preferred_win)
  if path then
    return path
  end

  if state.governed_buf and vim.api.nvim_buf_is_loaded(state.governed_buf) and is_real_file_buf(state.governed_buf) then
    return canonical_path(vim.api.nvim_buf_get_name(state.governed_buf))
  end

  state.governed_buf = nil
  state.governed_file = nil
  return nil
end

local function sync_herdr_tab_label(label)
  if not label or label == "" then
    return
  end
  if state.probing_initial_label then
    state.pending_tab_label = label
    return
  end
  if label == state.last_tab_label then
    return
  end
  state.last_tab_label = label
  vim.system({ herdr_bin, "tab", "rename", tab_id, label })
end

local function probe_initial_tab_label()
  if not state.probing_initial_label then
    return
  end

  vim.system({ herdr_bin, "tab", "get", tab_id }, { text = true }, vim.schedule_wrap(function(res)
    if res and res.code == 0 and res.stdout and res.stdout ~= "" then
      local ok, data = pcall(vim.json.decode, res.stdout)
      local label = ok and data and data.result and data.result.tab and data.result.tab.label
      if type(label) == "string" and label ~= "" then
        state.initial_tab_label = label
      end
    end

    state.probing_initial_label = false
    if state.pending_tab_label then
      local pending = state.pending_tab_label
      state.pending_tab_label = nil
      sync_herdr_tab_label(pending)
    end
  end))
end

local function write_state_file(file_path)
  if not file_path or file_path == state.last_written_file then
    return
  end
  vim.fn.mkdir(state_dir, "p")
  local payload = vim.json.encode({
    workspace_id = workspace_id,
    tab_id = tab_id,
    pane_id = vim.env.HERDR_PANE_ID,
    pid = vim.fn.getpid(),
    servername = vim.v.servername,
    file = file_path,
  })
  local ok = pcall(vim.fn.writefile, { payload }, state_file)
  if ok then
    state.last_written_file = file_path
  end
end

local function update_governed_state(buf, win)
  if not is_real_file_buf(buf) then
    return
  end
  local real_path = canonical_path(vim.api.nvim_buf_get_name(buf))
  if not real_path then
    return
  end
  state.governed_buf = buf
  state.governed_file = real_path
  write_state_file(real_path)
  sync_herdr_tab_label(display_filename(real_path, win))
end

local function read_json_file(path)
  local fd = uv.fs_open(path, "r", 438)
  if not fd then
    return nil
  end
  local stat = uv.fs_fstat(fd)
  local content = stat and stat.size > 0 and uv.fs_read(fd, stat.size, 0) or nil
  uv.fs_close(fd)
  if not content or content == "" then
    return nil
  end
  local ok, decoded = pcall(vim.json.decode, content)
  if not ok or type(decoded) ~= "table" then
    return nil
  end
  return decoded
end

local function jump_remote_cursor(servername, target_real, pos)
  if type(pos) ~= "table" or type(pos[1]) ~= "number" or pos[1] <= 0 then
    return
  end
  if type(servername) ~= "string" or servername == "" or not uv.fs_stat(servername) then
    return
  end

  local ok_chan, chan = pcall(vim.fn.sockconnect, "pipe", servername, { rpc = true })
  if not ok_chan or not chan or chan <= 0 then
    return
  end

  local remote_lua = [[
    local target, row, col = ...
    local luv = vim.uv or vim.loop
    local function canon(p)
      if not p or p == "" then
        return nil
      end
      local abs = vim.fn.fnamemodify(p, ":p")
      return luv.fs_realpath(abs) or abs
    end

    local target_win
    for _, win in ipairs(vim.api.nvim_tabpage_list_wins(0)) do
      if vim.api.nvim_win_get_config(win).relative == "" then
        local buf = vim.api.nvim_win_get_buf(win)
        if vim.bo[buf].buftype == "" and canon(vim.api.nvim_buf_get_name(buf)) == target then
          target_win = win
          break
        end
      end
    end

    if not target_win then
      target_win = vim.api.nvim_get_current_win()
    end

    vim.api.nvim_set_current_win(target_win)
    local buf = vim.api.nvim_win_get_buf(target_win)
    local max_line = math.max(1, vim.api.nvim_buf_line_count(buf))
    local safe_row = math.max(1, math.min(row, max_line))
    local line = vim.api.nvim_buf_get_lines(buf, safe_row - 1, safe_row, false)[1] or ""
    local safe_col = math.max(0, math.min(col or 0, #line))
    vim.api.nvim_win_set_cursor(target_win, { safe_row, safe_col })
    vim.cmd("normal! zzzv")
  ]]

  pcall(vim.rpcrequest, chan, "nvim_exec_lua", remote_lua, { target_real, pos[1], pos[2] or 0 })
  pcall(vim.fn.chanclose, chan)
end

local function focus_existing_herdr_tab(target_real, pos)
  local handle = uv.fs_scandir(state_dir)
  if not handle then
    return false
  end

  while true do
    local name = uv.fs_scandir_next(handle)
    if not name then
      break
    end
    if name:match("%.json$") then
      local entry_path = state_dir .. "/" .. name
      local entry = read_json_file(entry_path)
      if entry
        and entry.workspace_id == workspace_id
        and entry.tab_id ~= tab_id
        and entry.file == target_real
      then
        if type(entry.pid) ~= "number" or uv.kill(entry.pid, 0) ~= 0 then
          pcall(uv.fs_unlink, entry_path)
        else
          local focus_res = vim.system({ herdr_bin, "tab", "focus", entry.tab_id }, { text = true }):wait()
          if focus_res.code == 0 then
            jump_remote_cursor(entry.servername, target_real, pos)
            return true
          end
          pcall(uv.fs_unlink, entry_path)
        end
      end
    end
  end

  return false
end

local function build_nvim_run_cmd(target_real, pos)
  local display_path = vim.fn.fnamemodify(target_real, ":~:.")
  -- Avoid passing single-quoted `~/...` to `exec nvim` because shells do not expand quoted tildes.
  local nvim_target = (vim.startswith(display_path, "~/") or vim.startswith(display_path, "/"))
    and target_real
    or display_path

  if type(pos) == "table" and type(pos[1]) == "number" and pos[1] > 0 then
    return string.format("wait; exec nvim +%d %s", pos[1], vim.fn.shellescape(nvim_target)), display_path
  end
  return string.format("wait; exec nvim %s", vim.fn.shellescape(nvim_target)), display_path
end

local function run_nvim_in_pane(pane_id, target_real, pos)
  local cmd = build_nvim_run_cmd(target_real, pos)
  local run_res = vim.system({ herdr_bin, "pane", "run", pane_id, cmd }, { text = true }):wait()
  if run_res.code ~= 0 then
    vim.notify("herdr pane run failed: " .. vim.trim(run_res.stderr or ""), vim.log.levels.WARN)
  end
end

local function create_herdr_tab(target_real, pos)
  local cwd = vim.fn.getcwd()
  local _, display_path = build_nvim_run_cmd(target_real, pos)

  local create_res = vim.system({
    herdr_bin,
    "tab",
    "create",
    "--workspace",
    workspace_id,
    "--cwd",
    cwd,
    "--label",
    display_path,
    "--env",
    "HERDR_NVIM_SPAWNED=1",
    "--focus",
  }, { text = true }):wait()

  if create_res.code ~= 0 then
    vim.notify("herdr tab create failed: " .. vim.trim(create_res.stderr or ""), vim.log.levels.WARN)
    return
  end

  local ok, data = pcall(vim.json.decode, create_res.stdout or "")
  local pane_id = ok and data and data.result and data.result.root_pane and data.result.root_pane.pane_id
  if type(pane_id) ~= "string" or pane_id == "" then
    vim.notify("herdr tab create returned unexpected output", vim.log.levels.WARN)
    return
  end

  run_nvim_in_pane(pane_id, target_real, pos)
end

local function split_herdr_pane(path, direction, pos)
  local target_real = canonical_path(path)
  if not target_real then
    return
  end

  local cwd = vim.fn.getcwd()
  local split_res = vim.system({
    herdr_bin,
    "pane",
    "split",
    "--current",
    "--direction",
    direction,
    "--cwd",
    cwd,
    "--env",
    "HERDR_NVIM_SPAWNED=1",
    "--env",
    "HERDR_NVIM_PANE_SPLIT=1",
    "--focus",
  }, { text = true }):wait()

  if split_res.code ~= 0 then
    vim.notify("herdr pane split failed: " .. vim.trim(split_res.stderr or ""), vim.log.levels.WARN)
    return
  end

  local ok, data = pcall(vim.json.decode, split_res.stdout or "")
  local pane_id = ok and data and data.result and data.result.pane and data.result.pane.pane_id
  if type(pane_id) ~= "string" or pane_id == "" then
    vim.notify("herdr pane split returned unexpected output", vim.log.levels.WARN)
    return
  end

  run_nvim_in_pane(pane_id, target_real, pos)
end

local function focus_or_create_herdr_tab(path, pos)
  local target_real = canonical_path(path)
  if not target_real then
    return
  end
  if focus_existing_herdr_tab(target_real, pos) then
    return
  end
  create_herdr_tab(target_real, pos)
end

local function resolve_picker_item_path(item)
  if not item then
    return nil
  end
  if item.buf and vim.api.nvim_buf_is_valid(item.buf) then
    if vim.bo[item.buf].buftype ~= "" or vim.api.nvim_buf_get_name(item.buf) == "" then
      return nil
    end
  end
  if not item.file or item.file == "" then
    return nil
  end
  if item.cwd and not vim.startswith(item.file, "/") then
    return vim.fs.joinpath(item.cwd, item.file)
  end
  return Snacks.picker.util.path(item) or item.file
end

if not is_pane_split then
  probe_initial_tab_label()

  local augroup = vim.api.nvim_create_augroup("herdr_tab_registry", { clear = true })

  vim.api.nvim_create_autocmd({ "VimEnter", "BufEnter" }, {
    group = augroup,
    callback = function()
      local win = vim.api.nvim_get_current_win()
      local buf = vim.api.nvim_win_get_buf(win)
      update_governed_state(buf, win)
    end,
  })

  vim.api.nvim_create_autocmd("BufFilePost", {
    group = augroup,
    callback = function(ev)
      if not is_real_file_buf(ev.buf) then
        return
      end
      for _, win in ipairs(vim.api.nvim_tabpage_list_wins(0)) do
        if vim.api.nvim_win_get_config(win).relative == "" and vim.api.nvim_win_get_buf(win) == ev.buf then
          update_governed_state(ev.buf, win)
          return
        end
      end
      if ev.buf == state.governed_buf then
        update_governed_state(ev.buf, nil)
      end
    end,
  })

  vim.api.nvim_create_autocmd("DirChanged", {
    group = augroup,
    callback = function()
      local win, _, path = find_governed_window()
      if path then
        sync_herdr_tab_label(display_filename(path, win))
      elseif state.governed_file then
        sync_herdr_tab_label(display_filename(state.governed_file, nil))
      end
    end,
  })

  vim.api.nvim_create_autocmd("VimLeavePre", {
    group = augroup,
    callback = function()
      pcall(uv.fs_unlink, state_file)
      if not is_spawned
        and state.initial_tab_label
        and state.last_tab_label
        and state.last_tab_label ~= state.initial_tab_label
      then
        vim.system({ herdr_bin, "tab", "rename", tab_id, state.initial_tab_label }):wait()
      end
    end,
  })
end

if is_spawned then
  return {
    {
      "nvim-tree/nvim-tree.lua",
      optional = true,
      cond = false,
    },
    {
      "folke/snacks.nvim",
      optional = true,
      cond = false,
    },
  }
end

local function confirm_picker_item(picker, item, action)
  local confirm = (picker.opts.actions or {}).confirm_close_diff or Snacks.picker.actions.confirm
  return confirm(picker, item, action)
end

local function run_picker_herdr_action(picker, item, action, opts)
  item = item or picker:current()
  if not item or item.dir then
    return
  end

  local path = resolve_picker_item_path(item)
  if not path then
    if item.buf and vim.api.nvim_buf_is_valid(item.buf) then
      return confirm_picker_item(picker, item, action)
    end
    return
  end

  if vim.fn.isdirectory(path) == 1 then
    return
  end

  local target_real = canonical_path(path)
  if opts and opts.fallback_if_governed then
    local governed = get_governed_file(picker.main)
    if not governed or governed == target_real then
      return confirm_picker_item(picker, item, action)
    end
  end

  local pos = item.pos
  picker:norm(function()
    picker:close()
    opts.on_file(target_real, pos)
  end)
end

return {
  {
    "nvim-tree/nvim-tree.lua",
    optional = true,
    opts = function(_, opts)
      local prev_on_attach = opts.on_attach
      opts.on_attach = function(bufnr)
        local api = require("nvim-tree.api")
        if prev_on_attach then
          prev_on_attach(bufnr)
        else
          api.config.mappings.default_on_attach(bufnr)
        end

        local open_in_place_cb
        for _, map in ipairs(vim.api.nvim_buf_get_keymap(bufnr, "n")) do
          if (map.lhs == "<CR>" or map.lhs == "\r") and type(map.callback) == "function" then
            open_in_place_cb = map.callback
            break
          end
        end

        local function open_in_place()
          if open_in_place_cb then
            open_in_place_cb()
          else
            api.node.open.edit()
          end
        end

        local function resolve_tree_file_node()
          local node = api.tree.get_node_under_cursor()
          if not node then
            return nil
          end

          local path = node.link_to or node.absolute_path
          if node.type == "directory" or (path and vim.fn.isdirectory(path) == 1) then
            open_in_place()
            return nil
          end
          if node.type ~= "file" and node.type ~= "link" then
            return nil
          end
          if not path or path == "" then
            return nil
          end
          return path
        end

        local function open_in_herdr_tab()
          local path = resolve_tree_file_node()
          if not path then
            return
          end

          local target_real = canonical_path(path)
          local governed = get_governed_file()
          if not governed or governed == target_real then
            open_in_place()
            return
          end

          focus_or_create_herdr_tab(target_real)
        end

        local function split_in_herdr_pane(direction)
          local path = resolve_tree_file_node()
          if not path then
            return
          end

          split_herdr_pane(path, direction)
        end

        local function tree_map_opts(desc)
          return {
            desc = "nvim-tree: " .. desc,
            buffer = bufnr,
            noremap = true,
            silent = true,
            nowait = true,
          }
        end
        vim.keymap.set("n", "<C-t>", open_in_herdr_tab, tree_map_opts("Open in Herdr tab"))
        vim.keymap.set("n", "t", open_in_herdr_tab, tree_map_opts("Open in Herdr tab"))
        vim.keymap.set("n", "<C-v>", function()
          split_in_herdr_pane("right")
        end, tree_map_opts("Split right in Herdr pane"))
        vim.keymap.set("n", "<C-x>", function()
          split_in_herdr_pane("down")
        end, tree_map_opts("Split down in Herdr pane"))
      end
      return opts
    end,
  },
  {
    "folke/snacks.nvim",
    optional = true,
    opts = {
      picker = {
        win = {
          input = {
            keys = {
              ["<c-t>"] = { "herdr_open_tab", mode = { "n", "i" } },
              ["<c-v>"] = { "herdr_split_right", mode = { "n", "i" } },
              ["<c-s>"] = { "herdr_split_down", mode = { "n", "i" } },
            },
          },
          list = {
            keys = {
              ["<c-t>"] = "herdr_open_tab",
              ["<c-v>"] = "herdr_split_right",
              ["<c-s>"] = "herdr_split_down",
            },
          },
        },
        actions = {
          herdr_open_tab = function(picker, item, action)
            return run_picker_herdr_action(picker, item, action, {
              fallback_if_governed = true,
              on_file = focus_or_create_herdr_tab,
            })
          end,
          herdr_split_right = function(picker, item, action)
            return run_picker_herdr_action(picker, item, action, {
              on_file = function(target_real, pos)
                split_herdr_pane(target_real, "right", pos)
              end,
            })
          end,
          herdr_split_down = function(picker, item, action)
            return run_picker_herdr_action(picker, item, action, {
              on_file = function(target_real, pos)
                split_herdr_pane(target_real, "down", pos)
              end,
            })
          end,
        },
      },
    },
  },
}

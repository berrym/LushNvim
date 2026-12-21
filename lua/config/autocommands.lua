local augroup = vim.api.nvim_create_augroup
local autocmd = vim.api.nvim_create_autocmd
local utils = require("config.utils")
local user_config = utils.get_user_config()
local group = user_config.autocommands or {}
local plugin = user_config.enable_plugins or {}

-- Clear stale search highlights on startup (from shada/session restore)
autocmd("VimEnter", {
  group = augroup("clear_hlsearch", { clear = true }),
  callback = function()
    vim.cmd.nohlsearch()
  end,
})

-- Removes any trailing whitespace when saving a file
-- Updates: a few seconds after the start, say so when the repository has
-- new commits or the plugins are not at the lock file commits. It changes
-- nothing; `updates = { check = false }` in the user config turns it off.
autocmd("VimEnter", {
  group = augroup("LushUpdateCheck", { clear = true }),
  once = true,
  callback = function()
    vim.defer_fn(function()
      require("lush.update").check()
    end, 3000)
  end,
})

if utils.enabled(group, "whitespace_cleanup") then
  autocmd("BufWritePre", {
    desc = "remove trailing whitespace on save",
    group = augroup("remove trailing whitespace", { clear = true }),
    pattern = "*",
    command = [[%s/\s\+$//e]],
  })
end

-- remembers file state, such as cursor position and any folds
if utils.enabled(group, "remember_file_state") then
  local remember_group = augroup("remember file state", { clear = true })
  autocmd("BufWinLeave", {
    desc = "remember file state",
    group = remember_group,
    pattern = "*.*",
    callback = function(args)
      -- mkview saves the current window's view of the current buffer, so it
      -- only makes sense when the buffer this event is about is the one in
      -- the current window. That is not the case when a hidden buffer is
      -- deleted with nvim_buf_delete (e.g. diff_cleanup below), where the
      -- event fires with focus still on another buffer and mkview raises
      -- E32 against a nameless one. Also skip scratch buffers with
      -- file-like names, such as claudecode's diff buffers.
      if
        vim.api.nvim_get_current_buf() == args.buf
        and vim.bo[args.buf].buftype == ""
        and vim.fn.filereadable(args.file) == 1
      then
        vim.cmd("mkview")
      end
    end,
  })
  autocmd("BufWinEnter", {
    desc = "remember file state",
    group = remember_group,
    pattern = "*.*",
    command = "silent! loadview",
  })
end

-- gives you a notification upon saving a session
if utils.enabled(group, "session_saved_notification") then
  autocmd("User", {
    desc = "notify session saved",
    group = augroup("session save", { clear = true }),
    pattern = "PersistedSavePost",
    callback = function()
      utils.notify_info("Session Saved")
    end,
  })
end

-- enables coloring hexcodes and color names in css, jsx, etc.
if utils.enabled(group, "css_colorizer") and utils.enabled(plugin, "colorizer") then
  autocmd("FileType", {
    desc = "activate colorizer",
    pattern = { "css", "scss", "html", "xml", "svg", "js", "jsx", "ts", "tsx", "php", "vue" },
    group = augroup("colorizer", { clear = true }),
    callback = function()
      require("colorizer").attach_to_buffer(0, {
        mode = "background",
        css = true,
      })
    end,
  })
end

-- disables autocomplete in some filetypes (blink.cmp)
if utils.enabled(group, "cmp") and utils.enabled(plugin, "cmp") then
  autocmd("FileType", {
    desc = "disable completion in certain filetypes",
    pattern = { "gitcommit", "gitrebase", "text" },
    group = augroup("cmp_disable", { clear = true }),
    callback = function()
      vim.b.completion = false
    end,
  })
end

-- ══════════════════════════════════════════════════════════════════════════════
-- Layout Helpers (used by multiple autocommands below)
-- ══════════════════════════════════════════════════════════════════════════════

local sidebar_filetypes = {
  ["neo-tree"] = true,
  ["Trouble"] = true,
  ["qf"] = true,
  ["help"] = true,
  ["snacks_terminal"] = true,
  ["dapui_scopes"] = true,
  ["dapui_breakpoints"] = true,
  ["dapui_stacks"] = true,
  ["dapui_watches"] = true,
  ["dapui_console"] = true,
  ["dap-repl"] = true,
  ["neotest-summary"] = true,
  ["neotest-output-panel"] = true,
}

local function is_sidebar_win(win)
  if not vim.api.nvim_win_is_valid(win) then
    return true
  end
  local cfg = vim.api.nvim_win_get_config(win)
  if cfg.relative and cfg.relative ~= "" then
    return true
  end
  local buf = vim.api.nvim_win_get_buf(win)
  return vim.bo[buf].buftype == "terminal" or sidebar_filetypes[vim.bo[buf].filetype] or false
end

-- Shared flag used by layout_guardian to stand down while diff_cleanup is
-- actively reclaiming windows. Without this, WinClosed events fired during
-- cleanup can cause ensure_editor_window to create spurious scratch buffers.
-- Declared here (early) so both layout_guardian and diff_cleanup can close
-- over it — they are defined at very different points in this file.
local _cleanup_running = false

-- Find or create a single reusable scratch buffer (prevents [No Name] proliferation)
local function get_scratch_buf()
  for _, buf in ipairs(vim.api.nvim_list_bufs()) do
    if
      vim.api.nvim_buf_is_valid(buf)
      and vim.api.nvim_buf_get_name(buf) == ""
      and not vim.bo[buf].modified
      and vim.bo[buf].buftype == ""
      and vim.bo[buf].buflisted
    then
      local lines = vim.api.nvim_buf_get_lines(buf, 0, -1, false)
      if #lines <= 1 and (lines[1] or "") == "" then
        return buf
      end
    end
  end
  return vim.api.nvim_create_buf(true, false)
end

local function count_real_wins()
  local n = 0
  for _, win in ipairs(vim.api.nvim_tabpage_list_wins(0)) do
    if not is_sidebar_win(win) then
      n = n + 1
    end
  end
  return n
end

local _ensuring_editor = false
local function ensure_editor_window()
  if _ensuring_editor then
    return
  end
  if count_real_wins() > 0 then
    return
  end
  _ensuring_editor = true
  local wins = vim.api.nvim_tabpage_list_wins(0)
  if #wins == 0 then
    _ensuring_editor = false
    return
  end
  -- Prefer non-floating, non-neo-tree, non-terminal window to show scratch
  for _, win in ipairs(wins) do
    if vim.api.nvim_win_is_valid(win) then
      local cfg = vim.api.nvim_win_get_config(win)
      if not cfg.relative or cfg.relative == "" then
        local buf = vim.api.nvim_win_get_buf(win)
        if vim.bo[buf].filetype ~= "neo-tree" and vim.bo[buf].buftype ~= "terminal" then
          vim.api.nvim_win_set_buf(win, get_scratch_buf())
          _ensuring_editor = false
          return
        end
      end
    end
  end
  -- Fallback: split from first available non-floating window (creates new window)
  for _, win in ipairs(wins) do
    if vim.api.nvim_win_is_valid(win) then
      local cfg = vim.api.nvim_win_get_config(win)
      if not cfg.relative or cfg.relative == "" then
        vim.api.nvim_set_current_win(win)
        vim.cmd("botright vsplit")
        vim.api.nvim_win_set_buf(0, get_scratch_buf())
        _ensuring_editor = false
        return
      end
    end
  end
  _ensuring_editor = false
end

-- Neo-tree position guard: snap the tree back to vim.g.lush_neotree_position
-- if it drifts (e.g. an accidental <C-w>L while neo-tree was focused, or a
-- side-effect from another plugin). The keymaps in keybindings.lua update
-- vim.g.lush_neotree_position when the user explicitly picks a side, so this
-- guard never undoes intentional moves.
autocmd({ "WinNew", "WinClosed", "BufWinEnter" }, {
  group = augroup("neotree_position_guard", { clear = true }),
  callback = function()
    vim.schedule(function()
      -- Stand down while the Claude layer is rearranging windows (it relocates
      -- neo-tree itself and keeps vim.g.lush_neotree_position in sync).
      if vim.g.lush_claude_busy then
        return
      end
      local intended = vim.g.lush_neotree_position or "left"
      -- Only enforce side when the user's intent is left or right.
      -- "current" (fullscreen) and "float" placements are left alone.
      if intended ~= "left" and intended ~= "right" then
        return
      end
      for _, win in ipairs(vim.api.nvim_tabpage_list_wins(0)) do
        if vim.api.nvim_win_is_valid(win) then
          local buf = vim.api.nvim_win_get_buf(win)
          if vim.bo[buf].filetype == "neo-tree" then
            local cfg = vim.api.nvim_win_get_config(win)
            -- Skip floating tree windows (Neotree reveal float).
            if cfg.relative and cfg.relative ~= "" then
              return
            end
            local col = vim.api.nvim_win_get_position(win)[2]
            local total = vim.o.columns
            local on_left = col == 0
            local on_right = col > total / 2
            if (intended == "left" and not on_left) or (intended == "right" and not on_right) then
              -- Move the window; do not close and reopen the tree. Neo-tree
              -- rebuilds its tree asynchronously after a reopen, and an event
              -- that lands in between (a burst of new windows, as when the
              -- debugger UI opens) makes it use the old, deleted buffer:
              -- "neo-tree-follow error ... Invalid 'win'".
              -- The tree gets its configured width back, and every other
              -- side column keeps the width it had (the top window of a
              -- column sets it for the whole column; bottom strips adapt).
              local ok_nt, neotree = pcall(require, "neo-tree")
              local width = ok_nt and tonumber(vim.tbl_get(neotree, "config", "window", "width"))
                or vim.api.nvim_win_get_width(win)
              local top_row = vim.api.nvim_win_get_position(win)[1]
              local columns = {}
              for _, other in ipairs(vim.api.nvim_tabpage_list_wins(0)) do
                local floating = vim.api.nvim_win_get_config(other).relative ~= ""
                if other ~= win and not floating and is_sidebar_win(other) then
                  local pos = vim.api.nvim_win_get_position(other)
                  if pos[1] == top_row then
                    columns[#columns + 1] =
                      { win = other, col = pos[2], width = vim.api.nvim_win_get_width(other) }
                  end
                end
              end
              table.sort(columns, function(a, b)
                return a.col < b.col
              end)
              local equalalways = vim.o.equalalways
              vim.o.equalalways = false
              pcall(vim.api.nvim_win_call, win, function()
                vim.cmd("wincmd " .. (intended == "left" and "H" or "L"))
              end)
              pcall(vim.api.nvim_win_set_width, win, width)
              for _, column in ipairs(columns) do
                pcall(vim.api.nvim_win_set_width, column.win, column.width)
              end
              vim.o.equalalways = equalalways
              utils.lower_bottom_windows()
            end
            return
          end
        end
      end
    end)
  end,
})

-- Trouble: close and show scratch instead of quitting nvim
autocmd("BufEnter", {
  group = augroup("TroubleClose", { clear = true }),
  callback = function()
    local layout = vim.fn.winlayout()
    if
      layout[1] == "leaf"
      and vim.bo[vim.api.nvim_win_get_buf(layout[2])].filetype == "Trouble"
      and layout[3] == nil
    then
      vim.schedule(function()
        pcall(vim.cmd, "Trouble close")
        ensure_editor_window()
      end)
    end
  end,
})

-- Filetype-specific indentation overrides. Built-in nvim ftplugins handle
-- many of these for us — entries below are only present when nvim's
-- ftplugin doesn't set indentation OR we want to override its defaults.
--
-- Verified May 2026 against nvim 0.12 runtime/ftplugin:
--   - python, rust, yaml, markdown: built-in ftplugin already sets indent
--     (removed from this table, trust the built-in)
--   - go, makefile, gitcommit, etc.: also handled by built-in ftplugins
--   - lua, c, cpp, javascript, typescript, html, css: NO built-in indent,
--     listed here because our project conventions need them
local indent_config = {
  [2] = { "lua", "css", "html", "javascript", "typescript", "scss", "xml", "xhtml", "ruby" },
  [4] = { "c", "cpp", "objc", "objcpp", "cuda", "proto", "toml", "java" },
}

autocmd("FileType", {
  group = augroup("setIndent", { clear = true }),
  pattern = vim.iter(vim.tbl_values(indent_config)):flatten():totable(),
  callback = function()
    local ft = vim.bo.filetype
    for width, filetypes in pairs(indent_config) do
      if vim.tbl_contains(filetypes, ft) then
        vim.opt_local.shiftwidth = width
        vim.opt_local.tabstop = width
        vim.opt_local.softtabstop = width
        vim.opt_local.expandtab = true
        return
      end
    end
  end,
})

-- Prose-friendly options for markdown / text / help / man buffers. Code
-- filetypes keep wrap=false (the global default); only prose-y filetypes
-- get soft-wrap + linebreak so paragraphs flow without breaking mid-word.
autocmd("FileType", {
  group = augroup("prose_options", { clear = true }),
  pattern = { "markdown", "text", "help", "man", "gitcommit" },
  callback = function()
    vim.opt_local.wrap = true
    vim.opt_local.linebreak = true
    vim.opt_local.breakindent = true
    -- Don't show character-position colorcolumn for prose.
    vim.opt_local.colorcolumn = ""
  end,
})

-- Format on save (opt-in). Triggers vim.lsp.buf.format on BufWritePre when
-- the buffer has an LSP client that supports formatting. Default is false in
-- user.config — flip on if you want surprise-free formatting on every write.
if utils.enabled(group, "format_on_save") then
  autocmd("BufWritePre", {
    desc = "Format buffer via LSP before write",
    group = augroup("format_on_save", { clear = true }),
    pattern = "*",
    callback = function(args)
      local buf = args.buf
      -- Skip if no client supports formatting; vim.lsp.buf.format silently
      -- no-ops in that case, but the explicit check avoids the autocmd
      -- doing any work for unsupported filetypes.
      local has_formatter = false
      for _, client in ipairs(vim.lsp.get_clients({ bufnr = buf })) do
        if client:supports_method("textDocument/formatting", { bufnr = buf }) then
          has_formatter = true
          break
        end
      end
      if has_formatter then
        pcall(vim.lsp.buf.format, { bufnr = buf, async = false })
      end
    end,
  })
end

-- Auto-reload buffers when files change externally
if utils.enabled(group, "auto_reload") then
  local auto_reload_group = augroup("auto_reload", { clear = true })
  autocmd({ "FocusGained", "BufEnter", "CursorHold", "CursorHoldI" }, {
    desc = "Check for external file changes",
    group = auto_reload_group,
    pattern = "*",
    callback = function()
      if vim.fn.getcmdwintype() == "" then
        vim.cmd("checktime")
      end
    end,
  })
  autocmd("FileChangedShellPost", {
    desc = "Notify when file changed externally",
    group = auto_reload_group,
    pattern = "*",
    callback = function()
      utils.notify_warn("File changed on disk. Buffer reloaded.", "File Changed")
    end,
  })
end

-- Claude Code auto-reload (more aggressive, for AI-edited files)
if utils.enabled(group, "claude_code_reload") then
  autocmd({ "FocusGained", "BufEnter" }, {
    desc = "Reload buffers when Claude Code edits files",
    group = augroup("claude_code_reload", { clear = true }),
    pattern = "*",
    callback = function()
      if vim.fn.getcmdwintype() == "" and vim.bo.buftype == "" then
        vim.cmd("checktime")
      end
    end,
  })
end

-- Replace autochdir
autocmd("BufWinEnter", {
  group = augroup("autochdir", { clear = true }),
  pattern = "*",
  callback = function()
    local ignoredFT = {
      "gitcommit",
      "NeogitCommitMessage",
      "DiffviewFileHistory",
      "",
    }
    if
      vim.bo.buftype ~= ""
      or not vim.bo.modifiable
      or vim.tbl_contains(ignoredFT, vim.bo.filetype)
      or not (vim.fn.expand("%:p"):find("^/"))
    then
      return
    end

    -- Prefer project root (via vim.fs.root) over raw file directory
    local filepath = vim.fn.expand("%:p")
    local root = vim.fs.root(0, utils.root_markers)
    local dir
    if root and filepath:find(root, 1, true) == 1 then
      dir = root
    else
      dir = vim.fn.expand("%:p:h")
    end
    vim.cmd.cd(vim.fn.fnameescape(dir))
  end,
})

-- ══════════════════════════════════════════════════════════════════════════════
-- Layout Guardian: prevent sidebar-only layouts when last editor window closes
-- ══════════════════════════════════════════════════════════════════════════════

autocmd("WinClosed", {
  group = augroup("layout_guardian", { clear = true }),
  callback = function()
    if _cleanup_running or vim.g.lush_claude_busy then
      return
    end
    vim.schedule(function()
      if _cleanup_running or vim.g.lush_claude_busy then
        return
      end
      ensure_editor_window()
    end)
  end,
})

-- Prevent closing the last real file from terminating nvim.
-- :q on a file → replaces with scratch buffer, nvim stays alive.
-- :q on scratch/empty or dashboard → lets nvim exit normally.
-- :qa, :qall, :wqa, <leader>qq → always exit (they close all windows at once).
autocmd("QuitPre", {
  group = augroup("quit_guardian", { clear = true }),
  callback = function()
    -- Dashboard: user chose quit — let it through
    if vim.bo.filetype == "snacks_dashboard" then
      return
    end
    -- Terminal buffers: don't intercept terminal close
    if vim.bo.buftype == "terminal" then
      return
    end
    -- Scratch/empty unnamed buffer: nothing to protect, let nvim exit
    local buf = vim.api.nvim_get_current_buf()
    if
      vim.api.nvim_buf_get_name(buf) == ""
      and vim.bo[buf].buftype == ""
      and not vim.bo[buf].modified
    then
      local lines = vim.api.nvim_buf_get_lines(buf, 0, -1, false)
      if #lines <= 1 and (lines[1] or "") == "" then
        return
      end
    end
    -- This is a real file in the last (or only) real window — protect it.
    -- Replace with scratch so :q closes the file but nvim stays alive.
    if count_real_wins() <= 1 then
      vim.api.nvim_win_set_buf(0, get_scratch_buf())
      -- Close sidebars gracefully so the user lands on a clean scratch
      -- (they can reopen neo-tree etc. with keybindings)
    end
  end,
})

-- ══════════════════════════════════════════════════════════════════════════════
-- Diff Mode Layout Management + Claude Diff Cleanup
-- ══════════════════════════════════════════════════════════════════════════════
--
-- claudecode.nvim only sets b:claudecode_diff_tab_name on the PROPOSED buffer,
-- not the original file buffer. After claudecode deletes the proposed buffer,
-- that marker is gone. So we track diff participant buffers ourselves via
-- OptionSet and use that list for cleanup instead of relying on the marker.

-- ══════════════════════════════════════════════════════════════════════════════
-- Claude diff layout safety net
--
-- Status as of May 2026: claudecode.nvim is configured with
-- `diff_opts.open_in_new_tab = true` (see after/plugin/claudecode.lua), so
-- Claude diffs land in their own tabpage and the IDE layout in the original
-- tab is bit-perfect throughout the diff. Under that mode this whole system
-- is largely dormant — _pre_diff_bufs collects nothing, no windows get
-- closed, no neo-tree reopen happens.
--
-- It's kept anyway as insurance: if a future claudecode update changes
-- defaults or open_in_new_tab is disabled, the same-tab diff flow would
-- otherwise trash the layout. Audited dead-code by hand; every helper here
-- is wired into the OptionSet/WinClosed/BufEnter chain below.
--
-- :LushLayoutReset / <leader>uR is the user-facing escape hatch.
-- ══════════════════════════════════════════════════════════════════════════════

local _neotree_was_open = false
local _in_claude_diff = false
local _diff_bufs = {} -- {[buf_id] = true} buffers that entered diff mode during a Claude diff
local _cleanup_timer = nil -- debounce timer to prevent event storms
local _pre_diff_bufs = {} -- {buf_id, buf_id, ...} editor buffers that were open before diff started
local _watchdog_timer = nil -- one-shot timer that detects stuck _in_claude_diff state

local function neotree_is_visible()
  local ok, manager = pcall(require, "neo-tree.sources.manager")
  if not ok then
    return false
  end
  local ok2, state = pcall(manager.get_state, "filesystem")
  if not ok2 or not state then
    return false
  end
  return state.winid and vim.api.nvim_win_is_valid(state.winid)
end

local function any_diff_windows()
  for _, win in ipairs(vim.api.nvim_tabpage_list_wins(0)) do
    if vim.api.nvim_win_is_valid(win) and vim.wo[win].diff then
      return true
    end
  end
  return false
end

local function is_claude_diff_buf(buf)
  if not vim.api.nvim_buf_is_valid(buf) then
    return false
  end
  local ok, val = pcall(vim.api.nvim_buf_get_var, buf, "claudecode_diff_tab_name")
  return ok and val ~= nil
end

local function is_empty_unnamed_buf(buf)
  if not vim.api.nvim_buf_is_valid(buf) then
    return false
  end
  if vim.api.nvim_buf_get_name(buf) ~= "" then
    return false
  end
  if vim.bo[buf].buftype ~= "" then
    return false
  end
  if vim.bo[buf].modified then
    return false
  end
  local lines = vim.api.nvim_buf_get_lines(buf, 0, -1, false)
  return #lines <= 1 and (lines[1] or "") == ""
end

local function is_claude_terminal(buf)
  if not (vim.api.nvim_buf_is_valid(buf) and vim.bo[buf].buftype == "terminal") then
    return false
  end
  -- External mode: Claude runs outside Neovim, so no terminal buffer here is
  -- ever Claude's (and the name fallback below must not claim a shell that
  -- merely has "claude" in its path).
  if not utils.enabled(plugin, "claudecode_terminal") then
    return false
  end
  -- Prefer the plugin's active-terminal API; fall back to the buffer name
  -- (the provider stops tracking a terminal once our layer takes over its
  -- window, so the name match remains the reliable signal in that case).
  local ok, term = pcall(require, "claudecode.terminal")
  if ok and type(term.get_active_terminal_bufnr) == "function" then
    if term.get_active_terminal_bufnr() == buf then
      return true
    end
  end
  return vim.api.nvim_buf_get_name(buf):lower():match("claude") ~= nil
end

-- Anchor the currently-focused Claude terminal to the prompt at the bottom and
-- enter Terminal-Job (insert) mode, so the user can type a reply immediately
-- without first scrolling down or pressing i. startinsert pins the viewport to
-- the streaming prompt; the explicit cursor move covers the case where the
-- terminal was left scrolled up in Terminal-Normal mode. No-op unless the
-- focused window is the Claude terminal.
local function anchor_claude_terminal()
  local win = vim.api.nvim_get_current_win()
  if not vim.api.nvim_win_is_valid(win) then
    return
  end
  local buf = vim.api.nvim_win_get_buf(win)
  if not is_claude_terminal(buf) then
    return
  end
  pcall(vim.api.nvim_win_set_cursor, win, { vim.api.nvim_buf_line_count(buf), 0 })
  if vim.api.nvim_get_mode().mode ~= "t" then
    vim.cmd.startinsert()
  end
end

local function focus_claude_terminal()
  for _, win in ipairs(vim.api.nvim_tabpage_list_wins(0)) do
    if vim.api.nvim_win_is_valid(win) and is_claude_terminal(vim.api.nvim_win_get_buf(win)) then
      pcall(vim.api.nvim_set_current_win, win)
      -- Scroll to the prompt + enter insert mode once the window switch settles
      -- (belt-and-suspenders with the WinEnter autocmd, which also fires here).
      vim.schedule(anchor_claude_terminal)
      return true
    end
  end
  return false
end

-- Clear every bit of diff/layout tracking state. Called by :LushLayoutReset
-- (user escape hatch) and by the watchdog when it detects stuck state.
local function reset_diff_state(notify)
  if _cleanup_timer then
    pcall(function()
      _cleanup_timer:stop()
    end)
  end
  _cleanup_timer = nil
  if _watchdog_timer then
    pcall(function()
      _watchdog_timer:stop()
    end)
  end
  _watchdog_timer = nil
  _in_claude_diff = false
  _diff_bufs = {}
  _pre_diff_bufs = {}
  _neotree_was_open = false
  _cleanup_running = false
  if notify then
    utils.notify_info("Layout state cleared", "LushLayout")
  end
end

-- Watchdog: 10 s after a diff starts, if _in_claude_diff is still true but
-- no windows are in diff mode, the WinClosed/BufEnter safety net missed its
-- cue and state is stuck. Auto-reset and warn the user. Rearms itself as
-- long as diff windows are still visible, so long diff sessions are fine.
local function arm_watchdog()
  if _watchdog_timer then
    pcall(function()
      _watchdog_timer:stop()
    end)
  end
  _watchdog_timer = vim.defer_fn(function()
    _watchdog_timer = nil
    if not _in_claude_diff then
      return
    end
    if any_diff_windows() then
      arm_watchdog()
      return
    end
    utils.notify_warn("Stuck diff state detected — auto-resetting layout", "LushLayout")
    reset_diff_state(false)
  end, 10000)
end

-- Equalize editor windows without disturbing sidebars/terminals: temporarily
-- set winfixwidth/winfixheight on every sidebar & terminal window so that
-- wincmd = only affects the editor area, then restore the previous values.
local function equalize_editor_area()
  local saved = {}
  for _, win in ipairs(vim.api.nvim_tabpage_list_wins(0)) do
    if vim.api.nvim_win_is_valid(win) and is_sidebar_win(win) then
      table.insert(saved, {
        win = win,
        fixw = vim.wo[win].winfixwidth,
        fixh = vim.wo[win].winfixheight,
      })
      vim.wo[win].winfixwidth = true
      vim.wo[win].winfixheight = true
    end
  end
  pcall(vim.cmd, "wincmd =")
  for _, s in ipairs(saved) do
    if vim.api.nvim_win_is_valid(s.win) then
      vim.wo[s.win].winfixwidth = s.fixw
      vim.wo[s.win].winfixheight = s.fixh
    end
  end
end

local function diff_cleanup()
  _cleanup_timer = nil
  if not _in_claude_diff then
    return
  end
  -- Still in an active diff — don't clean up yet
  if any_diff_windows() then
    return
  end

  _cleanup_running = true
  if _watchdog_timer then
    pcall(function()
      _watchdog_timer:stop()
    end)
  end
  _watchdog_timer = nil
  _in_claude_diff = false
  local participant_bufs = _diff_bufs
  _diff_bufs = {}
  local saved_bufs = _pre_diff_bufs
  _pre_diff_bufs = {}

  -- 1. Turn off diff mode on any remaining windows
  for _, win in ipairs(vim.api.nvim_tabpage_list_wins(0)) do
    if vim.api.nvim_win_is_valid(win) and vim.wo[win].diff then
      vim.api.nvim_win_call(win, function()
        vim.cmd("diffoff")
      end)
    end
  end

  -- 2. Collect diff/stale windows to reclaim (NOT terminal/sidebar).
  -- These windows are already positioned correctly within the IDE layout
  -- (between sidebars/terminal), so reusing them keeps everything stable.
  local reclaimable = {}
  for _, win in ipairs(vim.api.nvim_tabpage_list_wins(0)) do
    if vim.api.nvim_win_is_valid(win) and not is_sidebar_win(win) then
      local buf = vim.api.nvim_win_get_buf(win)
      if vim.bo[buf].buftype ~= "terminal" then
        if participant_bufs[buf] or is_claude_diff_buf(buf) or is_empty_unnamed_buf(buf) then
          table.insert(reclaimable, win)
        end
      end
    end
  end

  -- 3. Build restore list: valid, loaded, non-diff pre-diff buffers
  local restore_bufs = {}
  for _, buf in ipairs(saved_bufs) do
    if
      vim.api.nvim_buf_is_valid(buf)
      and vim.api.nvim_buf_is_loaded(buf)
      and not participant_bufs[buf]
      and not is_claude_diff_buf(buf)
    then
      table.insert(restore_bufs, buf)
    end
  end

  -- 4. Restore pre-diff buffers into reclaimable windows, close extras
  local ri = 1
  for _, win in ipairs(reclaimable) do
    if vim.api.nvim_win_is_valid(win) then
      if ri <= #restore_bufs then
        vim.api.nvim_win_set_buf(win, restore_bufs[ri])
        ri = ri + 1
      elseif count_real_wins() > 1 then
        pcall(vim.api.nvim_win_close, win, true)
      else
        vim.api.nvim_win_set_buf(win, get_scratch_buf())
      end
    end
  end

  -- 4b. If more pre-diff buffers remain than reclaimable windows had room
  -- for, create vsplits from the first available editor window. The splits
  -- stay within the editor area (between sidebars/terminal) because they
  -- are nested inside the host window's position in the frame layout.
  if ri <= #restore_bufs then
    local host_win = nil
    for _, win in ipairs(vim.api.nvim_tabpage_list_wins(0)) do
      if vim.api.nvim_win_is_valid(win) and not is_sidebar_win(win) then
        local buf = vim.api.nvim_win_get_buf(win)
        if vim.bo[buf].buftype ~= "terminal" then
          host_win = win
          break
        end
      end
    end
    if host_win then
      pcall(vim.api.nvim_set_current_win, host_win)
      while ri <= #restore_bufs do
        local ok = pcall(vim.cmd, "vsplit")
        if not ok then
          break
        end
        vim.api.nvim_win_set_buf(0, restore_bufs[ri])
        ri = ri + 1
      end
    end
  end

  -- 4c. Equalize editor windows without disturbing Claude terminal or
  -- any other sidebar. This ensures the restored buffers share the editor
  -- area evenly rather than being half-and-half from the vsplits above.
  equalize_editor_area()

  -- 5. Delete diff-participant and Claude diff buffers no longer displayed
  for _, buf in ipairs(vim.api.nvim_list_bufs()) do
    if vim.api.nvim_buf_is_valid(buf) and vim.api.nvim_buf_is_loaded(buf) then
      if participant_bufs[buf] or is_claude_diff_buf(buf) then
        local displayed = false
        for _, win in ipairs(vim.api.nvim_tabpage_list_wins(0)) do
          if vim.api.nvim_win_is_valid(win) and vim.api.nvim_win_get_buf(win) == buf then
            displayed = true
            break
          end
        end
        if not displayed then
          pcall(vim.api.nvim_buf_delete, buf, { force = true })
        end
      end
    end
  end

  -- 6. Ensure at least one real editor window
  ensure_editor_window()

  -- 7. Restore neo-tree if it was open before the diff
  if _neotree_was_open then
    _neotree_was_open = false
    pcall(vim.cmd, "Neotree show left")
  end

  -- 8. Return focus to Claude terminal
  focus_claude_terminal()

  -- Release the layout_guardian re-entry guard. If an error was raised mid-
  -- cleanup this never runs; :LushLayoutReset clears it on demand.
  _cleanup_running = false
end

local function schedule_diff_cleanup()
  if not _in_claude_diff then
    return
  end
  -- Debounce: cancel any pending timer and set a new one.
  -- 150ms delay lets claudecode finish its own synchronous cleanup first.
  if _cleanup_timer then
    pcall(function()
      _cleanup_timer:stop()
    end)
  end
  _cleanup_timer = vim.defer_fn(function()
    diff_cleanup()
  end, 150)
end

-- Entering diff mode: track Claude diff participants, hide neo-tree
--
-- CRITICAL TIMING: claudecode.nvim calls diffthis BEFORE setting the
-- b:claudecode_diff_tab_name marker (setup_new_buffer lines 578/588 vs 594).
-- Both OptionSet events fire before the marker exists. A synchronous check
-- would ALWAYS fail. We MUST defer via vim.schedule so the check runs after
-- claudecode finishes setup_new_buffer and the marker is in place.
autocmd("OptionSet", {
  group = augroup("diff_layout", { clear = true }),
  pattern = "diff",
  callback = function()
    local new_val = vim.v.option_new
    if new_val == false or new_val == "0" or new_val == 0 then
      return
    end

    vim.schedule(function()
      -- Scan all windows currently in diff mode for Claude markers
      local claude_diff_found = false
      for _, win in ipairs(vim.api.nvim_tabpage_list_wins(0)) do
        if vim.api.nvim_win_is_valid(win) and vim.wo[win].diff then
          if is_claude_diff_buf(vim.api.nvim_win_get_buf(win)) then
            claude_diff_found = true
            break
          end
        end
      end

      -- Not a Claude diff (e.g. gitsigns diffthis) — ignore
      if not claude_diff_found then
        return
      end

      -- Track ALL buffers currently in diff mode (original + proposed)
      for _, win in ipairs(vim.api.nvim_tabpage_list_wins(0)) do
        if vim.api.nvim_win_is_valid(win) and vim.wo[win].diff then
          _diff_bufs[vim.api.nvim_win_get_buf(win)] = true
        end
      end

      if not _in_claude_diff then
        _in_claude_diff = true
        arm_watchdog()
        -- Save which editor buffers were visible before the diff took over,
        -- and collect their windows so we can close them below.
        _pre_diff_bufs = {}
        local wins_to_close = {}
        for _, win in ipairs(vim.api.nvim_tabpage_list_wins(0)) do
          if
            vim.api.nvim_win_is_valid(win)
            and not is_sidebar_win(win)
            and not vim.wo[win].diff
          then
            local buf = vim.api.nvim_win_get_buf(win)
            if vim.bo[buf].buftype ~= "terminal" and not _diff_bufs[buf] then
              table.insert(_pre_diff_bufs, buf)
              table.insert(wins_to_close, win)
            end
          end
        end
        if neotree_is_visible() then
          _neotree_was_open = true
          pcall(vim.cmd, "Neotree close")
        end
        -- Hide every non-diff editor window so the diffs get the entire
        -- editor area to themselves. The diff windows are guaranteed to
        -- exist (we just detected one above), so the tab can never become
        -- empty from this.
        for _, win in ipairs(wins_to_close) do
          if vim.api.nvim_win_is_valid(win) then
            pcall(vim.api.nvim_win_close, win, false)
          end
        end
        -- Re-equalize remaining diff windows now that the extras are gone
        pcall(vim.cmd, "wincmd =")
        -- Shift focus back to Claude terminal so user can keep typing to Claude
        -- while the diff is visible. Delay lets claudecode finish its own focus
        -- setup before we override it.
        vim.defer_fn(focus_claude_terminal, 150)
      end
    end)
  end,
})

-- Exiting diff mode: clean up when diff windows close
autocmd("WinClosed", {
  group = augroup("diff_cleanup_winclosed", { clear = true }),
  callback = function()
    if not _in_claude_diff then
      return
    end
    schedule_diff_cleanup()
  end,
})

-- Safety net: catch async plugin cleanup that doesn't fire WinClosed
autocmd("BufEnter", {
  group = augroup("diff_cleanup_bufenter", { clear = true }),
  callback = function()
    if not _in_claude_diff then
      return
    end
    if vim.bo.buftype == "terminal" then
      return
    end
    schedule_diff_cleanup()
  end,
})

-- Escape hatch: if the diff layout system gets stuck (state flags out of sync
-- with what's on screen), the user can run :LushLayoutReset or hit <leader>uL
-- to clear all tracking state and land focus on the Claude terminal.
vim.api.nvim_create_user_command("LushLayoutReset", function()
  reset_diff_state(true)
  focus_claude_terminal()
end, { desc = "Reset diff/layout state (recover from flaky layout)" })

-- ══════════════════════════════════════════════════════════════════════════════
-- Claude Terminal Auto-Scroll: enter terminal mode when Claude terminal gains
-- focus so the view anchors to the prompt. Switching away exits terminal mode
-- (normal nvim behavior); switching back re-enters it. Users can still scroll
-- back with <C-\><C-n> without leaving the window — WinEnter won't re-fire.
-- ══════════════════════════════════════════════════════════════════════════════

autocmd("WinEnter", {
  group = augroup("claude_terminal_scroll", { clear = true }),
  callback = function()
    if not is_claude_terminal(vim.api.nvim_get_current_buf()) then
      return
    end
    -- Schedule so layout operations (split, set_buf, resize) fully settle first,
    -- then scroll to the prompt and enter Terminal-Job (insert) mode.
    vim.schedule(anchor_claude_terminal)
  end,
})

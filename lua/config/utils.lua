local M = {}

-- OS detection helpers
M.is_mac = vim.fn.has("macunix") == 1
M.is_linux = vim.fn.has("unix") == 1 and not M.is_mac
M.is_windows = vim.fn.has("win32") == 1

-- Option registry — sister of the keymap registry. Tracks every option
-- LushNvim sets so :LushReload can reset them to defaults before re-applying.
-- Without this, an option you remove from user.config or M.options would
-- linger until restart (vim has no "diff from defaults" API).
local state = require("lush.state")

-- sets main options from options (table), recording each (scope, setting) pair
-- in the registry so :LushReload can reset removed entries.
M.vim_opts = function(options)
  if options == nil then
    return
  end
  for scope, table in pairs(options) do
    for setting, value in pairs(table) do
      vim[scope][setting] = value
      -- Only track scopes that are user-facing (skip wo/bo which are
      -- window/buffer-local and managed by their own lifecycle).
      if scope == "o" or scope == "opt" or scope == "go" or scope == "g" then
        state.tracked_opts[scope .. ":" .. setting] = true
      end
    end
  end
end

-- Reset every tracked option to its default. Called by :LushReload before
-- re-sourcing so removed entries from user.config actually disappear.
M.clear_tracked_opts = function()
  for key in pairs(state.tracked_opts) do
    local scope, setting = key:match("^([^:]+):(.+)$")
    if scope == "g" then
      -- Variables: just unset
      pcall(function()
        vim.g[setting] = nil
      end)
    elseif scope and setting then
      -- Options: `:set name&` restores the built-in default.
      pcall(vim.cmd, "set " .. setting .. "&")
    end
  end
  state.tracked_opts = {}
end

-- check if inside a working git repository
-- Files and directories that mark a project root. Shared by the autochdir in
-- autocommands.lua and by project.nvim (after/plugin/project.lua), so both
-- agree on where a project starts.
M.root_markers = {
  ".git",
  -- Build systems
  "Makefile",
  "CMakeLists.txt",
  "meson.build",
  -- Rust
  "Cargo.toml",
  -- Python
  "pyproject.toml",
  "setup.py",
  "setup.cfg",
  "Pipfile",
  -- Go
  "go.mod",
  -- JavaScript/TypeScript
  "package.json",
  "tsconfig.json",
  -- Java
  "pom.xml",
  "build.gradle",
  "build.gradle.kts",
  -- Ruby
  "Gemfile",
  -- Zig
  "build.zig",
  -- Perl
  "cpanfile",
  "Makefile.PL",
  -- Docker
  "docker-compose.yml",
  "docker-compose.yaml",
  -- General
  ".editorconfig",
}

M.is_git_repo = function()
  local _ = vim.fn.system("git rev-parse --is-inside-work-tree")
  return vim.v.shell_error == 0
end

-- creating new file for alpha nvim buffer
M.create_new_file = function()
  local filename = vim.fn.input("Enter the filename: ")
  if filename ~= "" then
    vim.cmd.edit(filename)
  end
end

-- helper for cmp completion
M.has_words_before = function()
  local line, col = table.unpack(vim.api.nvim_win_get_cursor(0))
  return col ~= 0
    and vim.api.nvim_buf_get_lines(0, line - 1, line, true)[1]:sub(col, col):match("%s") == nil
end

-- Floating tool-terminal helper removed May 2026: replaced by snacks.terminal.
-- See after/plugin/terminal.lua for the gdu/btop wrappers that now use
-- Snacks.terminal.toggle(cmd, { win = { position = "float", ... } }).

-- updates all Mason packages
M.update_mason = function()
  local registry = require("mason-registry")
  registry.refresh()
  registry.update()
  local packages = registry.get_all_packages()
  for _, pkg in ipairs(packages) do
    if pkg:is_installed() then
      pkg:install()
    end
  end
end

-- Pull LushNvim's own repository. Returns true when the pull succeeded.
--
-- git always runs with -C <config dir>. A bare `git pull` acts on whatever
-- repository Neovim's cwd is in, which with autochdir is the project being
-- edited, not the config.
M.pull_config = function(dir)
  dir = dir or vim.fn.stdpath("config")
  local title = "LushUpdate"

  local function git(args)
    local cmd = { "git", "-C", dir }
    vim.list_extend(cmd, args)
    local res = vim.system(cmd, { text = true }):wait()
    return res.code == 0, res.stdout or "", res.stderr or ""
  end

  local is_repo, git_dir = git({ "rev-parse", "--absolute-git-dir" })
  if not is_repo then
    M.notify_warn("The config directory is not a git checkout; skipped git pull.", title)
    return false
  end
  git_dir = vim.trim(git_dir)

  -- Tracked files with uncommitted changes ("XY path" per line).
  local _, status = git({ "status", "--porcelain", "--untracked-files=no" })
  local dirty = {}
  for line in vim.gsplit(status, "\n", { plain = true, trimempty = true }) do
    dirty[#dirty + 1] = line:sub(4)
  end

  if #dirty == 1 and dirty[1] == "lazy-lock.json" then
    -- An earlier update left the lock file modified, and git refuses to pull
    -- over it. Dropping the change loses nothing: lazy rewrites the lock from
    -- the installed plugins as soon as the sync below finishes.
    git({ "checkout", "--", "lazy-lock.json" })
  elseif #dirty > 0 then
    M.notify_warn(
      "Uncommitted changes in the config ("
        .. table.concat(dirty, ", ")
        .. "); skipped git pull.\nCommit or stash them, then run :LushUpdate again.",
      title
    )
    return false
  end

  local ok, out, err = git({ "pull", "--rebase" })
  if not ok then
    -- Never leave the config half-rebased: the next start would load files
    -- with conflict markers in them.
    if vim.uv.fs_stat(git_dir .. "/rebase-merge") or vim.uv.fs_stat(git_dir .. "/rebase-apply") then
      git({ "rebase", "--abort" })
    end
    local detail = vim.trim(err ~= "" and err or out)
    M.notify_warn("git pull failed; the config is unchanged.\n" .. detail, title)
    return false
  end
  return true
end

-- updates everything in LushNvim
M.update_all = function()
  M.notify_info("Pulling latest changes...")
  M.pull_config()
  -- lazy.sync handles plugin updates + treesitter parser recompilation via build = ":TSUpdate"
  require("lazy").sync({ wait = true })
  M.notify_info("Updating Mason packages...")
  M.update_mason()

  -- The lock file is tracked, so an update that moved any plugin leaves it
  -- modified. Left uncommitted, it collides with the same file committed from
  -- another machine.
  local res = vim
    .system(
      { "git", "-C", vim.fn.stdpath("config"), "status", "--porcelain", "--", "lazy-lock.json" },
      { text = true }
    )
    :wait()
  if res.code == 0 and (res.stdout or "") ~= "" then
    M.notify_info(
      "LushNvim updated!\nlazy-lock.json changed: commit and push it so other machines get the same plugin versions."
    )
  else
    M.notify_info("LushNvim updated!")
  end
end

-- get attached lsp servers
M.get_attached_clients = function()
  -- Returns a string with a list of attached LSP clients, including
  -- formatters and linters from null-ls, nvim-lint and formatter.nvim
  local buf_clients = vim.lsp.get_clients({ bufnr = 0 })
  if #buf_clients == 0 then
    return "LSP Inactive"
  end

  local buf_ft = vim.bo.filetype
  local buf_client_names = {}

  -- add client
  for _, client in pairs(buf_clients) do
    if client.name ~= "copilot" and client.name ~= "null-ls" then
      table.insert(buf_client_names, client.name)
    end
  end

  -- Add sources (from null-ls/none-ls)
  local null_ls_s, null_ls = pcall(require, "null-ls")
  if null_ls_s then
    local sources = null_ls.get_sources()
    for _, source in ipairs(sources) do
      if source._validated then
        for ft_name, ft_active in pairs(source.filetypes) do
          if ft_name == buf_ft and ft_active then
            table.insert(buf_client_names, source.name)
          end
        end
      end
    end
  end

  -- Deduplicate client names (O(n) using set)
  local seen = {}
  local unique_client_names = {}
  for _, name in ipairs(buf_client_names) do
    if not seen[name] then
      table.insert(unique_client_names, name)
      seen[name] = true
    end
  end

  local client_names_str = table.concat(unique_client_names, ", ")
  local language_servers = string.format("[%s]", client_names_str)

  return language_servers
end

-- check if attached lsp supports formatting
M.supports_formatting = function()
  local clients = vim.lsp.get_clients()
  for _, client in ipairs(clients) do
    if client.supports_method("textDocument/formatting") then
      return true
    end
  end
  return false
end

-- check if option to disable is active from specified group
M.enabled = function(group, opt)
  return group == nil or group[opt] == nil or group[opt] == true
end

-- ──────────────────────────────────────────────────────────────────────────────
-- Keymap registry — so :LushReload can clear keymaps set by features that are
-- now disabled in user.config. The registry lives in lush.state, which the
-- reload does not clear.
-- ──────────────────────────────────────────────────────────────────────────────
-- Drop-in replacement for vim.keymap.set that records every (mode, lhs) pair
-- in the registry. Buffer-local mappings are skipped (they die with the buf).
-- True once lazy.nvim has loaded the named plugin. after/plugin files use it
-- to skip setup for a plugin that is still waiting on its lazy-load trigger.
M.plugin_loaded = function(name)
  local ok, lazy_config = pcall(require, "lazy.core.config")
  local plugin = ok and lazy_config.plugins[name]
  return plugin ~= nil and plugin ~= false and plugin._.loaded ~= nil
end

-- Run fn once nvim-dap has been set up (after/plugin/dap.lua): now if it
-- already is, otherwise when that file fires `User LushDapSetup`. `key` names
-- the caller, so sourcing its file again replaces the pending callback.
M.on_dap_setup = function(key, fn)
  local aug = vim.api.nvim_create_augroup("lush_dap_setup_" .. key, { clear = true })
  if M.plugin_loaded("nvim-dap") then
    fn()
    return
  end
  vim.api.nvim_create_autocmd("User", {
    group = aug,
    pattern = "LushDapSetup",
    once = true,
    callback = function()
      fn()
    end,
  })
end

-- Move bottom panes (terminals, Claude) below neo-tree, so the tree spans
-- only the top row instead of the full editor height. Used whenever the
-- tree takes its place at the side: when it opens and when it is moved back.
M.lower_bottom_windows = function()
  local prev_win = vim.api.nvim_get_current_win()
  for _, win in ipairs(vim.api.nvim_tabpage_list_wins(0)) do
    if vim.api.nvim_win_is_valid(win) then
      local buf = vim.api.nvim_win_get_buf(win)
      local cfg = vim.api.nvim_win_get_config(win)
      local floating = cfg.relative and cfg.relative ~= ""
      local is_bottom = vim.bo[buf].buftype == "terminal"
        or vim.bo[buf].filetype == "snacks_terminal"
      if not floating and is_bottom then
        local height = vim.api.nvim_win_get_height(win)
        vim.api.nvim_set_current_win(win)
        vim.cmd("wincmd J")
        -- Restore height after moving to full-width bottom
        pcall(vim.api.nvim_win_set_height, win, height)
      end
    end
  end
  if vim.api.nvim_win_is_valid(prev_win) then
    vim.api.nvim_set_current_win(prev_win)
  end
end

-- True while Mason is installing a package.
--
-- Mason refuses to install a package that is already installing, and
-- mason-null-ls and mason-nvim-dap install a missing package without
-- checking for that. Their `automatic_installation` does it straight from
-- setup(), so setup must not run while an install is going: callers use this
-- (or when_mason_idle) to hold it back. Their `ensure_installed` lists are
-- not used at all, see mason_ensure.
M.mason_busy = function()
  if state.mason_installing == nil then
    local ok, registry = pcall(require, "mason-registry")
    if not ok then
      return false
    end
    state.mason_installing = {}
    registry:on("package:install:handle", function(handle)
      local name = handle.package.name
      state.mason_installing[name] = true
      handle:once("closed", function()
        state.mason_installing[name] = nil
      end)
    end)
  end
  return next(state.mason_installing) ~= nil
end

-- lush.state outlives :LushReload, so in a session started before this field
-- existed it is not there.
local function mason_pending(delta)
  state.mason_pending = (state.mason_pending or 0) + delta
end

-- True when Mason is installing nothing and nothing is about to ask it to:
-- nothing waiting for the package list (when_mason_ready, mason_ensure), no
-- setup held back by when_mason_idle. scripts/bootstrap.lua waits for this before it quits.
M.mason_settled = function()
  return not M.mason_busy() and (state.mason_pending or 0) == 0
end

-- Run fn now, or as soon as Mason has no install in progress.
M.when_mason_idle = function(fn)
  if not M.mason_busy() then
    return fn()
  end
  mason_pending(1)
  local timer = assert(vim.uv.new_timer())
  timer:start(
    1000,
    1000,
    vim.schedule_wrap(function()
      if not M.mason_busy() and not timer:is_closing() then
        timer:stop()
        timer:close()
        mason_pending(-1)
        fn()
      end
    end)
  )
end

-- Run fn once Mason's package list is there.
--
-- On a first start the list is still downloading, and a package asked for
-- before it arrives is "not found" and never installed. One
-- registry.refresh() is not enough to wait for it: on a new machine its
-- callback has been seen to come back with the list still empty. So look,
-- and ask again until it is there. After about 20 s (no network) fn runs
-- regardless, so that a setup waiting here still happens.
M.when_mason_ready = function(fn)
  local ok, registry = pcall(require, "mason-registry")
  if not ok then
    return fn()
  end
  M.mason_busy() -- start tracking installs before the first one
  mason_pending(1)
  local attempts = 0
  local function try()
    attempts = attempts + 1
    registry.refresh(vim.schedule_wrap(function()
      local listed, names = pcall(registry.get_all_package_names)
      if (listed and #names > 0) or attempts >= 20 then
        mason_pending(-1)
        fn()
      else
        vim.defer_fn(try, 1000)
      end
    end))
  end
  try()
end

-- Install the Mason packages in `ids` that are neither installed nor being
-- installed. An id is a name or "name@version"; `resolve` (optional) turns a
-- name into the Mason package name, returning nil for one to skip.
--
-- This takes the place of the `ensure_installed` lists of mason-null-ls and
-- mason-nvim-dap. Those install after Mason's package list has been
-- refreshed, which can be seconds after setup() on a first start or with a
-- day-old list, and only then check that the package is not installed.
-- Two setups in that time (:LushReload right after the debugger loaded) both
-- ask for the same package, and the second throws "Package is already
-- installing". Nothing at setup time can tell that a request is on its way,
-- so the check has to sit next to the install, as it does here.
M.mason_ensure = function(ids, resolve)
  local ok, registry = pcall(require, "mason-registry")
  if not ok or #ids == 0 then
    return
  end
  M.when_mason_ready(function()
    local parse = require("mason-core.package").Parse
    for _, id in ipairs(ids) do
      local name, version = parse(id)
      if resolve then
        name = resolve(name)
      end
      local pkg = name and registry.has_package(name) and registry.get_package(name)
      if pkg and not pkg:is_installed() and not pkg:is_installing() then
        M.notify_info("Installing " .. pkg.name, "Mason")
        pkg:install({ version = version }):once(
          "closed",
          vim.schedule_wrap(function()
            if not pkg:is_installed() then
              M.notify_warn(
                "Could not install " .. pkg.name .. "; see :Mason and :MasonLog",
                "Mason"
              )
            end
          end)
        )
      end
    end
  end)
end

M.map = function(mode, lhs, rhs, opts)
  opts = opts or {}
  if not opts.buffer then
    local modes = type(mode) == "table" and mode or { mode }
    for _, m in ipairs(modes) do
      table.insert(state.tracked_keymaps, { mode = m, lhs = lhs })
    end
  end
  vim.keymap.set(mode, lhs, rhs, opts)
end

-- For plugins (snacks.toggle, etc.) that bind keymaps via their own API.
-- Call this immediately after to make the binding reload-aware.
M.track_keymap = function(mode, lhs)
  local modes = type(mode) == "table" and mode or { mode }
  for _, m in ipairs(modes) do
    table.insert(state.tracked_keymaps, { mode = m, lhs = lhs })
  end
end

-- Remove every tracked keymap from vim and reset the registry. Called by
-- :LushReload before re-sourcing so disabled features don't leave stale binds.
M.clear_tracked_keymaps = function()
  for _, km in ipairs(state.tracked_keymaps) do
    pcall(vim.keymap.del, km.mode, km.lhs)
  end
  state.tracked_keymaps = {}
end

-- get user config value (reduces boilerplate in plugin files)
M.get_user_config = function(key)
  local exist, user_config = pcall(require, "user.config")
  if exist and type(user_config) == "table" then
    return key and user_config[key] or user_config
  end
  return {}
end

-- get enable_plugins group from user config
M.get_plugin_group = function()
  return M.get_user_config("enable_plugins")
end

-- Notifications go through vim.notify, so whatever owns it (noice,
-- nvim-notify, the built-in) shows them, and error-level ones reach the
-- error log like any other.
M.notify_info = function(body, header)
  vim.notify(body, vim.log.levels.INFO, { title = header })
end

M.notify_warn = function(body, header)
  vim.notify(body, vim.log.levels.WARN, { title = header })
end

M.notify_error = function(body, header)
  vim.notify(body, vim.log.levels.ERROR, { title = header })
end

M.colors = function(scheme)
  vim.cmd.colorscheme(scheme)
end

-- Swap every window showing `bufnr` to a sibling listed buffer first, then
-- delete. Doing it in this order keeps the editor window alive: vim's own
-- bdelete-on-active-buffer path closes the window in our IDE layout (1 editor
-- + neo-tree sidebar), which trips the layout guardian and equalizes the
-- splits. Pre-swapping avoids that path entirely.
M.safe_close_buffer = function(bufnr)
  bufnr = bufnr or vim.api.nvim_get_current_buf()
  if not vim.api.nvim_buf_is_valid(bufnr) then
    return
  end

  local function pick_alt()
    local alt = vim.fn.bufnr("#")
    if
      alt > 0
      and alt ~= bufnr
      and vim.api.nvim_buf_is_valid(alt)
      and vim.bo[alt].buflisted
      and vim.bo[alt].buftype == ""
    then
      return alt
    end
    for _, b in ipairs(vim.api.nvim_list_bufs()) do
      if
        b ~= bufnr
        and vim.api.nvim_buf_is_valid(b)
        and vim.api.nvim_buf_is_loaded(b)
        and vim.bo[b].buflisted
        and vim.bo[b].buftype == ""
      then
        return b
      end
    end
    return nil
  end

  local alt = pick_alt()
  for _, win in ipairs(vim.api.nvim_list_wins()) do
    if vim.api.nvim_win_is_valid(win) and vim.api.nvim_win_get_buf(win) == bufnr and alt then
      vim.api.nvim_win_set_buf(win, alt)
    end
  end

  pcall(vim.api.nvim_buf_delete, bufnr, { force = true })
end

-- Statusline style selector. Stores the choice and applies it eagerly so the
-- order of after/plugin/lualine.lua vs custom_conf() doesn't matter — mirrors
-- how M.colors applies the colorscheme directly. If lualine isn't loaded yet,
-- styles.apply silently no-ops and after/plugin/lualine.lua picks it up later.
-- Runtime override via :LushStatusline.
local _statusline_choice = nil
M.statusline = function(name)
  _statusline_choice = name
  local ok, styles = pcall(require, "lush.statuslines")
  if ok and type(styles.apply) == "function" then
    pcall(styles.apply, name)
  end
end
M.get_statusline = function()
  return _statusline_choice
end

return M

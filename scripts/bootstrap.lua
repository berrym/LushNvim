-- First-run installer for a machine with empty Neovim data directories.
--
--   nvim --headless -c "luafile scripts/bootstrap.lua"
--
-- Starting Neovim already clones the plugins at the lazy-lock.json commits.
-- The Mason packages and treesitter parsers the config asks for are then
-- installed in the background; this waits for them and prints what happened,
-- so the next start (the smoke test in CI) finds everything in place.
--
-- Exit status: 1 when a plugin is missing or the wait timed out, 0 otherwise.
-- A Mason package or parser that fails to install is reported, not fatal.
--
-- LUSH_BOOTSTRAP_TIMEOUT: seconds to wait in total (default 1500).
-- LUSH_BOOTSTRAP_OUT: file to write the progress lines to instead of stdout.
-- scripts/install.sh uses it to show them without lazy.nvim's clone output.

local timeout_ms = (tonumber(vim.env.LUSH_BOOTSTRAP_TIMEOUT) or 1500) * 1000
local started = vim.uv.now()

local out = io.stdout
if (vim.env.LUSH_BOOTSTRAP_OUT or "") ~= "" then
  out = io.open(vim.env.LUSH_BOOTSTRAP_OUT, "w") or io.stdout
end

local function say(fmt, ...)
  out:write((select("#", ...) > 0 and fmt:format(...) or fmt) .. "\n")
  out:flush()
end

local function finish(code)
  -- No session for whatever directory this ran in.
  pcall(function()
    require("persisted").stop()
  end)
  vim.cmd(code == 0 and "qa!" or "cq!")
end

local function main()
  local utils = require("config.utils")
  local group = utils.get_plugin_group()
  local uc = utils.get_user_config()

  -- Plugins: lazy.nvim installed the missing ones while the config loaded.
  local missing_plugins = {}
  for name, plugin in pairs(require("lazy.core.config").plugins) do
    if plugin._.installed == false then
      missing_plugins[#missing_plugins + 1] = name
    end
  end
  table.sort(missing_plugins)
  local stats = require("lazy").stats()
  say("Plugins: %d in the spec, %d not installed", stats.count, #missing_plugins)
  for _, name in ipairs(missing_plugins) do
    say("  missing  %s", name)
  end

  -- The debugger is lazy-loaded; loading it starts its adapter installs.
  if utils.enabled(group, "dap") then
    pcall(require, "dap")
  end

  -- Mason packages the config asks for.
  local wanted = {}
  local ensure = uc.mason_ensure_installed or {}
  for _, name in ipairs(ensure.null_ls or {}) do
    wanted[#wanted + 1] = name
  end
  local ok_map, dap_map = pcall(require, "mason-nvim-dap.mappings.source")
  for _, name in ipairs(ensure.dap or {}) do
    wanted[#wanted + 1] = ok_map and dap_map.nvim_dap_to_package[name] or name
  end

  local ok_registry, registry = pcall(require, "mason-registry")
  local failed = {}
  if ok_registry then
    registry:on("package:install:failed", function(pkg)
      failed[pkg.name] = true
    end)
  end

  local parsers = utils.enabled(group, "treesitter") and uc.treesitter_ensure_installed or {}
  local function missing_parsers()
    local ok, ts = pcall(require, "nvim-treesitter")
    if not ok then
      return {}
    end
    local have = {}
    for _, lang in ipairs(ts.get_installed()) do
      have[lang] = true
    end
    return vim.tbl_filter(function(lang)
      return not have[lang]
    end, parsers)
  end

  local function pending_packages()
    if not ok_registry then
      return {}
    end
    return vim.tbl_filter(function(name)
      return not failed[name] and not registry.is_installed(name)
    end, wanted)
  end

  -- A package counts as installed from the moment its directory is there,
  -- which is before Mason has linked it and closed the install. Quitting in
  -- between aborts it. Installs outside `wanted` (what the null-ls sources
  -- of the user config need) may also still be running, or only start once
  -- the others are done. So besides the packages, wait until Mason has
  -- nothing running and nothing on its way.
  local function mason_settled()
    return not ok_registry or utils.mason_settled()
  end

  say("Waiting for %d Mason packages and %d treesitter parsers", #wanted, #parsers)

  -- Parser builds report no failure event, so stop waiting for them once
  -- their number has not moved for a while.
  local parser_count, parser_changed = -1, vim.uv.now()
  local last_report = 0
  local timer = assert(vim.uv.new_timer())
  timer:start(
    3000,
    2000,
    vim.schedule_wrap(function()
      local packages = pending_packages()
      local settled = mason_settled()
      local langs = missing_parsers()
      local now = vim.uv.now()
      if #langs ~= parser_count then
        parser_count, parser_changed = #langs, now
      end
      local parsers_done = #langs == 0 or now - parser_changed > 120000
      local timed_out = now - started > timeout_ms

      if now - last_report >= 30000 then
        last_report = now
        say(
          "  %3d s: %d packages and %d parsers to go%s",
          (now - started) / 1000,
          #packages,
          #langs,
          (#packages == 0 and not settled) and ", Mason is still installing" or ""
        )
      end
      if not ((#packages == 0 and settled and parsers_done) or timed_out) then
        return
      end
      timer:stop()
      timer:close()

      local failed_names = vim.tbl_keys(failed)
      table.sort(failed_names)
      say("")
      say("Mason packages: %d of %d installed", #wanted - #packages - #failed_names, #wanted)
      for _, name in ipairs(failed_names) do
        say("  failed   %s", name)
      end
      for _, name in ipairs(packages) do
        say("  pending  %s", name)
      end
      say("Treesitter parsers: %d of %d installed", #parsers - #langs, #parsers)
      for _, lang in ipairs(langs) do
        say("  missing  %s", lang)
      end
      say("Took %d s", (now - started) / 1000)
      if timed_out then
        say("FAIL: timed out")
      end
      finish((timed_out or #missing_plugins > 0) and 1 or 0)
    end)
  )
end

local ok, err = xpcall(main, debug.traceback)
if not ok then
  say("FAIL: %s", err)
  finish(1)
end

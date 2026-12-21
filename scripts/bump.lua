-- The installing half of :LushBump (lua/lush/update.lua), run in a Neovim
-- of its own:
--
--   nvim --headless -c "luafile scripts/bump.lua"
--
-- It moves every Mason package that has a newer version to that version,
-- then every plugin to its newest commit; lazy.nvim rewrites lazy-lock.json
-- as it does. A package given with a version in the user config
-- ("name@version") is left alone. Treesitter parsers follow in
-- scripts/bootstrap.lua, which has to run afterwards: only a Neovim started
-- with the new plugins knows which parser versions they ask for.
--
-- LUSH_BUMP_REVERT: a JSON file of { "package": "version", ... }. With it,
-- the script only installs those versions and leaves the plugins alone. It
-- is how a bump whose smoke test failed puts the tools back.
--
-- Exit status: 0 when everything went through, 1 otherwise. What was done
-- is printed, one line each.

local started = vim.uv.now()
local timeout_ms = 1500 * 1000

local function say(fmt, ...)
  io.stdout:write((select("#", ...) > 0 and fmt:format(...) or fmt) .. "\n")
  io.stdout:flush()
end

local function finish(code)
  -- No session for whatever directory this ran in.
  pcall(function()
    require("persisted").stop()
  end)
  vim.cmd(code == 0 and "qa!" or "cq!")
end

--- Call fn once `ready()` holds, looking every second.
local function when(ready, fn)
  local timer = assert(vim.uv.new_timer())
  timer:start(
    1000,
    1000,
    vim.schedule_wrap(function()
      if timer:is_closing() then
        return
      end
      local timed_out = vim.uv.now() - started > timeout_ms
      if ready() or timed_out then
        timer:stop()
        timer:close()
        if timed_out then
          say("FAIL: timed out")
          return finish(1)
        end
        local ok, err = xpcall(fn, debug.traceback)
        if not ok then
          say("FAIL: %s", err)
          finish(1)
        end
      end
    end)
  )
end

local function main()
  local utils = require("config.utils")
  local registry = require("mason-registry")
  local failed = 0

  --- Install `version` of a package, unless it is there or on its way.
  local function install(pkg, version)
    local have = pkg:get_installed_version()
    if have == version or pkg:is_installing() then
      return
    end
    say("tool    %s  %s -> %s", pkg.name, tostring(have), version)
    pkg:install({ version = version }, function(success, err)
      if not success then
        failed = failed + 1
        say("FAIL: tool %s: %s", pkg.name, tostring(err))
      end
    end)
  end

  -- Until Mason has been asked for everything, it must not look settled.
  local asked = false

  local revert_file = vim.env.LUSH_BUMP_REVERT or ""
  if revert_file ~= "" then
    local file = assert(io.open(revert_file, "rb"))
    local versions = vim.json.decode(file:read("*a"))
    file:close()
    utils.when_mason_ready(function()
      for name, version in pairs(versions) do
        if registry.has_package(name) then
          install(registry.get_package(name), version)
        end
      end
      asked = true
    end)
    return when(function()
      return asked and utils.mason_settled()
    end, function()
      finish(failed == 0 and 0 or 1)
    end)
  end

  -- Packages the user config pins to a version.
  local pinned = {}
  local parse = require("mason-core.package").Parse
  for _, list in pairs(utils.get_user_config("mason_ensure_installed") or {}) do
    for _, id in ipairs(type(list) == "table" and list or {}) do
      local name, version = parse(id)
      if version then
        pinned[name] = true
      end
    end
  end

  utils.mason_busy() -- start tracking installs before the first one
  -- update() downloads the package list whatever its age; refresh() would
  -- keep one from earlier today, and with it yesterday's versions.
  registry.update(vim.schedule_wrap(function(success)
    if not success then
      failed = failed + 1
      say("FAIL: could not download Mason's package list")
    else
      for _, pkg in ipairs(registry.get_installed_packages()) do
        local ok, latest = pcall(pkg.get_latest_version, pkg)
        if ok and latest and not pinned[pkg.name] then
          install(pkg, latest)
        end
      end
    end
    asked = true
  end))

  when(function()
    return asked and utils.mason_settled()
  end, function()
    -- Plugins last: until here the tools were installed by the Mason this
    -- Neovim started with.
    require("lazy").update({ wait = true, show = false })
    for name, plugin in pairs(require("lazy.core.config").plugins) do
      for _, task in ipairs(plugin._.tasks or {}) do
        if task:has_errors() then
          failed = failed + 1
          say("FAIL: plugin %s: %s", name, vim.trim(task:output(vim.log.levels.ERROR) or ""))
        end
      end
    end
    say("Took %d s", (vim.uv.now() - started) / 1000)
    finish(failed == 0 and 0 or 1)
  end)
end

local ok, err = xpcall(main, debug.traceback)
if not ok then
  say("FAIL: %s", err)
  finish(1)
end

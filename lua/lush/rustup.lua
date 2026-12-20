-- rust-analyzer for the toolchain a project actually uses.
--
-- rust-analyzer is a rustup component, installed per toolchain. The copy on
-- PATH is a rustup proxy that picks the toolchain from the project
-- (rust-toolchain.toml, a directory override, RUSTUP_TOOLCHAIN), so a project
-- pinned to a toolchain without the component gets a server that exits at
-- once. `auto_attach` below is rustaceanvim's `server.auto_attach`: it checks
-- the project's toolchain first, installs what is missing in the background
-- and starts the server when that is done.

local M = {}

local COMPONENT = "rust-analyzer"
local TOOLCHAIN_FILES = { "rust-toolchain.toml", "rust-toolchain" }
local INSTALL_TIMEOUT_MS = 15 * 60 * 1000

-- Per project (key: the directory holding the toolchain file, else the
-- buffer's directory): "installing" or "failed". Nothing is kept for a
-- project that works; the check is a few milliseconds.
local state = {}
-- key -> buffers to attach once the install finishes
local waiting = {}

local function notify(msg, level)
  vim.notify(msg, level, { title = "Rust" })
end

-- Never let a rustup query install a toolchain on its own: that is a large
-- download and the check below runs synchronously.
local function rustup(args, dir, opts, on_exit)
  local cmd = vim.list_extend({ "rustup" }, args)
  opts = vim.tbl_extend("force", {
    cwd = dir,
    text = true,
    env = { RUSTUP_AUTO_INSTALL = "0" },
  }, opts or {})
  return vim.system(cmd, opts, on_exit)
end

-- True when the rust-analyzer on PATH is rustup's proxy, not a standalone
-- build (Mason, a distro package).
local function is_rustup_proxy()
  local ra, ru = vim.fn.exepath(COMPONENT), vim.fn.exepath("rustup")
  if ra == "" or ru == "" then
    return false
  end
  if vim.fs.dirname(ra) == vim.fs.dirname(ru) then
    return true
  end
  local real = vim.uv.fs_realpath(ra)
  return real ~= nil and vim.fs.basename(real):match("^rustup") ~= nil
end

local function trim(text)
  return vim.trim(text or "")
end

local function explain_failure(dir, failed_cmd, result)
  -- rustup's progress lines are noise here; keep what it calls an error
  local reason = trim(result.stderr)
  local errors = vim.tbl_filter(function(line)
    return line:match("^error") ~= nil
  end, vim.split(reason, "\n", { trimempty = true }))
  if #errors > 0 then
    reason = table.concat(errors, "\n")
  end
  if result.code == 124 then
    reason = "timed out after " .. (INSTALL_TIMEOUT_MS / 60000) .. " minutes"
  elseif reason == "" then
    reason = "exit code " .. tostring(result.code)
  end
  notify(
    table.concat({
      "The Rust language server is not running for " .. dir .. ".",
      "",
      "This project's toolchain has no rust-analyzer, and installing it failed:",
      "  " .. failed_cmd,
      "  " .. reason:gsub("\n", "\n  "),
      "",
      "Usual causes: no network, or a toolchain that does not ship",
      "rust-analyzer (old releases, some nightlies). For the second, change",
      "the channel in rust-toolchain.toml.",
      "",
      "To retry by hand, in that directory:",
      "  rustup toolchain install && rustup component add " .. COMPONENT,
      "then :RustAnalyzer start",
    }, "\n"),
    vim.log.levels.ERROR
  )
end

local function attach_waiting(key)
  local bufs = waiting[key] or {}
  waiting[key] = nil
  local ok, lsp = pcall(require, "rustaceanvim.lsp")
  if not ok then
    return
  end
  for _, bufnr in ipairs(bufs) do
    if vim.api.nvim_buf_is_loaded(bufnr) and vim.bo[bufnr].filetype == "rust" then
      lsp.start(bufnr)
    end
  end
end

-- Run the rustup steps one after another, off the main loop, then check
-- that the binary is really there.
local function install(key, dir, steps, repaired)
  local function fail(cmd, result)
    state[key] = "failed"
    waiting[key] = nil
    explain_failure(dir, cmd, result)
  end

  local function verify()
    rustup(
      { "which", COMPONENT },
      dir,
      { timeout = 10000 },
      vim.schedule_wrap(function(result)
        if result.code == 0 then
          state[key] = nil
          notify("rust-analyzer installed; starting the language server.", vim.log.levels.INFO)
          attach_waiting(key)
        elseif not repaired then
          -- rustup can call the component "up to date" while its binary is
          -- gone (a half-removed component). Reinstall it once.
          install(key, dir, {
            { "component", "remove", COMPONENT },
            { "component", "add", COMPONENT },
          }, true)
        else
          fail("rustup which " .. COMPONENT .. "  (after reinstalling the component)", result)
        end
      end)
    )
  end

  local function run(i)
    local step = steps[i]
    if not step then
      return verify()
    end
    rustup(
      step,
      dir,
      { timeout = INSTALL_TIMEOUT_MS },
      vim.schedule_wrap(function(result)
        if result.code ~= 0 then
          return fail("rustup " .. table.concat(step, " "), result)
        end
        run(i + 1)
      end)
    )
  end
  run(1)
end

---rustaceanvim `server.auto_attach`.
---@param bufnr integer
---@return boolean
function M.auto_attach(bufnr)
  if vim.bo[bufnr].buftype ~= "" then
    return false
  end
  local path = vim.api.nvim_buf_get_name(bufnr)
  if path == "" or path:match("^%a[%w+.-]*://") then
    return false
  end
  if vim.fn.executable(COMPONENT) ~= 1 then
    return false
  end
  if not is_rustup_proxy() then
    return true
  end

  local dir = vim.fs.dirname(path)
  if vim.fn.isdirectory(dir) ~= 1 then
    return true
  end
  local key = vim.fs.root(dir, TOOLCHAIN_FILES) or dir

  if state[key] == "installing" then
    table.insert(waiting[key], bufnr)
    return false
  end

  local ok, check = pcall(function()
    return rustup({ "which", COMPONENT }, dir):wait(5000)
  end)
  if not ok then
    return true
  end
  if check.code == 0 then
    state[key] = nil
    return true
  end
  if state[key] == "failed" then
    -- Already explained once; stay quiet until the check passes.
    return false
  end

  local stderr = trim(check.stderr)
  local toolchain = stderr:match("toolchain '([^']+)'")
  local steps = {}
  local what = COMPONENT
  if stderr:find("is not installed", 1, true) then
    table.insert(steps, { "toolchain", "install" })
    what = "the toolchain and " .. COMPONENT
  end
  table.insert(steps, { "component", "add", COMPONENT })

  state[key] = "installing"
  waiting[key] = { bufnr }
  notify(
    ("This project uses Rust toolchain %s, which has no %s yet.\nInstalling %s with rustup; the language server starts when it is done."):format(
      toolchain or "(unknown)",
      COMPONENT,
      what
    ),
    vim.log.levels.INFO
  )
  install(key, key, steps)
  return false
end

return M

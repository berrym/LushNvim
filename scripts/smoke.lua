-- LushNvim smoke test driver. Run through scripts/smoke.sh, not directly.
--
-- Starts from a fully loaded config, opens one sample file per enabled
-- language bundle, loads the lazy-loaded debugger, runs :LushReload and
-- :checkhealth lush, and writes a report. Anything that raises an error or
-- an error-level notification along the way fails the run.
--
-- Environment (set by smoke.sh):
--   LUSH_SMOKE_DIR     empty work directory for the sample files
--   LUSH_SMOKE_REPORT  file the report is written to
--   LUSH_SMOKE_WAIT    ms to wait after opening each file (default 1500)

local work = assert(vim.env.LUSH_SMOKE_DIR, "LUSH_SMOKE_DIR is not set")
local report_path = assert(vim.env.LUSH_SMOKE_REPORT, "LUSH_SMOKE_REPORT is not set")
local wait_ms = tonumber(vim.env.LUSH_SMOKE_WAIT) or 1500
local budget_ms = 180000

-- One sample per bundle in lua/config/languages.lua. `extra` holds the
-- project files a language server needs to start without complaining.
local samples = {
  c = { { "c/main.c", "c", { "int main(void) {", "  return 0;", "}" } } },
  python = { { "python/main.py", "python", { "def main():", "    return 0" } } },
  go = {
    {
      "go/main.go",
      "go",
      { "package main", "", "func main() {}" },
      extra = { ["go/go.mod"] = { "module smoke", "", "go 1.21" } },
    },
  },
  rust = {
    {
      "rust/src/main.rs",
      "rust",
      { "fn main() {}" },
      extra = {
        ["rust/Cargo.toml"] = {
          "[package]",
          'name = "smoke"',
          'version = "0.1.0"',
          'edition = "2021"',
        },
      },
    },
  },
  lua = { { "lua/main.lua", "lua", { "local x = 1", "return x" } } },
  typescript = {
    { "typescript/main.ts", "typescript", { "export const x: number = 1;" } },
    { "typescript/main.js", "javascript", { "export const y = 1;" } },
  },
  web = {
    { "web/index.html", "html", { "<!doctype html>", "<html><body><p>hi</p></body></html>" } },
    { "web/style.css", "css", { "body { margin: 0; }" } },
    { "web/data.json", "json", { '{ "a": 1 }' } },
  },
  bash = { { "bash/run.sh", "sh", { "#!/bin/bash", "echo hi" } } },
  toml = { { "toml/conf.toml", "toml", { "[section]", 'key = "value"' } } },
  yaml = { { "yaml/conf.yaml", "yaml", { "key: value" } } },
  ruby = { { "ruby/main.rb", "ruby", { "puts 'hi'" } } },
  zig = { { "zig/main.zig", "zig", { "pub fn main() void {}" } } },
  docker = { { "docker/Dockerfile", "dockerfile", { "FROM scratch" } } },
  perl = { { "perl/main.pl", "perl", { "use strict;", "print 'hi';" } } },
  java = {
    {
      "java/Main.java",
      "java",
      { "class Main {", "  public static void main(String[] a) {}", "}" },
    },
  },
}

local lines = {} -- report lines
local failures = 0
local warnings = 0
local current_step = "startup"
local notified = {} -- { level, msg, step }

local function out(fmt, ...)
  lines[#lines + 1] = select("#", ...) > 0 and fmt:format(...) or fmt
end

local function fail(fmt, ...)
  failures = failures + 1
  out("  FAIL  " .. fmt, ...)
end

local function one_line(text)
  return (tostring(text):gsub("%s+", " "):sub(1, 300))
end

-- Error-looking lines added to the message history since the last call.
-- v:errmsg is no use here: `silent!` commands that fail on purpose set it.
local seen_messages = 0
local function new_message_errors()
  local history = vim.split(vim.fn.execute("messages"), "\n", { trimempty = true })
  local found, seen = {}, {}
  local function add(line)
    line = one_line(line)
    if not seen[line] then
      seen[line] = true
      found[#found + 1] = line
    end
  end
  for i = seen_messages + 1, #history do
    local line = history[i]
    if line:find("^E1568:") then
      -- Neovim 0.13+: the pseudo-terminal of smoke.sh does not answer the
      -- background-colour query. A property of the test, not of the config.
    elseif line:find("stack traceback:", 1, true) then
      -- The error text is the line above its traceback.
      add(history[i - 1] or line)
    elseif
      line:find("^E%d+:")
      or line:find("Error executing", 1, true)
      or line:find("Error detected while processing", 1, true)
      or line:find("Error in ", 1, true)
    then
      add(line)
    end
  end
  seen_messages = #history
  return found
end

-- Fail `name` for each new error message; true when there were none.
local function check_messages(name)
  local found = new_message_errors()
  for _, line in ipairs(found) do
    fail("%s: %s", name, line)
  end
  return #found == 0
end

-- Record every notification at WARN or above, then pass it on. noice and
-- :LushReload both replace vim.notify, so this is (re)installed after them.
local function hook_notify()
  local real_notify = vim.notify
  if vim.g.lush_smoke_notify == tostring(real_notify) then
    return
  end
  vim.notify = function(msg, level, opts)
    if type(level) == "number" and level >= vim.log.levels.WARN then
      notified[#notified + 1] = { level = level, msg = one_line(msg), step = current_step }
    end
    return real_notify(msg, level, opts)
  end
  vim.g.lush_smoke_notify = tostring(vim.notify)
end

local function finish()
  -- Don't leave a saved session behind for the throwaway work directory.
  pcall(function()
    require("persisted").stop()
  end)

  out("")
  out("Notifications")
  if #notified == 0 then
    out("  none at WARN or above")
  end
  for _, n in ipairs(notified) do
    if n.level >= vim.log.levels.ERROR then
      fail("error during %s: %s", n.step, n.msg)
    else
      warnings = warnings + 1
      out("  warn  during %s: %s", n.step, n.msg)
    end
  end

  out("")
  out("RESULT: %s (%d failed, %d warnings)", failures == 0 and "PASS" or "FAIL", failures, warnings)
  vim.fn.writefile(lines, report_path)
  vim.cmd("qa!")
end

-- The steps run in a coroutine so they can sleep without blocking Neovim.
local thread
local function sleep(ms)
  vim.defer_fn(function()
    local ok, err = coroutine.resume(thread)
    if not ok then
      fail("driver error during %s: %s", current_step, one_line(err))
      finish()
    end
  end, ms)
  coroutine.yield()
end

-- Run fn as a named step; a Lua error or a new error message fails it.
local function step(name, fn)
  current_step = name
  local ok, err = xpcall(fn, debug.traceback)
  if not ok then
    fail("%s: %s", name, one_line(err))
    return false
  end
  return check_messages(name)
end

local function open_sample(bundle, sample)
  local rel, want_ft, content = sample[1], sample[2], sample[3]
  for extra_rel, extra_content in pairs(sample.extra or {}) do
    local path = work .. "/" .. extra_rel
    vim.fn.mkdir(vim.fs.dirname(path), "p")
    vim.fn.writefile(extra_content, path)
  end
  local path = work .. "/" .. rel
  vim.fn.mkdir(vim.fs.dirname(path), "p")
  vim.fn.writefile(content, path)

  local name = ("open %s (%s)"):format(rel, bundle)
  local ok = step(name, function()
    vim.cmd.edit(vim.fn.fnameescape(path))
  end)
  sleep(wait_ms)
  -- Errors raised while the language server and plugins settled.
  ok = check_messages(name) and ok
  local buf = vim.fn.bufnr(path)
  local ft = buf > 0 and vim.bo[buf].filetype or "?"
  if ok and ft ~= want_ft then
    fail("%s: filetype is %q, expected %q", name, ft, want_ft)
    ok = false
  end
  local clients = {}
  if buf > 0 then
    for _, client in ipairs(vim.lsp.get_clients({ bufnr = buf })) do
      clients[#clients + 1] = client.name
    end
  end
  table.sort(clients)
  local ts = buf > 0 and vim.treesitter.highlighter.active[buf] ~= nil
  if ok then
    out(
      "  ok    %-32s ft=%-11s treesitter=%-3s lsp=%s",
      rel,
      ft,
      ts and "yes" or "no",
      #clients > 0 and table.concat(clients, ",") or "-"
    )
  end
end

local function run()
  local utils = require("config.utils")
  local group = utils.get_plugin_group()

  hook_notify()
  out("LushNvim smoke test")
  check_messages("startup")
  local stats = require("lazy").stats()
  out(
    "  nvim %s, %d/%d plugins loaded at startup, UIEnter at %.0f ms",
    tostring(vim.version()),
    stats.loaded,
    stats.count,
    stats.times.UIEnter or 0
  )
  if #vim.api.nvim_list_uis() == 0 then
    out("  note: no UI attached, so errors that only reach the message area are not seen")
  end

  out("")
  out("Language bundles")
  local languages = utils.get_user_config().languages or {}
  if #languages == 0 then
    out("  none enabled (M.languages is empty); opening the lua sample only")
    languages = { "lua" }
  end
  for _, bundle in ipairs(languages) do
    if samples[bundle] then
      for _, sample in ipairs(samples[bundle]) do
        open_sample(bundle, sample)
      end
    else
      warnings = warnings + 1
      out("  warn  no sample file defined for bundle %q (add one to scripts/smoke.lua)", bundle)
    end
  end

  out("")
  out("Commands")
  if utils.enabled(group, "dap") then
    if
      step("load nvim-dap", function()
        local dap = require("dap")
        assert(utils.plugin_loaded("nvim-dap"), "nvim-dap is not loaded after require")
        assert(
          dap.adapters.codelldb,
          "after/plugin/dap.lua setup did not run (no codelldb adapter)"
        )
      end)
    then
      out("  ok    load nvim-dap")
    end
  end
  if utils.enabled(group, "neotest") then
    local count = 0
    if
      step("load neotest", function()
        require("neotest")
        assert(utils.plugin_loaded("neotest"), "neotest is not loaded after require")
        count = #require("neotest.config").adapters
        assert(count > 0, "after/plugin/neotest.lua set up no test adapter")
      end)
    then
      out("  ok    load neotest (%d adapters)", count)
    end
  end
  if step(":LushReload", function()
    vim.cmd("LushReload")
  end) then
    sleep(wait_ms)
    hook_notify()
    if check_messages(":LushReload") then
      out("  ok    :LushReload")
    end
  end
  if step(":checkhealth lush", function()
    vim.cmd("checkhealth lush")
  end) then
    sleep(3000)
    local health_errors, health_warnings = 0, 0
    for _, line in ipairs(vim.api.nvim_buf_get_lines(0, 0, -1, false)) do
      if line:find("ERROR", 1, true) then
        health_errors = health_errors + 1
        fail(":checkhealth lush: %s", one_line(line))
      elseif line:find("WARNING", 1, true) then
        health_warnings = health_warnings + 1
        warnings = warnings + 1
        out("  warn  :checkhealth lush: %s", one_line(line))
      end
    end
    if health_errors == 0 then
      out("  ok    :checkhealth lush (%d warnings)", health_warnings)
    end
  end
  current_step = "shutdown"
  finish()
end

-- Give up if something hangs, so the wrapper never waits forever.
vim.defer_fn(function()
  fail("timed out after %d s during %s", budget_ms / 1000, current_step)
  finish()
end, budget_ms)

thread = coroutine.create(run)
vim.defer_fn(function()
  local ok, err = coroutine.resume(thread)
  if not ok then
    fail("driver error during %s: %s", current_step, one_line(err))
    finish()
  end
end, 1500)

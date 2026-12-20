-- neotest: run and debug tests the same way in every language.
--
-- Keys are under <leader>T (config/keybindings.lua); pressing one loads the
-- plugin, whose config hook sources this file. Each language bundle switches
-- its adapter on with a neotest_<lang> flag in enable_plugins.
local utils = require("config.utils")
local group = utils.get_plugin_group()

-- Lazy-loaded: at startup, and on a :LushReload before the first test run,
-- there is nothing to set up yet.
if not (utils.enabled(group, "neotest") and utils.plugin_loaded("neotest")) then
  return
end

local adapters = {}

-- Add an adapter if its plugin is there; a broken one must not take the
-- other languages down with it.
local function add(flag, build)
  if group[flag] ~= true then
    return
  end
  local ok, adapter = pcall(build)
  if ok and adapter then
    adapters[#adapters + 1] = adapter
  else
    utils.notify_warn(("%s adapter failed to load: %s"):format(flag, tostring(adapter)), "Tests")
  end
end

add("neotest_go", function()
  return require("neotest-golang")({
    -- gotestsum gives the adapter cleaner output to parse when it is around.
    runner = vim.fn.executable("gotestsum") == 1 and "gotestsum" or "go",
    -- No -race by default: it needs cgo and slows every run. Add it here
    -- for a project that wants it.
    go_test_args = { "-v", "-count=1" },
    dap_mode = utils.enabled(group, "dap_go") and "dap-go" or "manual",
  })
end)

add("neotest_python", function()
  return require("neotest-python")({
    dap = { justMyCode = false },
  })
end)

add("neotest_rust", function()
  return require("rustaceanvim.neotest")
end)

-- Both JS/TS adapters are loaded. Each one only claims test files in a
-- project whose package.json depends on its runner, so the project decides.
add("neotest_js", function()
  return require("neotest-vitest")
end)
add("neotest_js", function()
  return require("neotest-jest")({
    -- The adapter's own lookup calls vim.fn.glob from a context where
    -- Neovim forbids it ("must not be called in a fast event context"),
    -- which fails every whole-file run. vim.fs.find is allowed there.
    jestConfigFile = function(file)
      return vim.fs.find(
        { "jest.config.js", "jest.config.ts", "jest.config.mjs", "jest.config.cjs" },
        { upward = true, path = vim.fs.dirname(file), type = "file" }
      )[1]
    end,
  })
end)

require("neotest").setup({
  adapters = adapters,
  floating = { border = "rounded" },
  -- Results stay out of the way until asked for: signs beside each test,
  -- failures as diagnostics on the failing line (so they show in Trouble),
  -- and in the quickfix list without opening it.
  status = { signs = true, virtual_text = false },
  output = { open_on_run = false },
  quickfix = { enabled = true, open = false },
  summary = { open = "botright vsplit | vertical resize 45" },
})

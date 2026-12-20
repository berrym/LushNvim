local utils = require("config.utils")
local group = utils.get_plugin_group()
local user_config = utils.get_user_config()
local sources = user_config.mason_ensure_installed and user_config.mason_ensure_installed.null_ls
  or {}

if utils.enabled(group, "lsp") then
  local function setup()
    require("mason-null-ls").setup({
      automatic_installation = true,
      ensure_installed = sources,
    })
  end

  -- First start on a new machine: Mason's package list is still downloading,
  -- and every package asked for before it arrives is "not found" and never
  -- installed. Wait for the list, then ask.
  local ok, registry = pcall(require, "mason-registry")
  local ok_names, names = pcall(function()
    return registry.get_all_package_names()
  end)
  if ok and not (ok_names and #names > 0) then
    utils.mason_busy() -- start tracking installs before the first one
    registry.refresh(vim.schedule_wrap(setup))
  else
    -- On :LushReload an install may still be running; asking for the same
    -- package again would throw.
    utils.when_mason_idle(setup)
  end
end

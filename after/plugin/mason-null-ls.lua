local utils = require("config.utils")
local group = utils.get_plugin_group()
local user_config = utils.get_user_config()
local sources = user_config.mason_ensure_installed and user_config.mason_ensure_installed.null_ls
  or {}

if utils.enabled(group, "lsp") then
  -- Called only while Mason is idle: automatic_installation installs what
  -- the null-ls sources need straight from setup(), without checking whether
  -- a package is already being installed. The `sources` list goes through
  -- utils.mason_ensure, not the plugin's ensure_installed, for the same
  -- reason (see there).
  local function setup()
    require("mason-null-ls").setup({
      automatic_installation = true,
      ensure_installed = {},
    })
    utils.mason_ensure(sources, function(name)
      return (require("mason-null-ls.mappings.source").getPackageFromNullLs(name))
    end)
  end

  -- First start on a new machine: Mason's package list is still downloading,
  -- and every package asked for before it arrives is "not found" and never
  -- installed. Wait for the list, then ask.
  local ok, registry = pcall(require, "mason-registry")
  local ok_names, names = pcall(function()
    return registry.get_all_package_names()
  end)
  if ok and not (ok_names and #names > 0) then
    utils.when_mason_ready(function()
      utils.when_mason_idle(setup)
    end)
  else
    -- On :LushReload an install may still be running.
    utils.when_mason_idle(setup)
  end
end

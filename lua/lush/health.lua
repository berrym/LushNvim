-- LushNvim health check (:checkhealth lush)

local M = {}

M.check = function()
  local h = vim.health

  -- Neovim version
  h.start("Neovim Version")
  local v = vim.version()
  local version_str = string.format("%d.%d.%d", v.major, v.minor, v.patch)
  if v.minor >= 10 then
    h.ok("Neovim " .. version_str)
  else
    h.error("Neovim 0.10+ required, found " .. version_str)
  end

  -- External tools
  h.start("External Tools")
  local tools = { "git", "node", "python3", "go", "cargo", "rg", "fd", "lazygit" }
  for _, tool in ipairs(tools) do
    if vim.fn.executable(tool) == 1 then
      h.ok(tool .. " found")
    else
      h.warn(tool .. " not found")
    end
  end

  -- User config
  local ok_uc, uc = pcall(require, "user.config")
  if not ok_uc or type(uc) ~= "table" then
    h.start("User Config")
    h.error("Failed to load user.config")
    return
  end

  -- Mason packages
  h.start("Mason Packages (LSP/Formatters/Linters)")
  local ok_reg, registry = pcall(require, "mason-registry")
  if ok_reg then
    local null_ls_tools = uc.mason_ensure_installed and uc.mason_ensure_installed.null_ls or {}
    for _, tool in ipairs(null_ls_tools) do
      if registry.is_installed(tool) then
        h.ok(tool)
      else
        h.warn(tool .. " not installed  :MasonInstall " .. tool)
      end
    end
  else
    h.warn("Mason registry not available")
  end

  h.start("Mason Packages (DAP Adapters)")
  if ok_reg then
    -- mason-nvim-dap uses adapter names that differ from mason-registry package names
    local dap_name_map = {}
    local ok_dap_src, dap_src = pcall(require, "mason-nvim-dap.mappings.source")
    if ok_dap_src then
      dap_name_map = dap_src.nvim_dap_to_package or {}
    end
    local dap_tools = uc.mason_ensure_installed and uc.mason_ensure_installed.dap or {}
    for _, tool in ipairs(dap_tools) do
      local pkg_name = dap_name_map[tool] or tool
      if registry.is_installed(pkg_name) then
        h.ok(tool .. (pkg_name ~= tool and " (" .. pkg_name .. ")" or ""))
      else
        h.warn(tool .. " not installed  :MasonInstall " .. pkg_name)
      end
    end
  else
    h.warn("Mason registry not available")
  end

  -- LSP servers
  h.start("LSP Servers")
  if uc.lsp_configs then
    for server_name, config in pairs(uc.lsp_configs) do
      local cmd = config.cmd
      if cmd and cmd[1] then
        if vim.fn.executable(cmd[1]) == 1 then
          h.ok(server_name .. " (" .. cmd[1] .. ")")
        else
          h.warn(server_name .. ": " .. cmd[1] .. " not found on PATH")
        end
      else
        h.info(server_name .. " (Mason-managed)")
      end
    end
  end

  -- rust-analyzer: one copy only, and rustup's is preferred because it stays
  -- in step with the toolchain. Neovim finds Mason's first when both exist.
  if uc.enable_plugins and uc.enable_plugins.rustaceanvim then
    h.start("Rust")
    local from_rustup = vim.fn.executable("rustup") == 1
      -- RUSTUP_AUTO_INSTALL=0: a query must not download a pinned toolchain
      and vim
          .system({ "rustup", "which", "rust-analyzer" }, { env = { RUSTUP_AUTO_INSTALL = "0" } })
          :wait().code
        == 0
    local from_mason = ok_reg and registry.is_installed("rust-analyzer")
    if from_rustup and from_mason then
      h.warn(
        "rust-analyzer is installed by both rustup and Mason; Mason's copy is the one used"
          .. "  :MasonUninstall rust-analyzer"
      )
    elseif from_rustup then
      h.ok("rust-analyzer (rustup)")
    elseif from_mason then
      h.ok("rust-analyzer (Mason; `rustup component add rust-analyzer` is preferred)")
    else
      h.warn("rust-analyzer not found  rustup component add rust-analyzer")
    end
  end

  -- Temporary compatibility code and whether it can be deleted yet
  h.start("Shims")
  for _, shim in ipairs(require("lush.shims").shims) do
    local needed, why = shim.needed()
    if needed then
      h.ok(("%s: still needed (%s)"):format(shim.id, why or shim.summary))
    else
      h.warn(
        ("%s: not needed here. Remove it when %s"):format(shim.id, shim.remove_when),
        ("Delete its entry in lua/lush/shims.lua and the apply call in %s"):format(shim.where)
      )
    end
  end

  -- Treesitter parsers
  h.start("Treesitter Parsers")
  if uc.treesitter_ensure_installed then
    local installed_count = 0
    local missing = {}
    for _, parser in ipairs(uc.treesitter_ensure_installed) do
      if pcall(vim.treesitter.language.inspect, parser) then
        installed_count = installed_count + 1
      else
        table.insert(missing, parser)
      end
    end
    local total = #uc.treesitter_ensure_installed
    h.ok(installed_count .. "/" .. total .. " parsers installed")
    if #missing > 0 then
      h.warn("Missing: " .. table.concat(missing, ", "))
    end
  end

  -- snacks.nvim modules
  if uc.enable_plugins and uc.enable_plugins.snacks then
    h.start("snacks.nvim Modules")
    local ok_snacks, snacks = pcall(require, "snacks")
    if not ok_snacks then
      h.error("snacks.nvim enabled but require failed")
    else
      -- Walk every snacks_* flag and check the post-setup config state.
      -- snacks.config.<module>.enabled tells us whether the module is wired
      -- up regardless of whether its code has been lazy-loaded yet.
      local names = {}
      for k, v in pairs(uc.enable_plugins) do
        if k:match("^snacks_") then
          table.insert(names, { name = k, flag_on = v == true or v == nil })
        end
      end
      table.sort(names, function(a, b)
        return a.name < b.name
      end)
      for _, entry in ipairs(names) do
        local module_name = entry.name:gsub("^snacks_", "")
        local module_cfg = snacks.config and snacks.config[module_name]
        local cfg_on = module_cfg and module_cfg.enabled
        if not entry.flag_on then
          h.info(entry.name .. " disabled by config")
        elseif cfg_on then
          h.ok(entry.name .. " enabled (snacks." .. module_name .. ")")
        elseif module_cfg ~= nil then
          h.warn(entry.name .. " enabled in user config but snacks setup did not pick it up")
        else
          h.warn(entry.name .. " enabled but snacks." .. module_name .. " module unknown")
        end
      end
    end
  end

  -- LushNvim infrastructure
  h.start("LushNvim Infrastructure")
  -- Reload registries
  local state = require("lush.state")
  h.ok(string.format("Keymap registry: %d tracked bindings", #state.tracked_keymaps))
  h.ok(string.format("Option registry: %d tracked options", vim.tbl_count(state.tracked_opts)))
  -- Lockfile tracked
  local lockfile = vim.fn.stdpath("config") .. "/lazy-lock.json"
  if vim.fn.filereadable(lockfile) == 1 then
    h.ok("lazy-lock.json present and readable")
  else
    h.warn("lazy-lock.json missing — plugin versions will float")
  end
  -- Up to date with the repository and the lock file (lua/lush/update.lua)
  local ok_update, update = pcall(require, "lush.update")
  if ok_update then
    local status = update.status()
    local repo = status.repo
    if not repo.is_repo then
      h.info("Config directory is not a git checkout; :LushUpdate has nothing to pull")
    elseif not repo.upstream then
      h.info("Config checkout follows no remote branch; :LushUpdate has nothing to pull")
    elseif repo.behind > 0 then
      h.warn(
        ("Config is behind %s by %d commit%s"):format(
          repo.upstream,
          repo.behind,
          repo.behind == 1 and "" or "s"
        ),
        { "Run :LushUpdate" }
      )
    else
      h.ok("Config is up to date with " .. repo.upstream .. " (as of the last fetch)")
    end
    if #status.off_lock > 0 then
      h.warn(
        "Not at the lazy-lock.json commit: " .. table.concat(status.off_lock, ", "),
        { "Run :LushUpdate" }
      )
    else
      h.ok("Plugins are at the lazy-lock.json commits")
    end
  end
  -- after/plugin files for migrated configs
  local migrated = { "dap", "gitsigns", "notify", "ufo", "snacks", "telescope" }
  local config_root = vim.fn.stdpath("config")
  for _, name in ipairs(migrated) do
    local p = config_root .. "/after/plugin/" .. name .. ".lua"
    if vim.fn.filereadable(p) == 1 then
      h.ok("after/plugin/" .. name .. ".lua present")
    else
      h.warn("after/plugin/" .. name .. ".lua missing — reload won't pick up changes")
    end
  end

  -- Language bundles
  if uc.languages and #uc.languages > 0 then
    h.start("Language Bundles")
    h.info("Active: " .. table.concat(uc.languages, ", "))
    local ok_lang, lang_mod = pcall(require, "config.languages")
    if ok_lang then
      for _, lang in ipairs(uc.languages) do
        if lang_mod.bundles[lang] then
          h.ok(lang)
        else
          h.error("Unknown bundle: " .. lang)
        end
      end
      h.info("Available: " .. table.concat(vim.tbl_keys(lang_mod.bundles), ", "))
    end
  end
end

return M

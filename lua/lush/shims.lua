-- Temporary compatibility code, in one place.
--
-- Each shim works around something outside this config (a Neovim bug, a
-- plugin that calls a deprecated function) and has a condition under which
-- it should be deleted. `needed()` tests that condition, `apply()` installs
-- the workaround. :checkhealth lush lists them and warns about any that are
-- no longer needed.
--
-- To retire a shim: delete its entry here and its `apply` call (`where`).

local M = {}

-- vim.lsp.buf_get_clients() ---------------------------------------------------

-- Lua files of installed plugins that still call the deprecated function.
local function plugins_calling_buf_get_clients()
  local ok, lazy_config = pcall(require, "lazy.core.config")
  if not ok then
    return {}
  end
  local found = {}
  for name, plugin in pairs(lazy_config.plugins) do
    local files = vim.fs.find(function(file)
      return file:sub(-4) == ".lua"
    end, { path = plugin.dir, type = "file", limit = math.huge })
    for _, file in ipairs(files) do
      local fd = io.open(file, "r")
      if fd then
        local text = fd:read("*a")
        fd:close()
        if text:find("buf_get_clients", 1, true) then
          found[#found + 1] = name
          break
        end
      end
    end
  end
  table.sort(found)
  return found
end

-- vim.diagnostic underline ----------------------------------------------------

-- True when the stock underline handler throws on a diagnostic that lies
-- past the end of the buffer (neovim/neovim#40839).
local function underline_handler_throws(handler)
  local saved = vim.o.eventignore
  vim.o.eventignore = "all"
  local buf = vim.api.nvim_create_buf(false, true)
  local ns = vim.api.nvim_create_namespace("lush_shim_probe")
  local ok = pcall(handler.show, ns, buf, {
    {
      bufnr = buf,
      lnum = 5,
      end_lnum = 5,
      col = 0,
      end_col = 1,
      severity = vim.diagnostic.severity.ERROR,
      message = "probe",
      namespace = ns,
    },
  }, { underline = true })
  pcall(handler.hide, ns, buf)
  pcall(vim.api.nvim_buf_delete, buf, { force = true })
  vim.o.eventignore = saved
  return not ok
end

local function guard_underline_handler()
  local stock = vim.diagnostic.handlers.underline
  -- Marked so :LushReload doesn't wrap it twice.
  if not stock or stock._lush_guarded then
    return
  end
  local guarded = { _lush_guarded = true, _stock = stock }
  local pending = {} -- namespace -> autocmd id waiting for BufRead

  local function clear_pending(namespace)
    if pending[namespace] then
      pcall(vim.api.nvim_del_autocmd, pending[namespace])
      pending[namespace] = nil
    end
  end

  -- Mirrors the upstream fix: when the buffer isn't loaded yet the check
  -- has to wait for BufRead, since the reload is what changes the line count.
  function guarded.show(namespace, bufnr, diagnostics, opts)
    clear_pending(namespace)
    if not vim.api.nvim_buf_is_loaded(bufnr) then
      pending[namespace] = vim.api.nvim_create_autocmd("BufRead", {
        buffer = bufnr,
        once = true,
        callback = function()
          pending[namespace] = nil
          guarded.show(namespace, bufnr, diagnostics, opts)
        end,
      })
      return
    end
    local line_count = vim.api.nvim_buf_line_count(bufnr)
    local in_range = vim.tbl_filter(function(d)
      return d.lnum < line_count
    end, diagnostics)
    return stock.show(namespace, bufnr, in_range, opts)
  end

  function guarded.hide(namespace, bufnr)
    clear_pending(namespace)
    return stock.hide(namespace, bufnr)
  end

  vim.diagnostic.handlers.underline = guarded
end

-- The shims -------------------------------------------------------------------

---@class lush.Shim
---@field id string
---@field summary string what it does
---@field where string the call that applies it
---@field remove_when string the condition, in words
---@field apply fun()
---@field needed fun(): boolean, string? still needed, and why

---@type lush.Shim[]
M.shims = {
  {
    id = "buf_get_clients",
    -- Deprecated through Neovim 0.12 (a warning on every call), removed in
    -- 0.13, where a plugin that still calls it would fail without this.
    summary = "provides vim.lsp.buf_get_clients() for plugins that still call it",
    where = "init.lua",
    remove_when = "no installed plugin calls vim.lsp.buf_get_clients()",
    apply = function()
      vim.lsp.buf_get_clients = function(bufnr)
        local result = {}
        for _, client in ipairs(vim.lsp.get_clients({ bufnr = bufnr or 0 })) do
          result[client.id] = client
        end
        return result
      end
    end,
    needed = function()
      local callers = plugins_calling_buf_get_clients()
      if #callers == 0 then
        return false
      end
      return true, "called by " .. table.concat(callers, ", ")
    end,
  },
  {
    -- Neovim <= 0.12.x: the diagnostic underline handler throws "Index out
    -- of bounds" from BufReadPost when a buffer is reloaded shorter than a
    -- diagnostic it still holds, typically a file rewritten by a code agent
    -- and then reopened from the file tree. Until a fixed build is in use,
    -- out-of-range diagnostics are dropped before they reach the stock
    -- handler. On a fixed build `apply` does nothing.
    id = "diagnostic_underline",
    summary = "keeps out-of-range diagnostics away from the underline handler",
    where = "lua/config/lsp.lua",
    remove_when = "all your machines run Neovim 0.13 or later (fix for neovim/neovim#40839)",
    apply = function()
      local handler = vim.diagnostic.handlers.underline
      if handler and (handler._lush_guarded or underline_handler_throws(handler)) then
        guard_underline_handler()
      end
    end,
    needed = function()
      local handler = vim.diagnostic.handlers.underline
      handler = handler and handler._stock or handler
      if handler and underline_handler_throws(handler) then
        return true, "this Neovim (" .. tostring(vim.version()) .. ") still has the bug"
      end
      return false
    end,
  },
}

---Apply one shim by id.
---@param id string
function M.apply(id)
  for _, shim in ipairs(M.shims) do
    if shim.id == id then
      return shim.apply()
    end
  end
  error("lush.shims: no shim named " .. tostring(id))
end

return M

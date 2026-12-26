-- Python LSP configuration
-- Uses ty for type checking/hover and ruff for linting/formatting
local utils = require("config.utils")
local map = utils.map
local group = utils.get_plugin_group()

if utils.enabled(group, "lsp") then
  -- Disable ruff's hover in favor of ty (types and documentation)
  vim.api.nvim_create_autocmd("LspAttach", {
    group = vim.api.nvim_create_augroup("lsp_attach_disable_ruff_hover", { clear = true }),
    callback = function(args)
      local client = vim.lsp.get_client_by_id(args.data.client_id)
      if client == nil then
        return
      end
      if client.name == "ruff" then
        client.server_capabilities.hoverProvider = false
      end
    end,
    desc = "LSP: Disable ruff hover (ty provides types and documentation)",
  })

  -- Show what `ty check` and `ruff check` report, once. ty also sends hints
  -- that are not rules (unused names, unreachable code) and has no setting to
  -- turn them off (astral-sh/ty#3341); ruff has rules for unused names. An
  -- undefined name comes from both: ty's report stays, as it offers to add the
  -- import. ruff's stays where ty has none, such as in files ty excludes. Done
  -- whenever diagnostics change, as the two arrive in either order.
  vim.api.nvim_create_autocmd("DiagnosticChanged", {
    group = vim.api.nvim_create_augroup("lush_python_diagnostics", { clear = true }),
    callback = function(args)
      if vim.bo[args.buf].filetype ~= "python" then
        return
      end
      local by_ns, undefined = {}, {}
      for _, d in ipairs(vim.diagnostic.get(args.buf)) do
        by_ns[d.namespace] = by_ns[d.namespace] or {}
        table.insert(by_ns[d.namespace], d)
        if d.source == "ty" and d.code == "unresolved-reference" then
          undefined[d.lnum .. ":" .. d.col] = true
        end
      end
      for ns, list in pairs(by_ns) do
        local kept = vim.tbl_filter(function(d)
          if d.source == "ty" then
            return d.code ~= nil or d.severity ~= vim.diagnostic.severity.HINT
          end
          return not (d.code == "F821" and undefined[d.lnum .. ":" .. d.col])
        end, list)
        if #kept < #list then
          vim.diagnostic.set(ns, args.buf, kept)
        end
      end
    end,
    desc = "Python: drop duplicate diagnostics and ty's hints",
  })

  -- Python-specific keybindings (only in Python buffers)
  vim.api.nvim_create_autocmd("FileType", {
    pattern = "python",
    callback = function(args)
      local opts = { buffer = args.buf, silent = true }

      -- Organize imports (using ruff)
      map("n", "<leader>pi", function()
        vim.lsp.buf.code_action({
          apply = true,
          context = {
            only = { "source.organizeImports" },
            diagnostics = {},
          },
        })
      end, vim.tbl_extend("force", opts, { desc = "Organize imports" }))

      -- Fix all auto-fixable issues (using ruff)
      map("n", "<leader>pf", function()
        vim.lsp.buf.code_action({
          apply = true,
          context = {
            only = { "source.fixAll" },
            diagnostics = {},
          },
        })
      end, vim.tbl_extend("force", opts, { desc = "Fix all (ruff)" }))

      -- Format buffer (using ruff)
      map("n", "<leader>pF", function()
        vim.lsp.buf.format({ async = true })
      end, vim.tbl_extend("force", opts, { desc = "Format buffer" }))
    end,
  })
end

-- ════════════════════════════════════════════════════════════════════════════
-- Python Debug Configuration (nvim-dap-python)
-- ════════════════════════════════════════════════════════════════════════════
if utils.enabled(group, "dap") and utils.enabled(group, "dap_python") then
  -- nvim-dap is lazy-loaded, so the adapter is registered when it is set up,
  -- not at startup.
  utils.on_dap_setup("python", function()
    local ok_dap_py, dap_python = pcall(require, "dap-python")
    if ok_dap_py then
      local debugpy_path = vim.fn.stdpath("data") .. "/mason/packages/debugpy/venv/bin/python"
      dap_python.setup(debugpy_path)
      dap_python.test_runner = "pytest"
    end
  end)

  -- require("dap") first: it loads nvim-dap, which runs the setup above.
  local function dap_python()
    require("dap")
    return require("dap-python")
  end

  vim.api.nvim_create_autocmd("FileType", {
    pattern = "python",
    callback = function(args)
      local opts = { buffer = args.buf, silent = true }

      map("n", "<leader>pd", function()
        require("dap").continue()
      end, vim.tbl_extend("force", opts, { desc = "Debug file" }))

      -- Tests are run and debugged with the <leader>T keys (neotest).
      map("v", "<leader>pd", function()
        dap_python().debug_selection()
      end, vim.tbl_extend("force", opts, { desc = "Debug selection" }))
    end,
  })
end

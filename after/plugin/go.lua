-- Go: gopls does the formatting (the same as gofmt), imports, linting (staticcheck),
-- struct tags and code lenses. No second tool for any of those.
--
-- Formatting is automatic, two ways (flags in M.autocommands, both on unless
-- set to false):
--   go_format_on_save          organize imports, then format, before a write
--   go_format_on_insert_leave  format when leaving Insert mode
-- gopls has no format-as-you-type (it does not implement LSP on-type
-- formatting), and a file only formats while it parses, so "when you stop
-- typing" is the closest there is. Imports are left alone until the save: an
-- import added a moment before its first use would otherwise be removed.
-- <leader>GF switches both off and on for the current buffer.
--
-- Inlay hints (parameter names, inferred types, constant values) are shown
-- as soon as gopls attaches; go_inlay_hints = false leaves them to <leader>uh.
local utils = require("config.utils")
local map = utils.map
local group = utils.get_plugin_group()
local auto = utils.get_user_config().autocommands or {}

local go_filetypes = { "go", "gomod", "gowork", "gotmpl" }
local aug = vim.api.nvim_create_augroup("lush_go", { clear = true })

local function gopls(buf)
  return vim.lsp.get_clients({ bufnr = buf, name = "gopls" })[1]
end

local function autoformat_on(buf)
  return vim.b[buf].lush_go_autoformat ~= false and vim.bo[buf].modifiable
end

-- Apply one kind of code action without a menu, e.g. "source.organizeImports".
local function code_action(kind)
  vim.lsp.buf.code_action({ apply = true, context = { only = { kind }, diagnostics = {} } })
end

-- Blocking, for use right before a write.
local function organize_imports(buf, client)
  local params = {
    textDocument = vim.lsp.util.make_text_document_params(buf),
    range = {
      start = { line = 0, character = 0 },
      ["end"] = { line = vim.api.nvim_buf_line_count(buf), character = 0 },
    },
    context = { only = { "source.organizeImports" }, diagnostics = {} },
  }
  local response = client:request_sync("textDocument/codeAction", params, 1500, buf)
  for _, action in ipairs(response and response.result or {}) do
    if not action.edit then
      local resolved = client:request_sync("codeAction/resolve", action, 1500, buf)
      action = resolved and resolved.result or action
    end
    if action.edit then
      vim.lsp.util.apply_workspace_edit(action.edit, client.offset_encoding)
    end
  end
end

-- Non-blocking. The edits are dropped if the buffer changed in the meantime
-- or the user is typing again; the next pause formats instead.
local function format_async(buf, client)
  local tick = vim.api.nvim_buf_get_changedtick(buf)
  local params = {
    textDocument = vim.lsp.util.make_text_document_params(buf),
    options = { tabSize = vim.bo[buf].tabstop, insertSpaces = vim.bo[buf].expandtab },
  }
  client:request("textDocument/formatting", params, function(err, edits)
    if err or not edits or #edits == 0 then
      return -- nothing to do, or the file does not parse yet
    end
    if not vim.api.nvim_buf_is_valid(buf) or vim.api.nvim_buf_get_changedtick(buf) ~= tick then
      return
    end
    if vim.api.nvim_get_current_buf() == buf then
      if vim.api.nvim_get_mode().mode ~= "n" then
        return
      end
      -- One undo step for the typing and its formatting.
      pcall(vim.cmd, "silent! undojoin")
    end
    vim.lsp.util.apply_text_edits(edits, buf, client.offset_encoding)
  end, buf)
end

-- Run a go command in the buffer's directory and report the outcome.
local function go_run(args, buf)
  local dir = vim.fs.dirname(vim.api.nvim_buf_get_name(buf))
  local label = "go " .. table.concat(args, " ")
  vim.system(
    vim.list_extend({ "go" }, args),
    { cwd = dir, text = true },
    vim.schedule_wrap(function(result)
      if result.code == 0 then
        utils.notify_info(label .. ": done", "Go")
        vim.cmd.checktime()
      else
        utils.notify_error(label .. " failed:\n" .. vim.trim(result.stderr or ""), "Go")
      end
    end)
  )
end

if utils.enabled(group, "lsp") then
  vim.api.nvim_create_autocmd("FileType", {
    group = aug,
    pattern = go_filetypes,
    callback = function(args)
      local buf = args.buf
      local function opts(desc)
        return { buffer = buf, silent = true, desc = desc }
      end

      map("n", "<leader>Gi", function()
        code_action("source.organizeImports")
      end, opts("Organize imports"))

      map("n", "<leader>Gf", function()
        vim.lsp.buf.format({ async = true, name = "gopls" })
      end, opts("Format (gofmt)"))

      map("n", "<leader>GF", function()
        local on = vim.b[buf].lush_go_autoformat == false
        vim.b[buf].lush_go_autoformat = on
        utils.notify_info("Autoformat " .. (on and "on" or "off") .. " for this buffer", "Go")
      end, opts("Toggle autoformat (buffer)"))

      map("n", "<leader>Gt", function()
        vim.lsp.codelens.run()
      end, opts("Run codelens (test, tidy, generate)"))

      map("n", "<leader>Ga", function()
        code_action("refactor.rewrite.addTags")
      end, opts("Add struct tags"))

      map("n", "<leader>GR", function()
        code_action("refactor.rewrite.removeTags")
      end, opts("Remove struct tags"))

      map("n", "<leader>Gs", function()
        code_action("refactor.rewrite.fillStruct")
      end, opts("Fill struct"))

      map("n", "<leader>GI", function()
        code_action("refactor.rewrite.implementInterface")
      end, opts("Implement interface"))

      map("n", "<leader>Gg", function()
        go_run({ "generate", "./..." }, buf)
      end, opts("go generate ./..."))

      map("n", "<leader>Gm", function()
        go_run({ "mod", "tidy" }, buf)
      end, opts("go mod tidy"))
    end,
  })

  vim.api.nvim_create_autocmd("LspAttach", {
    group = aug,
    callback = function(args)
      local client = vim.lsp.get_client_by_id(args.data.client_id)
      if client and client.name == "gopls" then
        -- Code lenses (run test, tidy, upgrade dependency) stay current.
        vim.lsp.codelens.enable(true, { bufnr = args.buf })
        -- Inline types and parameter names, shown from the start.
        -- <leader>uh toggles them.
        if utils.enabled(auto, "go_inlay_hints") then
          vim.lsp.inlay_hint.enable(true, { bufnr = args.buf })
        end
      end
    end,
  })

  if utils.enabled(auto, "go_format_on_save") then
    vim.api.nvim_create_autocmd("BufWritePre", {
      group = aug,
      pattern = { "*.go", "go.mod", "go.work" },
      desc = "Go: organize imports and format before a write",
      callback = function(args)
        local client = gopls(args.buf)
        if not client or not autoformat_on(args.buf) then
          return
        end
        if vim.bo[args.buf].filetype == "go" then
          pcall(organize_imports, args.buf, client)
        end
        pcall(vim.lsp.buf.format, {
          bufnr = args.buf,
          id = client.id,
          async = false,
          timeout_ms = 1500,
        })
      end,
    })
  end

  if utils.enabled(auto, "go_format_on_insert_leave") then
    vim.api.nvim_create_autocmd("InsertLeave", {
      group = aug,
      pattern = "*.go",
      desc = "Go: format when leaving Insert mode",
      callback = function(args)
        local client = gopls(args.buf)
        if client and autoformat_on(args.buf) then
          format_async(args.buf, client)
        end
      end,
    })
  end
end

-- ════════════════════════════════════════════════════════════════════════════
-- Go Debug Configuration (nvim-dap-go)
-- ════════════════════════════════════════════════════════════════════════════
-- golangci-lint, only in projects that are set up for it: a .golangci.*
-- file at or above the buffer's directory. It reads files from disk, so its
-- diagnostics refresh on save; gopls covers everything while typing.
-- go_golangci_lint = false in M.autocommands turns it off.
local golangci_configs = { ".golangci.yml", ".golangci.yaml", ".golangci.toml", ".golangci.json" }

-- A golangci-lint the user installed themselves (matched to their projects)
-- wins over Mason's, which is always the latest release.
local function golangci_command()
  local mason_bin = vim.fs.joinpath(vim.fn.stdpath("data"), "mason", "bin")
  for _, dir in ipairs(vim.split(vim.env.PATH or "", ":", { plain = true })) do
    local exe = vim.fs.joinpath(dir, "golangci-lint")
    if dir ~= "" and vim.fs.normalize(dir) ~= mason_bin and vim.fn.executable(exe) == 1 then
      return exe
    end
  end
  return "golangci-lint"
end

-- Root of the golangci-lint project a buffer belongs to, or nil. A config
-- file the installed golangci-lint cannot load (a version 1 file with a
-- version 2 binary, say) would fail silently on every save, so it is checked
-- once per project and reported.
local golangci_roots = {}
local function golangci_root(buf, command)
  local root = vim.fs.root(buf, golangci_configs)
  if not root then
    return nil
  end
  if golangci_roots[root] == nil then
    local ok, res = pcall(function()
      return vim.system({ command, "config", "path" }, { cwd = root, text = true }):wait(5000)
    end)
    golangci_roots[root] = ok and res.code == 0
    if ok and res.code ~= 0 then
      local reason = (res.stderr or ""):match("Error: ([^\n]+)") or "exit code " .. res.code
      utils.notify_warn(
        ("golangci-lint is off in %s: %s\n(%s)"):format(
          vim.fn.fnamemodify(root, ":~"),
          reason,
          command
        ),
        "Go"
      )
    end
  end
  return golangci_roots[root] and root or nil
end

-- gopls already reports staticcheck and vet findings while typing. Drop a
-- golangci-lint finding when another source has the same message on that
-- line. Done whenever diagnostics change, as the two arrive in either order.
local function golangci_drop_duplicates(buf)
  local mine, others = {}, {}
  for _, d in ipairs(vim.diagnostic.get(buf)) do
    if (d.source or ""):find("^golangci%-lint") then
      mine[d.namespace] = mine[d.namespace] or {}
      table.insert(mine[d.namespace], d)
    else
      others[d.lnum .. "\0" .. d.message] = true
    end
  end
  for ns, list in pairs(mine) do
    local kept = vim.tbl_filter(function(d)
      return not others[d.lnum .. "\0" .. d.message:gsub("^[%w_%-]+: ", "")]
    end, list)
    if #kept < #list then
      vim.diagnostic.set(ns, buf, kept)
    end
  end
end

if utils.enabled(group, "lsp") and utils.enabled(auto, "go_golangci_lint") then
  local ok, null_ls = pcall(require, "null-ls")
  if ok and not null_ls.is_registered("golangci_lint") then
    local cache = require("null-ls.helpers").cache
    local command = golangci_command()
    null_ls.register(null_ls.builtins.diagnostics.golangci_lint.with({
      command = command,
      runtime_condition = cache.by_bufnr(function(params)
        return golangci_root(params.bufnr, command) ~= nil
      end),
    }))
  end
  vim.api.nvim_create_autocmd("DiagnosticChanged", {
    group = aug,
    callback = function(args)
      if vim.bo[args.buf].filetype == "go" then
        golangci_drop_duplicates(args.buf)
      end
    end,
  })
end

if utils.enabled(group, "dap") and utils.enabled(group, "dap_go") then
  -- nvim-dap is lazy-loaded, so the adapter is registered when it is set up,
  -- not at startup.
  utils.on_dap_setup("go", function()
    local ok_dap_go, dap_go = pcall(require, "dap-go")
    if ok_dap_go then
      dap_go.setup({
        delve = {
          path = vim.fn.stdpath("data") .. "/mason/bin/dlv",
          initialize_timeout_sec = 20,
          port = "${port}",
        },
      })
    end
  end)

  vim.api.nvim_create_autocmd("FileType", {
    group = aug,
    pattern = { "go", "gomod" },
    callback = function(args)
      local opts = { buffer = args.buf, silent = true }

      -- Tests are run and debugged with the <leader>T keys (neotest).
      map("n", "<leader>Gd", function()
        require("dap").continue()
      end, vim.tbl_extend("force", opts, { desc = "Debug file" }))
    end,
  })
end

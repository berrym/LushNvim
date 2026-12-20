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

  -- require("dap") first: it loads nvim-dap, which runs the setup above.
  local function dap_go()
    require("dap")
    return require("dap-go")
  end

  vim.api.nvim_create_autocmd("FileType", {
    group = aug,
    pattern = { "go", "gomod" },
    callback = function(args)
      local opts = { buffer = args.buf, silent = true }

      map("n", "<leader>Gd", function()
        require("dap").continue()
      end, vim.tbl_extend("force", opts, { desc = "Debug file" }))

      map("n", "<leader>GT", function()
        dap_go().debug_test()
      end, vim.tbl_extend("force", opts, { desc = "Debug test" }))

      map("n", "<leader>GL", function()
        dap_go().debug_last_test()
      end, vim.tbl_extend("force", opts, { desc = "Debug last test" }))
    end,
  })
end

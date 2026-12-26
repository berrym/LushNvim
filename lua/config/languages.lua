-- Language bundle definitions for LushNvim
-- Each bundle specifies defaults that M.languages = { "name" } auto-expands.
-- Users can still override individual tables -- bundles just provide defaults.

local M = {}

M.bundles = {
  c = {
    mason_null_ls = {
      "clangd",
      "clang-format",
      "mesonlsp",
      "checkmake",
      "autotools-language-server",
    },
    mason_dap = { "codelldb" },
    treesitter = { "c", "cpp", "cuda", "cmake", "meson", "make", "ninja", "objdump", "asm" },
    formatting_servers = { "c", "cpp", "objc", "objcpp", "cuda", "proto", "cmake", "meson" },
    lsp_configs = {
      clangd = {
        capabilities = {
          offsetEncoding = { "utf-8", "utf-16" },
          textDocument = {
            completion = {
              editsNearCursor = true,
            },
          },
        },
        cmd = {
          "clangd",
          "--background-index",
          "--clang-tidy",
          "--header-insertion=iwyu",
          "--completion-style=detailed",
          "--function-arg-placeholders",
          "--fallback-style=llvm",
          "--pch-storage=memory",
        },
        filetypes = { "c", "cpp", "objc", "objcpp", "cuda", "proto" },
        init_options = {
          usePlaceholders = true,
          completeUnimported = true,
          clangdFileStatus = true,
        },
        settings = {
          clangd = {
            InlayHints = {
              Enabled = true,
              ParameterNames = true,
              DeducedTypes = true,
              Designators = true,
            },
          },
        },
      },
    },
    enable_plugins = {},
  },
  python = {
    -- ty: types, hover, completion, navigation. ruff: lint, imports, format.
    -- Rules and the Python version belong in the project's pyproject.toml
    -- ([tool.ty]) or ty.toml, where `ty check` reads them too.
    mason_null_ls = { "ty", "ruff" },
    mason_dap = { "python" },
    treesitter = { "python" },
    formatting_servers = { "python" },
    lsp_configs = {
      ty = {
        cmd = { "ty", "server" },
        filetypes = { "python" },
        settings = {
          ty = {
            diagnosticMode = "openFilesOnly",
            -- ruff reports them too
            showSyntaxErrors = false,
          },
        },
      },
      ruff = {
        cmd = { "ruff", "server" },
        filetypes = { "python" },
        init_options = {
          settings = {
            -- A project's own ruff configuration wins; the settings below
            -- are for files without one.
            configurationPreference = "filesystemFirst",
            lineLength = 100,
            lint = { select = { "E", "F", "W", "I" } },
            format = { lineLength = 100 },
          },
        },
      },
    },
    enable_plugins = { dap_python = true, neotest_python = true },
  },
  go = {
    -- gopls only: it formats (as gofmt does), organizes imports, lints
    -- (staticcheck) and edits struct tags, so no gofumpt, goimports, revive
    -- or gomodifytags package. Settings that gopls already defaults to are
    -- left out; `gopls api-json` lists them all. golangci-lint runs only in
    -- projects that have a .golangci.* file (after/plugin/go.lua).
    mason_null_ls = { "gopls", "golangci-lint" },
    mason_dap = { "delve" },
    treesitter = { "go", "gomod", "gosum", "gowork", "gotmpl" },
    formatting_servers = { "go" },
    lsp_configs = {
      gopls = {
        cmd = { "gopls" },
        filetypes = { "go", "gomod", "gowork", "gotmpl" },
        settings = {
          gopls = {
            -- Standard gofmt output; true gives the stricter gofumpt. A
            -- gopls entry in M.lsp_configs replaces this whole table, so
            -- copy it there to change a setting.
            gofumpt = false,
            staticcheck = true,
            -- Known vulnerabilities in imported packages, as diagnostics
            vulncheck = "Imports",
            analyses = {
              shadow = true,
            },
            usePlaceholders = true,
            codelenses = {
              test = true,
            },
            hints = {
              assignVariableTypes = true,
              compositeLiteralFields = true,
              compositeLiteralTypes = true,
              constantValues = true,
              functionTypeParameters = true,
              ignoredError = true,
              parameterNames = true,
              rangeVariableTypes = true,
            },
            templateExtensions = { "gotmpl", "tmpl" },
            diagnosticsDelay = "500ms",
          },
        },
      },
    },
    enable_plugins = { dap_go = true, neotest_go = true },
  },
  rust = {
    mason_null_ls = {},
    mason_dap = { "codelldb" },
    treesitter = { "rust", "toml", "ron" },
    formatting_servers = { "rust" },
    lsp_configs = {},
    enable_plugins = { rustaceanvim = true, neotest_rust = true },
  },
  lua = {
    mason_null_ls = { "lua-language-server", "stylua" },
    mason_dap = {},
    treesitter = { "lua", "luap", "luadoc", "vim", "vimdoc" },
    formatting_servers = { "lua" },
    lsp_configs = {
      lua_ls = {
        cmd = { "lua-language-server" },
        filetypes = { "lua" },
        settings = {
          Lua = {
            diagnostics = {
              disable = { "missing-fields" },
              globals = { "vim" },
            },
            hint = { enable = true },
            -- StyLua (null-ls source) formats Lua; one formatter is enough
            format = { enable = false },
          },
        },
        -- lua_ls advertises formatting even when it is disabled above
        on_attach = function(client)
          client.server_capabilities.documentFormattingProvider = false
          client.server_capabilities.documentRangeFormattingProvider = false
        end,
        log_level = 2,
      },
    },
    enable_plugins = { lazydev = true },
  },
  web = {
    -- Generic web stack (HTML/CSS/JSON + emmet). For JS/TS, enable the
    -- `typescript` bundle. Formatting is delegated to prettierd — the
    -- built-in formatters in html/css/json LSPs are disabled below.
    mason_null_ls = {
      "html-lsp",
      "css-lsp",
      "json-lsp",
      "emmet-language-server",
      "prettierd",
    },
    mason_dap = {},
    treesitter = { "html", "css", "scss", "json" },
    formatting_servers = {
      "html",
      "css",
      "scss",
      "json",
      "jsonc",
      "yaml",
      "markdown",
    },
    lsp_configs = {
      html = {
        cmd = { "vscode-html-language-server", "--stdio" },
        filetypes = { "html", "htmldjango", "templ" },
        init_options = {
          configurationSection = { "html", "css", "javascript" },
          embeddedLanguages = { css = true, javascript = true },
          provideFormatter = false, -- prettierd handles formatting
        },
        settings = {
          html = {
            format = { templating = false, wrapLineLength = 120, wrapAttributes = "auto" },
            hover = { documentation = true, references = true },
            autoClosingTags = true,
          },
        },
      },
      cssls = {
        cmd = { "vscode-css-language-server", "--stdio" },
        filetypes = { "css", "scss", "less" },
        init_options = { provideFormatter = false },
        settings = {
          css = { validate = true, lint = { unknownAtRules = "ignore" } },
          scss = { validate = true, lint = { unknownAtRules = "ignore" } },
          less = { validate = true, lint = { unknownAtRules = "ignore" } },
        },
      },
      jsonls = {
        cmd = { "vscode-json-language-server", "--stdio" },
        filetypes = { "json", "jsonc" },
        init_options = { provideFormatter = false },
        settings = {
          json = {
            validate = { enable = true },
            -- schemas injected via before_init when schemastore is enabled
          },
        },
        before_init = function(_, config)
          local ok, schemastore = pcall(require, "schemastore")
          if ok then
            config.settings = config.settings or {}
            config.settings.json = config.settings.json or {}
            config.settings.json.schemas = schemastore.json.schemas()
          end
        end,
      },
      emmet_language_server = {
        cmd = { "emmet-language-server", "--stdio" },
        filetypes = {
          "css",
          "eruby",
          "html",
          "htmldjango",
          "javascript",
          "javascriptreact",
          "less",
          "pug",
          "sass",
          "scss",
          "svelte",
          "templ",
          "typescriptreact",
          "vue",
        },
        init_options = {
          showAbbreviationSuggestions = true,
          showExpandedAbbreviation = "always",
          showSuggestionsAsSnippets = false,
        },
      },
    },
    enable_plugins = { schemastore = true },
  },
  typescript = {
    -- First-class JS/TS stack: vtsls (VS Code-derived LSP, community standard 2026),
    -- eslint-lsp for code actions, prettierd for formatting, js-debug-adapter for DAP.
    mason_null_ls = {
      "vtsls",
      "eslint-lsp",
      "prettierd",
    },
    -- mason-nvim-dap source name ("js" -> js-debug-adapter); mason package
    -- names are silently dropped by its ensure_installed resolver.
    mason_dap = { "js" },
    treesitter = { "javascript", "typescript", "tsx", "jsdoc" },
    formatting_servers = {
      "javascript",
      "javascriptreact",
      "typescript",
      "typescriptreact",
      "vue",
      "svelte",
    },
    lsp_configs = {
      vtsls = {
        cmd = { "vtsls", "--stdio" },
        filetypes = {
          "javascript",
          "javascriptreact",
          "javascript.jsx",
          "typescript",
          "typescriptreact",
          "typescript.tsx",
        },
        settings = {
          typescript = {
            updateImportsOnFileMove = { enabled = "always" },
            suggest = { completeFunctionCalls = true },
            inlayHints = {
              parameterNames = { enabled = "literals" },
              parameterTypes = { enabled = true },
              variableTypes = { enabled = true },
              propertyDeclarationTypes = { enabled = true },
              functionLikeReturnTypes = { enabled = true },
              enumMemberValues = { enabled = true },
            },
          },
          javascript = {
            updateImportsOnFileMove = { enabled = "always" },
            suggest = { completeFunctionCalls = true },
            inlayHints = {
              parameterNames = { enabled = "literals" },
              variableTypes = { enabled = true },
              propertyDeclarationTypes = { enabled = true },
              functionLikeReturnTypes = { enabled = true },
              enumMemberValues = { enabled = true },
            },
          },
          vtsls = {
            experimental = {
              completion = { enableServerSideFuzzyMatch = true },
            },
            autoUseWorkspaceTsdk = true,
          },
        },
      },
      eslint = {
        cmd = { "vscode-eslint-language-server", "--stdio" },
        filetypes = {
          "javascript",
          "javascriptreact",
          "javascript.jsx",
          "typescript",
          "typescriptreact",
          "typescript.tsx",
          "vue",
          "svelte",
          "astro",
        },
        settings = {
          workingDirectories = { mode = "auto" },
          format = false, -- prettierd formats; eslint fixes via code action
        },
      },
    },
    enable_plugins = {
      dap_js = true,
      neotest_js = true,
      package_info = true,
      ts_error_translator = true,
      template_string = true,
    },
  },
  bash = {
    mason_null_ls = { "bash-language-server", "shfmt" },
    mason_dap = { "bash" }, -- mason-nvim-dap source name -> bash-debug-adapter
    treesitter = { "bash" },
    formatting_servers = { "sh", "bash", "zsh" },
    lsp_configs = {},
    enable_plugins = {},
  },
  toml = {
    -- tombi replaces taplo, which nvim-lspconfig deprecates (removed in 3.0)
    mason_null_ls = { "tombi" },
    mason_dap = {},
    treesitter = { "toml" },
    formatting_servers = {},
    lsp_configs = {
      tombi = {
        cmd = { "tombi", "lsp" },
        filetypes = { "toml" },
      },
    },
    enable_plugins = {},
  },
  yaml = {
    mason_null_ls = { "yaml-language-server" },
    mason_dap = {},
    treesitter = { "yaml" },
    formatting_servers = {},
    lsp_configs = {},
    enable_plugins = {},
  },
  ruby = {
    mason_null_ls = { "ruby-lsp", "solargraph" },
    mason_dap = {},
    treesitter = { "ruby" },
    formatting_servers = { "ruby" },
    lsp_configs = {
      ruby_lsp = {
        cmd = { "ruby-lsp" },
        filetypes = { "ruby", "eruby" },
        init_options = { "auto" },
      },
    },
    enable_plugins = {},
  },
  zig = {
    mason_null_ls = { "zls" },
    mason_dap = {},
    treesitter = { "zig" },
    formatting_servers = { "zig" },
    lsp_configs = {
      zls = {
        cmd = { "zls" },
        filetypes = { "zig" },
      },
    },
    enable_plugins = {},
  },
  docker = {
    mason_null_ls = { "dockerfile-language-server", "docker-compose-language-service" },
    mason_dap = {},
    treesitter = { "dockerfile" },
    formatting_servers = {},
    lsp_configs = {},
    enable_plugins = {},
  },
  perl = {
    mason_null_ls = { "perlnavigator" },
    mason_dap = {},
    treesitter = { "perl" },
    formatting_servers = {},
    lsp_configs = {
      perlnavigator = {
        cmd = { "perlnavigator" },
        filetypes = { "perl" },
      },
    },
    enable_plugins = {},
  },
  java = {
    mason_null_ls = { "jdtls", "google-java-format" },
    mason_dap = { "java-debug-adapter" },
    treesitter = { "java" },
    formatting_servers = { "java" },
    lsp_configs = {},
    enable_plugins = {},
  },
}

--- Expand a list of language names into config tables.
--- @param languages string[]
--- @return table with keys: mason_null_ls, mason_dap, treesitter, formatting_servers, lsp_configs, enable_plugins
M.expand = function(languages)
  local result = {
    mason_null_ls = {},
    mason_dap = {},
    treesitter = {},
    formatting_servers = {},
    lsp_configs = {},
    enable_plugins = {},
  }

  local seen_null_ls, seen_dap, seen_ts, seen_fmt = {}, {}, {}, {}

  for _, lang in ipairs(languages) do
    local bundle = M.bundles[lang]
    if not bundle then
      vim.notify("LushNvim: unknown language bundle '" .. lang .. "'", vim.log.levels.WARN)
      goto continue
    end

    for _, v in ipairs(bundle.mason_null_ls or {}) do
      if not seen_null_ls[v] then
        table.insert(result.mason_null_ls, v)
        seen_null_ls[v] = true
      end
    end
    for _, v in ipairs(bundle.mason_dap or {}) do
      if not seen_dap[v] then
        table.insert(result.mason_dap, v)
        seen_dap[v] = true
      end
    end
    for _, v in ipairs(bundle.treesitter or {}) do
      if not seen_ts[v] then
        table.insert(result.treesitter, v)
        seen_ts[v] = true
      end
    end
    for _, v in ipairs(bundle.formatting_servers or {}) do
      if not seen_fmt[v] then
        table.insert(result.formatting_servers, v)
        seen_fmt[v] = true
      end
    end
    for server, config in pairs(bundle.lsp_configs or {}) do
      if not result.lsp_configs[server] then
        result.lsp_configs[server] = config
      end
    end
    for key, val in pairs(bundle.enable_plugins or {}) do
      if result.enable_plugins[key] == nil then
        result.enable_plugins[key] = val
      end
    end

    ::continue::
  end

  return result
end

--- Helper: append values from src list into dst list, skipping duplicates.
local function merge_list(dst, src)
  local seen = {}
  for _, v in ipairs(dst) do
    seen[v] = true
  end
  for _, v in ipairs(src) do
    if not seen[v] then
      table.insert(dst, v)
      seen[v] = true
    end
  end
end

--- Apply language bundle defaults to a user config table.
--- Manual entries in the config always win (append-if-missing / set-if-nil).
--- @param config table the user config module (M)
M.apply = function(config)
  if not config.languages or #config.languages == 0 then
    return
  end

  local expanded = M.expand(config.languages)

  config.mason_ensure_installed = config.mason_ensure_installed or {}
  config.mason_ensure_installed.null_ls = config.mason_ensure_installed.null_ls or {}
  merge_list(config.mason_ensure_installed.null_ls, expanded.mason_null_ls)

  config.mason_ensure_installed.dap = config.mason_ensure_installed.dap or {}
  merge_list(config.mason_ensure_installed.dap, expanded.mason_dap)

  config.treesitter_ensure_installed = config.treesitter_ensure_installed or {}
  merge_list(config.treesitter_ensure_installed, expanded.treesitter)

  config.formatting_servers = config.formatting_servers or {}
  config.formatting_servers["null_ls"] = config.formatting_servers["null_ls"] or {}
  merge_list(config.formatting_servers["null_ls"], expanded.formatting_servers)

  config.lsp_configs = config.lsp_configs or {}
  for server, conf in pairs(expanded.lsp_configs) do
    if not config.lsp_configs[server] then
      config.lsp_configs[server] = conf
    end
  end

  config.enable_plugins = config.enable_plugins or {}
  for key, val in pairs(expanded.enable_plugins) do
    if config.enable_plugins[key] == nil then
      config.enable_plugins[key] = val
    end
  end
end

return M

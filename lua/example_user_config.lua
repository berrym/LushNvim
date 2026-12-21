-- config.lua is the lua file where user configuration for LushNvim happens
-- This file is a template that covers the most important aspects of configuring LushNvim
-- create a directory named user under the lua folder and copy this file to
-- lua/user/config.lua

local utils = require("config.utils")

local M = {}

-- Language bundles: the easiest way to set up language support.
-- Each bundle auto-configures LSP, formatters, DAP, treesitter, and mason packages.
-- Supported: "c", "python", "go", "rust", "lua", "typescript", "web", "bash",
--            "toml", "yaml", "ruby", "zig", "docker", "perl", "java"
-- Just list the languages you need -- bundles provide sensible defaults.
-- You can still override any individual table below (manual entries always win).
-- NOTE: "typescript" gives you first-class JS/TS (vtsls, eslint, js-debug-adapter,
-- package-info, ts-error-translator, template-string). "web" is for HTML/CSS/JSON.
M.languages = { "c", "python", "go", "rust", "lua", "typescript", "web", "bash", "toml", "yaml" }

-- options put here will override or add on to the default options
M.options = {
  opt = {
    autochdir = false, -- deprecated (don't set), breaks with some plugins, config.autocommands fixes this
    breakindent = true,
    breakindentopt = "shift:2,min:40,sbr",
    clipboard = "unnamedplus",
    colorcolumn = "100",
    confirm = true,
    cursorline = true,
    cursorlineopt = "number",
    expandtab = false,
    foldenable = true,
    foldmethod = "expr",
    foldexpr = "v:lua.vim.treesitter.foldexpr()",
    foldlevel = 99,
    foldlevelstart = 99,
    foldopen = "jump,block,hor,mark,percent,quickfix,search,tag,undo",
    guicursor = "n-v-c-sm:block,i-ci-ve:ver25,r-cr-o:hor20",
    mouse = "a",
    hidden = true,
    hlsearch = true,
    ignorecase = true,
    incsearch = true,
    laststatus = 3,
    -- linebreak = true,
    number = true,
    numberwidth = 6,
    softtabstop = 8,
    shiftwidth = 8,
    relativenumber = true,
    scrolloff = 8,
    sessionoptions = "blank,buffers,curdir,folds,help,tabpages,winsize,winpos,terminal,localoptions",
    sidescrolloff = 8,
    -- showbreak = "=>>",
    showmode = false,
    signcolumn = "yes",
    smartcase = true,
    swapfile = false,
    tabstop = 8,
    textwidth = 100,
    termguicolors = true,
    undofile = true,
    wrap = false,
    writebackup = false,
  },
}

-- add any null-ls sources you want here (uncomment what you want or add your own)
-- function paramater 'b' is shorthand for builtins.
M.setup_sources = function(b)
  return {
    -- b.completion.tags,
    -- b.formatting.clang_format,
    -- b.formatting.stylua,
    -- b.formatting.cbfmt,
    -- b.formatting.shfmt,
    -- b.formatting.gofumpt, -- gopls formats (set gofumpt = true in its settings for gofumpt)
    -- b.formatting.goimports_reviser, -- gopls handles imports better
    -- b.formatting.black, -- Replaced by ruff LSP
    -- b.formatting.prettierd.with({
    --   filetypes = {
    --     "javascript",
    --     "javascriptreact",
    --     "typescript",
    --     "typescriptreact",
    --     "html",
    --     "css",
    --   },
    -- }),
    -- b.formatting.cmake_format,
    -- b.diagnostics.checkmake,
    -- b.diagnostics.pylint, -- Replaced by ruff LSP
    -- b.diagnostics.revive, -- gopls staticcheck covers this
    -- b.diagnostics.cmake_lint,
    -- b.code_actions.gitrebase,
    -- b.code_actions.gitsigns,
    -- b.code_actions.refactoring,
    -- b.hover.dictionary,
  }
end

-- add mason sources to auto-install (uncomment what you want or add your own)
M.mason_ensure_installed = {
  null_ls = {
    --   "autotools-language-server",
    --   "basedpyright",
    --   "ruff", -- Replaces black, pylint, isort - all-in-one linter/formatter
    --   "black", -- Replaced by ruff
    --   "checkmake",
    --   "clang-format",
    --   "clangd",
    --   "codelldb",
    --   "css-lsp",
    --   "gopls",
    --   "gofumpt", -- not needed: gopls has gofumpt built in (off by default)
    --   "goimports-reviser", -- gopls handles imports natively (faster)
    --   "html-lsp",
    --   "json-lsp",
    "lua-language-server",
    --   "mesonlsp",
    --   "prettierd",
    --   "pylint", -- Replaced by ruff
    --   "revive", -- gopls staticcheck covers most linting
    --   "ruby-lsp",
    --   "rubyfmt",
    --   NOTE: For rust-analyzer, use `rustup component add rust-analyzer` instead
    --   This keeps rust-analyzer version synced with your toolchain (recommended by rustaceanvim)
    --   "shfmt",
    "stylua",
    --   "vtsls",
    -- },
    -- dap = {
    --   "python",
  },
}

-- add servers to be used for auto formatting here (uncomment what you want or add your own)
M.formatting_servers = {
  ["null_ls"] = {
    -- "bash",
    -- "c",
    -- "cmake",
    -- "cpp",
    -- "css",
    -- "cuda",
    -- "go",
    -- "html",
    -- "javascript",
    -- "javascriptreact",
    -- "json",
    "lua",
    -- "markdown",
    -- "meson",
    -- "objc",
    -- "objcpp",
    -- "proto",
    -- "python",
    -- "ruby",
    -- "rust",
    -- "sh",
    -- "typescript",
    -- "typescriptreact",
    -- "zsh",
  },
}

-- add treesitter parsers (uncomment what you want or add your own, these don't hurt to install)
M.treesitter_ensure_installed = {
  -- "asm",
  -- "bash",
  -- "c",
  -- "cmake",
  -- "comment",
  -- "cpp",
  -- "css",
  -- "csv",
  -- "cuda",
  -- "diff",
  -- "disassembly",
  -- "dockerfile",
  -- "xml",
  -- "gitattributes",
  -- "gitcommit",
  -- "gitignore",
  -- "glsl",
  -- "go",
  -- "gomod",
  -- "gosum",
  -- "haskell",
  -- "html",
  -- "hyprlang",
  -- "java",
  -- "javascript",
  -- "jsdoc",
  -- "json",
  -- "json5",
  -- "jsonc",
  -- "latex",
  "lua",
  "luap",
  "luau",
  -- "make",
  -- "markdown",
  -- "meson",
  -- "ninja",
  -- "objdump",
  -- "printf",
  -- "python",
  -- "regex",
  -- "ron",
  -- "ruby",
  -- "rust",
  -- "scss",
  -- "toml",
  -- "tsx",
  -- "verilog",
  -- "wgsl",
  -- "yaml",
}

-- Set any to false that you want disabled in here.
-- take a look at the autocommands file in lua/config for more information
-- Default value is true if left blank
M.autocommands = {
  auto_reload = true, -- Auto-reload buffers when files change externally
  format_on_save = false, -- BufWritePre → vim.lsp.buf.format. Off by default.
  error_log = true, -- Append error messages to <state>/lush-errors.log (:LushErrors)
  cmp = true,
  css_colorizer = true,
  remember_file_state = true,
  session_saved_notification = true,
  treesitter_folds = true,
  whitespace_cleanup = true,
  -- Go (after/plugin/go.lua): organize imports and format before a write,
  -- and format when leaving Insert mode. <leader>GF toggles per buffer.
  go_format_on_save = true,
  go_format_on_insert_leave = true,
  go_inlay_hints = true, -- show gopls inlay hints without pressing <leader>uh
  go_golangci_lint = true, -- lint with golangci-lint in projects that have a .golangci.* file
}

-- Updating. LushNvim says so when the repository has something new, and
-- :LushUpdate brings this machine up to date. See "Updating" in the README.
M.updates = {
  -- Look for updates after the start (a fetch at most once a day). It only
  -- tells you; nothing is changed until you run :LushUpdate.
  check = true,
  -- :LushBump, once the smoke test has passed: "ask" shows the updated
  -- plugins and asks before it commits and pushes lazy-lock.json; "auto"
  -- does both without asking, unless something is not as expected.
  push = "ask",
}

-- set to false to disable plugins
-- Default value is true if left blank
M.enable_plugins = {
  aerial = true,
  autopairs = true,
  autotag = true,
  bufferline = true,
  cmp = true,
  colorizer = true,
  copilot = true,
  context = true,
  dap = true,
  -- Tests: neotest on <leader>T. The neotest_<lang> adapter flags are set
  -- by the language bundles.
  neotest = true,
  diffview = true,
  flash = true,
  gitsigns = true,
  img_clip = true,
  lazydev = true,
  lsp = true,
  lualine = true,
  neotree = true,
  noice = true,
  notify = true,
  null_ls = true,
  project = true,
  rainbow = true,
  scope = true,
  session_manager = true,
  snacks = true,
  -- snacks.nvim modules (master toggle is `snacks` above; granular below)
  snacks_bigfile = true, -- auto-disable expensive features on huge files
  snacks_quickfile = true, -- render first frame before plugins load (fast startup)
  snacks_input = true, -- prettier vim.ui.input prompts
  snacks_words = true, -- highlight same-word occurrences under cursor
  snacks_bufdelete = true, -- buffer-aware :bdelete that keeps window layouts
  snacks_dashboard = true, -- start screen (LUSH NVIM ASCII + buttons)
  snacks_debug = true, -- Snacks.debug.inspect/log/backtrace helpers
  snacks_git = true, -- git utilities (browse remote, etc.)
  snacks_gitbrowse = true, -- open current line/file on GitHub/GitLab
  snacks_lazygit = true, -- floating lazygit with auto-themed colors + nvim-remote
  snacks_indent = true, -- indent guides + scope highlighting (replaces ibl)
  snacks_rename = true, -- rename file + update LSP imports
  snacks_scroll = true, -- smooth cursor scroll (replaces neoscroll)
  snacks_terminal = true, -- floating/split terminals (replaces toggleterm)
  snacks_toggle = true, -- the :map() helper used by <leader>u* toggles
  snacks_win = true, -- floating-window helper (used by claudecode terminal)
  snacks_zen = true, -- focused single-buffer mode + dim (replaces zen-mode/twilight)
  telescope = true,
  treesitter = true,
  trouble = true,
  ufo = true,
  whichkey = true,
  -- Rust
  rustaceanvim = true,
  -- JS/TS (auto-enabled by the "typescript" language bundle)
  dap_js = true,
  package_info = true,
  ts_error_translator = true,
  template_string = true,
  -- Web (auto-enabled by the "web" language bundle)
  schemastore = true,
}

-- add extra plugins in here
-- NOTE: rustaceanvim is now a core plugin in lazy.lua, toggle via enable_plugins.rustaceanvim
M.plugins = {
  -- Colorschemes. The one chosen in M.custom_conf below must be listed here.
  {
    "folke/tokyonight.nvim",
    lazy = false,
    cond = M.enable_plugins.tokyonight,
    config = function()
      require("user.plugin-configs.tokyonight")
    end,
  },
  {
    "catppuccin/nvim",
    lazy = false,
    cond = M.enable_plugins.catppuccin,
    config = function()
      require("user.plugin-configs.catppuccin")
    end,
  },
  {
    "EdenEast/nightfox.nvim",
    lazy = false,
    cond = M.enable_plugins.nightfox,
    config = function()
      require("user.plugin-configs.nightfox")
    end,
  },
}

M.lsp_configs = {
  -- C/C++: clangd with clang-tidy, background indexing, and inlay hints
  -- clangd = {
  --   capabilities = { offsetEncoding = { "utf-8", "utf-16" } },
  --   cmd = {
  --     "clangd",
  --     "--background-index",
  --     "--clang-tidy",
  --     "--header-insertion=iwyu",
  --     "--completion-style=detailed",
  --     "--function-arg-placeholders",
  --     "--fallback-style=llvm",
  --   },
  --   filetypes = { "c", "cpp", "objc", "objcpp", "cuda", "proto" },
  --   init_options = { usePlaceholders = true, completeUnimported = true },
  --   settings = { clangd = { InlayHints = { Enabled = true, ParameterNames = true } } },
  -- },
  lua_ls = {
    cmd = { "lua-language-server" },
    filetypes = { "lua" },
    settings = {
      Lua = {
        diagnostics = {
          disable = { "missing-fields" },
          globals = { "vim" },
        },
        hint = {
          enable = true,
        },
        -- StyLua (null-ls source) formats Lua; one formatter is enough
        format = {
          enable = false,
        },
      },
    },
    -- lua_ls advertises formatting even when it is disabled above
    on_attach = function(client)
      client.server_capabilities.documentFormattingProvider = false
      client.server_capabilities.documentRangeFormattingProvider = false
    end,
    log_level = 2,
  },
  -- Python: basedpyright (type checking) + ruff (linting/formatting)
  -- basedpyright = {
  --   cmd = { "basedpyright-langserver", "--stdio" },
  --   filetypes = { "python" },
  --   settings = {
  --     basedpyright = {
  --       disableOrganizeImports = true, -- ruff handles this
  --       analysis = {
  --         autoSearchPaths = true,
  --         diagnosticMode = "openFilesOnly",
  --         useLibraryCodeForTypes = true,
  --         typeCheckingMode = "standard", -- "off", "basic", "standard", "strict", "all"
  --         ignore = { "*" }, -- ruff handles linting
  --       },
  --     },
  --   },
  -- },
  -- ruff = {
  --   cmd = { "ruff", "server" },
  --   filetypes = { "python" },
  --   init_options = {
  --     settings = {
  --       lineLength = 100,
  --       lint = {
  --         select = { "E", "F", "W", "I" }, -- pyflakes/pycodestyle + isort
  --       },
  --     },
  --   },
  -- },
  -- Go: the "go" bundle configures gopls (gofmt, staticcheck, vulncheck,
  -- code lenses, inlay hints). An entry here replaces the bundle's whole
  -- gopls table, so start from the one in lua/config/languages.lua:
  -- gopls = {
  --   cmd = { "gopls" },
  --   filetypes = { "go", "gomod", "gowork", "gotmpl" },
  --   settings = {
  --     gopls = {
  --       gofumpt = true, -- stricter formatting than gofmt
  --       staticcheck = true,
  --       ["local"] = "example.com/yourmodule", -- group these imports last
  --     },
  --   },
  -- },
  -- tombi = {
  --   cmd = { "tombi", "lsp" },
  --   filetypes = { "toml" },
  -- },
  -- ruby_lsp = {
  --   cmd = { "ruby-lsp" },
  --   filetypes = { "ruby", "eruby" },
  --   init_options = { "auto" },
  -- },
}

-- add extra configuration options here, like extra autocmds etc.
-- feel free to create your own separate files and require them in here
M.custom_conf = function()
  -- greeting upon startup
  utils.notify_info("Here be dragons! Fear is the mind killer.", "<== lususnaturae ==>")

  -- set color scheme (any scheme available through :LushColors picker)
  utils.colors("catppuccin-macchiato")
  -- utils.colors("carbonfox")
  -- utils.colors("nightfox")
  -- utils.colors("duskfox")
  -- utils.colors("tokyonight-night")
  -- utils.colors("catppuccin-nvim")

  -- statusline style: lush | evil | fox | tokyonight | catppuccin | minimal | auto
  -- runtime switch with :LushStatusline or <leader>ul (live preview + persist)
  utils.statusline("lush")

  -- require("user.usercommands") -- example of using a file for custom usercommands
end

-- Language bundle expansion (only runs if M.languages is set)
-- Merges bundle defaults into tables above; manual entries always win.
pcall(function()
  require("config.languages").apply(M)
end)

return M

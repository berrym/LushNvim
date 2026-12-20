-- ╔═══════════════════════════════════════════════════════════════════════════╗
-- ║                          LushNvim Keybindings                             ║
-- ╠═══════════════════════════════════════════════════════════════════════════╣
-- ║  Leader Groups:                                                           ║
-- ║    <leader>a  AI/Claude     󰚩    <leader>b  Buffer      󰈔                ║
-- ║    <leader>c  Code/LSP           <leader>d  Debug                        ║
-- ║    <leader>f  Find               <leader>g  Git                          ║
-- ║    <leader>n  Explorer     󰙅    <leader>q  Quit        󰗼                ║
-- ║    <leader>s  Session      󱂬    <leader>t  Tab         󰓩                ║
-- ║    <leader>u  UI                 <leader>w  Window                       ║
-- ║    <leader>x  Diagnostics  󰒡                                              ║
-- ╚═══════════════════════════════════════════════════════════════════════════╝

local exist, user_config = pcall(require, "user.config")
local group = exist and type(user_config) == "table" and user_config.enable_plugins or {}
local enabled = require("config.utils").enabled

-- ══════════════════════════════════════════════════════════════════════════════
-- [1] Leader Key Setup (set in init.lua for early availability)
-- ══════════════════════════════════════════════════════════════════════════════
-- NOTE: mapleader is set in init.lua before lazy.nvim loads to ensure
-- <leader> mappings in after/plugin files use the correct key

local M = {}

-- ══════════════════════════════════════════════════════════════════════════════
-- [2] Helper Functions
-- ══════════════════════════════════════════════════════════════════════════════
-- Tracked wrapper — every mapping goes into the LushNvim keymap registry
-- so :LushReload can clear them when features are disabled in user.config.
local map = require("config.utils").map

-- ══════════════════════════════════════════════════════════════════════════════
-- [3] Direct Window Navigation (Ctrl+h/j/k/l)
-- ══════════════════════════════════════════════════════════════════════════════
map("n", "<C-h>", "<C-w>h", { desc = "Focus left window" })
map("n", "<C-j>", "<C-w>j", { desc = "Focus down window" })
map("n", "<C-k>", "<C-w>k", { desc = "Focus up window" })
map("n", "<C-l>", "<C-w>l", { desc = "Focus right window" })

-- ══════════════════════════════════════════════════════════════════════════════
-- [4] Bracket Navigation
-- ══════════════════════════════════════════════════════════════════════════════

-- Buffer navigation (bracket style)
if enabled(group, "bufferline") then
  map("n", "[b", "<CMD>BufferLineCyclePrev<CR>", { desc = "Previous buffer" })
  map("n", "]b", "<CMD>BufferLineCycleNext<CR>", { desc = "Next buffer" })
end

-- Tab navigation (bracket style)
map("n", "[t", "<CMD>tabprevious<CR>", { desc = "Previous tab" })
map("n", "]t", "<CMD>tabnext<CR>", { desc = "Next tab" })

-- Diagnostic navigation (bracket style)
map("n", "[d", vim.diagnostic.goto_prev, { desc = "Previous diagnostic" })
map("n", "]d", vim.diagnostic.goto_next, { desc = "Next diagnostic" })

-- ══════════════════════════════════════════════════════════════════════════════
-- [5] Leader Groups (Alphabetical)
-- ══════════════════════════════════════════════════════════════════════════════

-- ──────────────────────────────────────────────────────────────────────────────
-- <leader>a: AI/Claude Code 󰚩
-- ──────────────────────────────────────────────────────────────────────────────
if enabled(group, "claudecode") then
  map("v", "<leader>as", "<CMD>ClaudeCodeSend<CR>", { desc = "Send selection to Claude" })
  map({ "n", "v" }, "<leader>ac", "<CMD>ClaudeCodeAdd<CR>", { desc = "Add to Claude context" })
  map("n", "<leader>ab", "<CMD>ClaudeCodeAdd %<CR>", { desc = "Add buffer to context" })
  map("n", "<leader>at", "<CMD>ClaudeCodeTreeAdd<CR>", { desc = "Add file from tree" })
  -- +Diff subgroup
  map("n", "<leader>ada", "<CMD>ClaudeCodeDiffAccept<CR>", { desc = "Accept diff" })
  map("n", "<leader>add", "<CMD>ClaudeCodeDiffDeny<CR>", { desc = "Deny diff" })
  -- Review what changed since a marked point (lua/lush/review.lua). Meant for
  -- auto mode, where edits land without a diff to approve.
  map("n", "<leader>am", function()
    require("lush.review").mark()
  end, { desc = "Mark review point" })
  map("n", "<leader>aM", function()
    require("lush.review").clear()
  end, { desc = "Clear review point" })
  if enabled(group, "diffview") then
    map("n", "<leader>av", function()
      require("lush.review").review()
    end, { desc = "Review changes since mark" })
  end
  if enabled(group, "gitsigns") then
    map("n", "<leader>aq", function()
      require("lush.review").hunks()
    end, { desc = "Changed hunks to quickfix" })
  end
end

-- Embedded-terminal keys. Skipped in external mode (claudecode_terminal =
-- false), where Claude runs in its own terminal pane and these have nothing
-- to act on.
if enabled(group, "claudecode") and enabled(group, "claudecode_terminal") then
  map("n", "<leader>aa", "<CMD>ClaudeCode<CR>", { desc = "Toggle Claude Code terminal" })
  map("n", "<leader>af", "<CMD>ClaudeCodeFocus<CR>", { desc = "Focus Claude Code" })
  map("n", "<leader>ar", "<CMD>ClaudeCode --resume<CR>", { desc = "Resume conversation" })
  map("n", "<leader>aR", "<CMD>ClaudeCode --continue<CR>", { desc = "Continue conversation" })
  -- +Position subgroup; the commands are defined in after/plugin/claudecode.lua
  map("n", "<leader>awl", "<CMD>ClaudeCodeLeft<CR>", { desc = "Window left" })
  map("n", "<leader>awr", "<CMD>ClaudeCodeRight<CR>", { desc = "Window right" })
  map("n", "<leader>awt", "<CMD>ClaudeCodeTop<CR>", { desc = "Window top" })
  map("n", "<leader>awb", "<CMD>ClaudeCodeBottom<CR>", { desc = "Window bottom" })
end

-- ──────────────────────────────────────────────────────────────────────────────
-- <leader>b: Buffer 󰈔
-- ──────────────────────────────────────────────────────────────────────────────
if enabled(group, "bufferline") then
  map("n", "<leader>bb", "<CMD>Telescope buffers previewer=false<CR>", { desc = "Buffer picker" })
  map("n", "<leader>bf", "<CMD>Telescope buffers<CR>", { desc = "Find buffer" })
  map("n", "<leader>bj", "<CMD>BufferLinePick<CR>", { desc = "Jump to buffer" })
  map("n", "<leader>bn", "<CMD>BufferLineCycleNext<CR>", { desc = "Next buffer" })
  map("n", "<leader>bp", "<CMD>BufferLineCyclePrev<CR>", { desc = "Previous buffer" })
  map("n", "<leader>bo", "<CMD>BufferLineCloseOthers<CR>", { desc = "Close other buffers" })
  map("n", "<leader>bh", "<CMD>BufferLineCloseLeft<CR>", { desc = "Close buffers to left" })
  map("n", "<leader>bl", "<CMD>BufferLineCloseRight<CR>", { desc = "Close buffers to right" })
  map("n", "<leader>bP", "<CMD>BufferLineTogglePin<CR>", { desc = "Pin/unpin buffer" })
  -- Direct buffer jumping by ordinal position (numbers = "ordinal" in bufferline opts)
  for i = 1, 9 do
    map(
      "n",
      "<leader>" .. i,
      "<CMD>BufferLineGoToBuffer " .. i .. "<CR>",
      { desc = "Go to buffer " .. i }
    )
  end
  map("n", "<leader>bW", "<CMD>noautocmd w<CR>", { desc = "Save without formatting" })
end

if enabled(group, "snacks") then
  map("n", "<leader>bd", function()
    require("snacks").bufdelete()
  end, { desc = "Delete buffer" })
end

-- Buffer reload (always available)
map("n", "<leader>br", "<CMD>checktime<CR>", { desc = "Reload buffer" })
map("n", "<leader>bR", "<CMD>e!<CR>", { desc = "Force reload (discard changes)" })

-- ──────────────────────────────────────────────────────────────────────────────
-- <leader>c: Code/LSP  (LSP bindings added in lsp.lua LspAttach)
-- ──────────────────────────────────────────────────────────────────────────────
if enabled(group, "trouble") then
  map(
    "n",
    "<leader>cs",
    "<cmd>Trouble symbols toggle focus=false<cr>",
    { desc = "Symbols (Trouble)" }
  )
  map(
    "n",
    "<leader>cl",
    "<cmd>Trouble lsp toggle focus=false win.position=right<cr>",
    { desc = "LSP info (Trouble)" }
  )
end

-- ──────────────────────────────────────────────────────────────────────────────
-- <leader>d: Debug  (keybindings in lazy.lua nvim-dap spec, keys-triggered loading)
-- ──────────────────────────────────────────────────────────────────────────────

-- ──────────────────────────────────────────────────────────────────────────────
-- <leader>f: Find
-- ──────────────────────────────────────────────────────────────────────────────
if enabled(group, "telescope") then
  map("n", "<leader>ff", "<CMD>Telescope git_files<CR>", { desc = "Find files (git)" })
  map("n", "<leader>fF", "<CMD>Telescope find_files<CR>", { desc = "Find all files" })
  map("n", "<leader>fg", "<CMD>Telescope live_grep<CR>", { desc = "Live grep" })
  map("n", "<leader>fw", "<CMD>Telescope grep_string<CR>", { desc = "Grep word under cursor" })
  map("n", "<leader>fb", "<CMD>Telescope buffers<CR>", { desc = "Buffers" })
  map("n", "<leader>fh", "<CMD>Telescope help_tags<CR>", { desc = "Help tags" })
  map("n", "<leader>fr", "<CMD>Telescope oldfiles<CR>", { desc = "Recent files" })
  map("n", "<leader>fp", "<CMD>Telescope projects<CR>", { desc = "Projects" })
  map("n", "<leader>fa", "<CMD>Telescope aerial<CR>", { desc = "Aerial symbols" })
  map("n", "<leader>fm", "<CMD>Telescope marks<CR>", { desc = "Marks" })
  map("n", "<leader>fR", "<CMD>Telescope resume<CR>", { desc = "Resume search" })
end

-- ──────────────────────────────────────────────────────────────────────────────
-- <leader>g: Git  (hunks via gitsigns on_attach)
-- ──────────────────────────────────────────────────────────────────────────────
if enabled(group, "snacks_lazygit") then
  map("n", "<leader>gg", function()
    require("snacks").lazygit()
  end, { desc = "Lazygit" })
  map("n", "<leader>gl", function()
    require("snacks").lazygit.log()
  end, { desc = "Lazygit log (cwd)" })
  map("n", "<leader>gL", function()
    require("snacks").lazygit.log_file()
  end, { desc = "Lazygit log (current file)" })
end

if enabled(group, "snacks") then
  map("n", "<leader>gB", function()
    require("snacks").gitbrowse()
  end, { desc = "Git browse" })
end

-- ──────────────────────────────────────────────────────────────────────────────
-- <leader>n: Explorer 󰙅
-- ──────────────────────────────────────────────────────────────────────────────
if enabled(group, "neotree") then
  -- Returns the visible neo-tree window id and its current side, or nil if closed.
  local function neotree_state()
    local ok, manager = pcall(require, "neo-tree.sources.manager")
    if not ok then
      return nil
    end
    local ok2, state = pcall(manager.get_state, "filesystem")
    if not ok2 or not state or not state.winid or not vim.api.nvim_win_is_valid(state.winid) then
      return nil
    end
    local cfg = vim.api.nvim_win_get_config(state.winid)
    if cfg.relative and cfg.relative ~= "" then
      return state.winid, "float"
    end
    local col = vim.api.nvim_win_get_position(state.winid)[2]
    return state.winid, (col == 0) and "left" or "right"
  end

  -- Toggle behavior with side-switching: closed→open, same-side→close,
  -- other-side→reopen on this side.
  local function toggle_side(side)
    local _, current_side = neotree_state()
    if current_side == side then
      vim.cmd("Neotree close")
      return
    end
    vim.g.lush_neotree_position = side
    pcall(vim.cmd, "Neotree close")
    pcall(vim.cmd, "Neotree show " .. side)
  end

  map("n", "<leader>nl", function()
    toggle_side("left")
  end, { desc = "Toggle left" })
  map("n", "<leader>nr", function()
    toggle_side("right")
  end, { desc = "Toggle right" })

  -- Fullscreen (in current window) — sets intent so the position guard
  -- doesn't snap it back to a side.
  map("n", "<leader>nn", function()
    vim.g.lush_neotree_position = "current"
    vim.cmd("Neotree toggle current")
  end, { desc = "Toggle fullscreen" })

  -- Float reveal — intent set so guard skips floating windows.
  map("n", "<leader>nf", function()
    vim.g.lush_neotree_position = "float"
    vim.cmd("Neotree reveal float")
  end, { desc = "Toggle float" })
end

-- ──────────────────────────────────────────────────────────────────────────────
-- <leader>q: Quit 󰗼
-- ──────────────────────────────────────────────────────────────────────────────
map("n", "<leader>qq", "<CMD>qa<CR>", { desc = "Quit all" })
map("n", "<leader>qQ", "<CMD>qa!<CR>", { desc = "Quit without saving" })
map("n", "<leader>qw", "<CMD>close<CR>", { desc = "Close window" })
map("n", "<leader>qb", function()
  require("config.utils").safe_close_buffer()
end, { desc = "Close buffer" })
map("n", "<leader>qa", "<CMD>wqa<CR>", { desc = "Save all and quit" })

-- ──────────────────────────────────────────────────────────────────────────────
-- <leader>s: Session 󱂬
-- ──────────────────────────────────────────────────────────────────────────────
if enabled(group, "session_manager") then
  map("n", "<leader>ss", function()
    require("persisted").save()
  end, { desc = "Save session" })
  map("n", "<leader>sl", "<CMD>Telescope persisted<CR>", { desc = "Load session" })
  map("n", "<leader>so", function()
    require("persisted").load({ last = true })
  end, { desc = "Open last session" })
  map("n", "<leader>sd", "<CMD>Telescope persisted<CR>", { desc = "Delete session (<C-d>)" })
  map("n", "<leader>sn", function()
    -- Fresh workspace: close everything, stay in current project CWD
    local cwd = vim.fn.getcwd()
    require("persisted").stop() -- stop recording so this clean state doesn't overwrite the saved session
    vim.cmd("%bdelete!")
    vim.cmd("enew")
    vim.cmd("cd " .. vim.fn.fnameescape(cwd))
    local ok_utils, u = pcall(require, "config.utils")
    if ok_utils and u.enabled(u.get_plugin_group(), "neotree") then
      vim.cmd("Neotree toggle left")
    end
    u.notify_info(vim.fn.fnamemodify(cwd, ":t") .. " (fresh)", "Session")
  end, { desc = "Fresh workspace (keep project)" })
end

-- ──────────────────────────────────────────────────────────────────────────────
-- <leader>t: Tab 󰓩
-- ──────────────────────────────────────────────────────────────────────────────
map("n", "<leader>tn", "<CMD>tabnew<CR>", { desc = "New tab" })
map("n", "<leader>tc", "<CMD>tabclose<CR>", { desc = "Close tab" })
map("n", "<leader>to", "<CMD>tabonly<CR>", { desc = "Close other tabs" })
map("n", "<leader>tp", "<CMD>tabprevious<CR>", { desc = "Previous tab" })

-- Terminal tools (via snacks.terminal — see after/plugin/terminal.lua)
if enabled(group, "snacks_terminal") then
  map("n", "<leader>tk", function()
    require("snacks").terminal.toggle("tokei", {
      win = { position = "float", border = "rounded", width = 0.85, height = 0.85 },
    })
  end, { desc = "Tokei" })
  map("n", "<leader>tb", function()
    require("config.terminal").btop_toggle()
  end, { desc = "Btop" })
  map("n", "<leader>tg", function()
    require("config.terminal").gdu_toggle()
  end, { desc = "Gdu" })
end

-- ──────────────────────────────────────────────────────────────────────────────
-- <leader>u: UI Toggles (core toggles provided by snacks.lua)
-- ──────────────────────────────────────────────────────────────────────────────
if enabled(group, "snacks_zen") then
  map("n", "<leader>uz", function()
    require("snacks").zen()
  end, { desc = "Toggle zen mode" })
  map("n", "<leader>uZ", function()
    require("snacks").zen.zoom()
  end, { desc = "Toggle zen zoom (single window)" })
  map("n", "<leader>ut", function()
    require("snacks").dim()
  end, { desc = "Toggle dim (twilight)" })
end

if enabled(group, "notify") then
  map("n", "<leader>un", function()
    require("notify").dismiss()
  end, { desc = "Dismiss notifications" })
end

-- Colorscheme picker (lowercase uc; snacks.lua moved conceallevel toggle to uC)
map("n", "<leader>uc", "<CMD>LushColors<CR>", { desc = "Colorscheme picker" })

-- Statusline style picker
map("n", "<leader>ul", "<CMD>LushStatusline<CR>", { desc = "Statusline picker" })

-- Feature toggle picker — enable/disable any enable_plugins flag with persistence
map("n", "<leader>uF", "<CMD>LushFeatures<CR>", { desc = "Feature toggle picker" })

-- Status panel + health checks
map("n", "<leader>uS", "<CMD>LushStatus<CR>", { desc = "Status panel" })
map("n", "<leader>uH", "<CMD>LushHealth<CR>", { desc = "Health check" })

-- Layout escape hatch (moved to uR to free uL for snacks Relative Number toggle)
map("n", "<leader>uR", "<CMD>LushLayoutReset<CR>", { desc = "Reset layout state" })

-- Config reload
map("n", "<leader>ur", "<CMD>LushReload<CR>", { desc = "Reload config (options/keymaps)" })

-- ──────────────────────────────────────────────────────────────────────────────
-- <leader>w: Window
-- ──────────────────────────────────────────────────────────────────────────────
map("n", "<leader>wv", "<CMD>vsplit<CR>", { desc = "Vertical split" })
map("n", "<leader>ws", "<CMD>split<CR>", { desc = "Horizontal split" })
map("n", "<leader>wc", "<CMD>close<CR>", { desc = "Close window" })
map("n", "<leader>wo", "<CMD>only<CR>", { desc = "Close other windows" })
map("n", "<leader>ww", "<C-w>p", { desc = "Switch to last window" })
map("n", "<leader>w=", "<C-w>=", { desc = "Equalize window sizes" })
map("n", "<leader>w+", "<CMD>resize +5<CR>", { desc = "Increase height" })
map("n", "<leader>w-", "<CMD>resize -5<CR>", { desc = "Decrease height" })
map("n", "<leader>w>", "<CMD>vertical resize +5<CR>", { desc = "Increase width" })
map("n", "<leader>w<", "<CMD>vertical resize -5<CR>", { desc = "Decrease width" })

-- Maximize toggle
local _maximized = false
map("n", "<leader>wm", function()
  if _maximized then
    vim.cmd("wincmd =")
    _maximized = false
  else
    vim.cmd("wincmd _")
    vim.cmd("wincmd |")
    _maximized = true
  end
end, { desc = "Toggle maximize window" })

-- Maximize width only (useful for side-by-side diffs on narrow displays)
map("n", "<leader>wM", "<C-w>|", { desc = "Maximize window width" })

-- Arrow key resizing (intuitive, 2-line increments)
map("n", "<C-Up>", "<CMD>resize +2<CR>", { desc = "Increase height" })
map("n", "<C-Down>", "<CMD>resize -2<CR>", { desc = "Decrease height" })
map("n", "<C-Right>", "<CMD>vertical resize +2<CR>", { desc = "Increase width" })
map("n", "<C-Left>", "<CMD>vertical resize -2<CR>", { desc = "Decrease width" })

-- Move windows (swap position in layout)
map("n", "<leader>wH", "<C-w>H", { desc = "Move window far left" })
map("n", "<leader>wJ", "<C-w>J", { desc = "Move window far bottom" })
map("n", "<leader>wK", "<C-w>K", { desc = "Move window far top" })
map("n", "<leader>wL", "<C-w>L", { desc = "Move window far right" })

-- ──────────────────────────────────────────────────────────────────────────────
-- <leader>x: Diagnostics 󰒡
-- ──────────────────────────────────────────────────────────────────────────────
-- Tests (neotest; adapters in after/plugin/neotest.lua). The same keys in
-- every language. require("neotest") loads the plugin on first use.
if enabled(group, "neotest") then
  local function neotest()
    return require("neotest")
  end
  map("n", "<leader>Tn", function()
    neotest().run.run()
  end, { desc = "Run nearest test" })
  map("n", "<leader>Tf", function()
    neotest().run.run(vim.fn.expand("%"))
  end, { desc = "Run tests in file" })
  map("n", "<leader>Ta", function()
    neotest().run.run(vim.uv.cwd())
  end, { desc = "Run all tests (project)" })
  map("n", "<leader>Tl", function()
    neotest().run.run_last()
  end, { desc = "Run last test again" })
  map("n", "<leader>Td", function()
    neotest().run.run({ strategy = "dap" })
  end, { desc = "Debug nearest test" })
  map("n", "<leader>Tx", function()
    neotest().run.stop()
  end, { desc = "Stop running tests" })
  map("n", "<leader>Tw", function()
    neotest().watch.toggle(vim.fn.expand("%"))
  end, { desc = "Watch file (rerun on change)" })
  map("n", "<leader>To", function()
    neotest().output.open({ enter = true, auto_close = true })
  end, { desc = "Show test output" })
  map("n", "<leader>TO", function()
    neotest().output_panel.toggle()
  end, { desc = "Toggle output panel" })
  map("n", "<leader>Ts", function()
    neotest().summary.toggle()
  end, { desc = "Toggle test tree" })
  map("n", "]T", function()
    neotest().jump.next({ status = "failed" })
  end, { desc = "Next failed test" })
  map("n", "[T", function()
    neotest().jump.prev({ status = "failed" })
  end, { desc = "Previous failed test" })
end

if enabled(group, "trouble") then
  map("n", "<leader>xx", "<cmd>Trouble diagnostics toggle<cr>", { desc = "All diagnostics" })
  map(
    "n",
    "<leader>xX",
    "<cmd>Trouble diagnostics toggle filter.buf=0<cr>",
    { desc = "Buffer diagnostics" }
  )
  map("n", "<leader>xL", "<cmd>Trouble loclist toggle<cr>", { desc = "Location list" })
  map("n", "<leader>xQ", "<cmd>Trouble qflist toggle<cr>", { desc = "Quickfix list" })
end

-- ══════════════════════════════════════════════════════════════════════════════
-- [6] Text Operations
-- ══════════════════════════════════════════════════════════════════════════════

-- Move lines/blocks with Alt+j/k
map("x", "<A-j>", ":m '>+1<CR>gv=gv", { desc = "Move selection down" })
map("x", "<A-k>", ":m '<-2<CR>gv=gv", { desc = "Move selection up" })

-- ══════════════════════════════════════════════════════════════════════════════
-- [7] Misc Mappings
-- ══════════════════════════════════════════════════════════════════════════════

-- Clear search highlighting and dismiss notifications
map("n", "<Esc>", function()
  vim.cmd.nohlsearch()
  pcall(function()
    require("notify").dismiss({ silent = true })
  end)
end, { desc = "Clear highlights / dismiss notifications" })

-- Alpha dashboard
if enabled(group, "snacks_dashboard") then
  map("n", "<leader>;", function()
    require("snacks").dashboard()
  end, { desc = "Dashboard" })
end

-- Flash jump motions
if enabled(group, "flash") then
  local function flash_jump()
    require("flash").jump()
  end
  local function flash_ts()
    require("flash").treesitter()
  end
  local function flash_remote()
    require("flash").remote()
  end
  local function flash_ts_search()
    require("flash").treesitter_search()
  end
  local function flash_toggle()
    require("flash").toggle()
  end

  map({ "n", "x", "o" }, "s", flash_jump, { desc = "Flash jump" })
  map({ "n", "x", "o" }, "S", flash_ts, { desc = "Flash treesitter" })
  map("o", "r", flash_remote, { desc = "Remote flash" })
  map({ "o", "x" }, "R", flash_ts_search, { desc = "Treesitter search" })
  map("c", "<C-s>", flash_toggle, { desc = "Toggle flash search" })

  -- Legacy keymap kept for muscle memory; <leader>j now jumps via flash.
  map("n", "<leader>j", flash_jump, { desc = "Flash jump (word)" })
end

-- Snacks scratch buffers
if enabled(group, "snacks") then
  map("n", "<leader>.", function()
    require("snacks").scratch()
  end, { desc = "Toggle scratch buffer" })
  map("n", "<leader>S", function()
    require("snacks").scratch.select()
  end, { desc = "Select scratch buffer" })
  map("n", "<leader>rn", function()
    require("snacks").rename.rename_file()
  end, { desc = "Rename file" })
end

-- Clear search highlight
map("n", "m", "<CMD>noh<CR>", { desc = "Clear search highlight" })

-- Which-key help
if enabled(group, "whichkey") then
  map("n", "<leader>?", function()
    require("which-key").show({ global = false })
  end, { desc = "Show keymaps" })
end

-- Notify dismiss (ESC in insert mode)
if enabled(group, "notify") then
  map("i", "<ESC>", "<CMD>lua require('notify').dismiss()<CR><ESC>")
end

-- UFO folds
if enabled(group, "ufo") then
  map("n", "zR", "<CMD>lua require('ufo').openAllFolds()<CR>", { desc = "Open all folds" })
  map("n", "zM", "<CMD>lua require('ufo').closeAllFolds()<CR>", { desc = "Close all folds" })
end

-- Image paste
if enabled(group, "img_paste") then
  map("n", "<leader>p", "<CMD>PasteImage<CR>", { desc = "Paste clipboard image" })
end

-- Aerial (code map) - now under Find group via telescope
if enabled(group, "aerial") then
  map("n", "<leader>uA", "<CMD>AerialToggle<CR>", { desc = "Toggle aerial" })
end

-- ══════════════════════════════════════════════════════════════════════════════
-- [8] Terminal Mappings
-- ══════════════════════════════════════════════════════════════════════════════

-- Window switching from terminal
map("t", "<C-w>h", "<C-\\><C-n><C-w>h")
map("t", "<C-w>j", "<C-\\><C-n><C-w>j")
map("t", "<C-w>k", "<C-\\><C-n><C-w>k")
map("t", "<C-w>l", "<C-\\><C-n><C-w>l")

-- Direct Ctrl+hjkl navigation from terminal
map("t", "<C-h>", "<C-\\><C-n><C-w>h")
map("t", "<C-j>", "<C-\\><C-n><C-w>j")
map("t", "<C-k>", "<C-\\><C-n><C-w>k")
map("t", "<C-l>", "<C-\\><C-n><C-w>l")

-- Terminal-mode <C-\>: leave terminal mode (snacks.terminal toggle is on <C-t>).
if enabled(group, "snacks_terminal") then
  map("t", "<C-\\>", "<C-\\><C-n>", { desc = "Exit terminal mode" })
end

-- ══════════════════════════════════════════════════════════════════════════════
-- [9] Diffview
-- ══════════════════════════════════════════════════════════════════════════════

if enabled(group, "diffview") then
  map("n", "<leader>go", function()
    local lib = require("diffview.lib")
    if lib.get_current_view() then
      vim.cmd.DiffviewClose()
    else
      vim.cmd.DiffviewOpen()
    end
  end, { desc = "Toggle diffview" })
  map("n", "<leader>gh", "<CMD>DiffviewFileHistory %<CR>", { desc = "File history" })
  map("n", "<leader>gH", "<CMD>DiffviewFileHistory<CR>", { desc = "Branch history" })
  map("v", "<leader>gh", ":DiffviewFileHistory<CR>", { desc = "Selection history" })
end

-- ══════════════════════════════════════════════════════════════════════════════
-- [10] Gitsigns on_attach Callback
-- ══════════════════════════════════════════════════════════════════════════════

if enabled(group, "gitsigns") then
  M.gitsigns = function()
    return function(bufnr)
      local gs = require("gitsigns")
      local function opts(desc)
        return { buffer = bufnr, desc = desc }
      end

      -- Hunk navigation (bracket style) [c ]c
      map("n", "]c", function()
        if vim.wo.diff then
          return "]c"
        end
        vim.schedule(function()
          gs.nav_hunk("next")
        end)
        return "<Ignore>"
      end, { buffer = bufnr, expr = true, desc = "Next git hunk" })

      map("n", "[c", function()
        if vim.wo.diff then
          return "[c"
        end
        vim.schedule(function()
          gs.nav_hunk("prev")
        end)
        return "<Ignore>"
      end, { buffer = bufnr, expr = true, desc = "Previous git hunk" })

      -- Git operations under <leader>g
      map("n", "<leader>gs", gs.stage_hunk, opts("Stage hunk"))
      map("n", "<leader>gr", gs.reset_hunk, opts("Reset hunk"))
      map("n", "<leader>gS", gs.stage_buffer, opts("Stage buffer"))
      map("n", "<leader>gR", gs.reset_buffer, opts("Reset buffer"))
      map("n", "<leader>gp", gs.preview_hunk, opts("Preview hunk"))
      map("n", "<leader>gb", function()
        gs.blame_line({ full = true })
      end, opts("Blame line (full)"))
      map("n", "<leader>gd", gs.diffthis, opts("Diff this"))
      map("n", "<leader>gD", function()
        gs.diffthis("~")
      end, opts("Diff root"))
      map("n", "<leader>gT", gs.preview_hunk_inline, opts("Preview hunk inline"))
      map("n", "<leader>gL", gs.toggle_current_line_blame, opts("Toggle line blame"))

      -- Visual mode stage/reset
      map("v", "<leader>gs", function()
        gs.stage_hunk({ vim.fn.line("."), vim.fn.line("v") })
      end, opts("Stage hunk"))
      map("v", "<leader>gr", function()
        gs.reset_hunk({ vim.fn.line("."), vim.fn.line("v") })
      end, opts("Reset hunk"))
    end
  end
end

-- ══════════════════════════════════════════════════════════════════════════════
-- [11] Insert/Command Mode Mappings
-- ══════════════════════════════════════════════════════════════════════════════

-- Insert mode navigation
map("i", "<C-d>", "<left><c-o>/[\"';)>}\\]]<cr><c-o><CMD>noh<cr><right>")
map("i", "<C-b>", "<C-o>0")
map("i", "<C-a>", "<C-o>A")

-- Command mode
map("c", "<C-p>", "<Up>")
map("c", "<C-n>", "<Down>")

return M

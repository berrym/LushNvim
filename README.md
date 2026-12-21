# LushNvim

## About

LushNvim is a fully featured IDE-like Neovim configuration that you can understand in an afternoon and master in a day.

The big Neovim distros — LazyVim, AstroNvim, NvChad — give you everything out of the box, but they wrap Neovim in layers of abstraction. Want to change a keybinding? Learn their keybinding API. Want to configure an LSP server? Use their LSP wrapper. Want to add a language? Navigate their extras system. The power is there, but the cost is that customization requires learning the distro itself, not just Neovim. For many developers that's days of reading documentation before they can confidently change anything.

LushNvim solves the opposite problem. It uses native Neovim APIs directly — `vim.keymap.set`, `vim.lsp.config`, `vim.api.nvim_create_autocmd` — with no abstraction layer in between. Every plugin config lives in its own file under `after/plugin/`. You can open any single file and understand it completely without tracing through framework internals. The entire config is flat Lua that reads top to bottom.

What makes it work as a handoff:

- **One file to customize** — `lua/user/config.lua` controls everything: plugins, LSP servers, formatters, debuggers, treesitter parsers, and autocommand behavior. Toggle any feature with a single boolean.
- **Language bundles** — set `M.languages = { "python", "go", "rust" }` and get LSP, formatting, debugging, and treesitter configured automatically. Override any default with a manual entry that always wins.
- **No abstraction tax** — what you learn configuring LushNvim is Neovim itself. That knowledge transfers everywhere.
- **Built-in diagnostics** — `:checkhealth lush` verifies your setup, `:LushInfo` shows what's active in the current buffer.
- **Full IDE functionality** — LSP with autocompletion, DAP debugging with persistent breakpoints, git integration, file explorer, fuzzy finding, session management, and more. No compromises on capability.


## Prerequisites

- Neovim v0.11.0+ (uses `vim.lsp.config`, `vim.opt.winborder`, and other 0.11 APIs)
- `git`, `make`, `pip`, `python3`, `npm`, `node`, `cargo`, `ripgrep`
- A [Nerd Font](https://www.nerdfonts.com/) for proper icon rendering
- Resolve `EACCESS` permissions with npm: https://docs.npmjs.com/resolving-eacces-permissions-errors-when-installing-packages-globally

### Optional

- `lazygit` — integrated floating git UI via `<leader>gg` (auto-themed to nvim colorscheme)
- `fd` — faster file finding for Telescope
- `btop` — process management via `<leader>tb`
- `gdu` — disk usage analytics via `<leader>tg`
- `tokei` — project lines of code via `<leader>tk`


## Installation

LushNvim installs next to your normal Neovim setup, not over it. It gets its own command, `lushnvim`, and its own directories; plain `nvim` keeps using `~/.config/nvim` as before.

    $ curl -fsSL https://raw.githubusercontent.com/berrym/LushNvim/master/scripts/install.sh | bash

To read the script before running it:

    $ curl -fsSLO https://raw.githubusercontent.com/berrym/LushNvim/master/scripts/install.sh
    $ less install.sh
    $ bash install.sh

The installer checks for Neovim 0.12 or later, git and a C compiler, clones the config, creates your settings file from the example, writes the command to `~/.local/bin`, and installs the plugins, tools and parsers. To update afterwards, see [Updating](#updating).

| Option | Effect |
|--------|--------|
| `--alias NAME` | Also install a shorter command, e.g. `--alias lvi` |
| `--name NAME` | Use another app name and command than `lushnvim` |
| `--link DIR` | Use a checkout you already have (linked, not cloned) |
| `--branch REF`, `--repo URL` | Install another branch, tag or fork |
| `--bin DIR` | Put the command somewhere other than `~/.local/bin` |
| `--no-bootstrap` | Leave plugin and tool installation to the first start |
| `--uninstall` | Remove the command, the config and its data |

Pass options to the piped form after `-s --`, for example `... | bash -s -- --alias lvi`.

| What | Where |
|------|-------|
| Config (this repository) | `~/.config/lushnvim` |
| Plugins, Mason tools, sessions | `~/.local/share/lushnvim` |
| Logs, undo history, views | `~/.local/state/lushnvim` |
| Command | `~/.local/bin/lushnvim` |

The command is a two-line script that starts `nvim` with `NVIM_APPNAME=lushnvim`. Terminals opened inside LushNvim do not inherit that, so `nvim` typed there is plain Neovim.

### As your main Neovim config

To have plain `nvim` start LushNvim, clone or link the repository as `~/.config/nvim`:

    $ git clone https://github.com/berrym/LushNvim.git ~/.config/nvim
    $ cp ~/.config/nvim/lua/example_user_config.lua ~/.config/nvim/lua/user/config.lua


## Configuration

LushNvim is configured through a single file, `lua/user/config.lua` in the config directory (`~/.config/lushnvim/lua/user/config.lua` after a normal install). The installer creates it from `lua/example_user_config.lua`; it is yours, and git does not track it, so updates never touch it.

### Language Bundles

The fastest way to set up language support. Add one line to your config and get LSP, formatting, debugging, and treesitter configured automatically:

```lua
M.languages = { "c", "python", "go", "rust", "lua", "web", "bash", "toml", "yaml" }
```

Each bundle auto-populates `mason_ensure_installed`, `lsp_configs`, `treesitter_ensure_installed`, and `formatting_servers` with sensible defaults. You can still override any individual table — manual entries always take precedence over bundle defaults.

Available bundles: `c` (includes cmake + meson), `python`, `go`, `rust`, `lua`, `web` (JS/TS/HTML/CSS/JSON), `bash`, `toml`, `yaml`, `ruby`, `zig`, `docker`, `perl`, `java`

### Manual Configuration

For full control, configure each table individually in `lua/user/config.lua`:

- **`M.enable_plugins`** — toggle any plugin on/off (default: everything enabled)
- **`M.lsp_configs`** — per-server LSP configuration
- **`M.mason_ensure_installed`** — tools to auto-install via Mason (LSP servers, formatters, DAP adapters)
- **`M.treesitter_ensure_installed`** — language parsers
- **`M.formatting_servers`** — filetypes mapped to formatters
- **`M.setup_sources()`** — null-ls sources (formatters, linters, code actions)
- **`M.autocommands`** — toggle autocommand behaviors
- **`M.plugins`** — add extra plugins
- **`M.custom_conf()`** — custom startup hook (colorscheme, user commands, etc.)

Both approaches can be combined — use bundles for the base and override specific settings manually.


## Post Installation

- Run `nvim` and let LushNvim download and configure its requirements.
- This process can take several minutes on first launch.
- On first run, if no user config exists, LushNvim will show a welcome message.
  - Run `:LushInit` to automatically create your config from the example template.
  - Or manually: `cp lua/example_user_config.lua lua/user/config.lua`
- After the initial setup, close and reopen nvim.
- Run `:checkhealth lush` to verify everything is installed correctly.


## Updating

LushNvim tells you when there is something to update. A few seconds after it starts it compares your installation with the repository and says so in one notice, for example `2 new commits in origin/master. Run :LushUpdate to bring this machine up to date.` It asks the repository at most once a day, stays quiet when there is no network, and changes nothing by itself.

### Bring this machine up to date

1. Run `:LushUpdate`.
2. Read the report. If it ends with `Restart LushNvim to finish`, restart. If not, you are done.

That is all there is to remember. `:LushUpdate` does these things in order:

- pulls the new commits of the config (fast-forward only),
- puts every plugin on the commit `lazy-lock.json` names, installs new plugins and removes the ones no longer used,
- installs the Mason tools and treesitter parsers the config asks for,
- reloads the config when that is enough to apply the change, and tells you to restart when it is not.

It is safe to run at any time, also when nothing is new, and also after a `git pull` by hand: it then does the remaining steps.

Your settings in `lua/user/config.lua` are never touched. When an update changed the example settings, the report says so and `:LushUpdate example` shows what is new, for you to copy over what you want.

If something is wrong after an update, `:LushUpdate undo` returns the config and the plugins to where the update started.

| Command | What it does |
|---------|--------------|
| `:LushUpdate` | Bring this machine up to date with the repository |
| `:LushUpdate undo` | Go back to where the last update started |
| `:LushUpdate example` | Show what the last update changed in the example settings |
| `:LushUpdate check` | Look for updates now instead of waiting for the daily check |
| `:LushStatus` | Shows, under "Updates", where the config and the plugins stand |

When `:LushUpdate` does not pull, it says why and leaves the config as it was:

| Report | What to do |
|--------|------------|
| `uncommitted changes in ...` | You have edited files of the config. Commit or stash them, then run `:LushUpdate` again. A change to `lazy-lock.json` alone does not count. |
| `... have gone separate ways` | You have commits of your own and the repository has new ones. Run `git pull --rebase` in the config directory, then `:LushUpdate`. |
| `could not reach the remote` | No network, or no access to the repository. Try again later. |

To turn the daily notice off, set `check = false` in `M.updates` in `lua/user/config.lua`.

If LushNvim does not start at all, the same update from a shell:

```sh
cd ~/.config/lushnvim
git pull --ff-only
lushnvim --headless -c "luafile scripts/bootstrap.lua"
```

To go back to an earlier commit from a shell, use `git reset --keep <commit>` in place of the pull, then the same last line.

### Newer plugins and tools

Which plugin versions LushNvim runs is recorded in `lazy-lock.json`, and `:LushUpdate` only follows that file. Moving the plugins themselves to newer versions is the job of whoever maintains the repository (you, if this is your own copy or fork). It is one command:

1. Run `:LushBump` on a checkout that has no uncommitted changes and is level with the remote.
2. Answer its one question, or let it be (see below).
3. Restart LushNvim. On your other machines, run `:LushUpdate`.

`:LushBump` does these things in order:

- runs the smoke test first, so that a failure afterwards can only come from the update,
- moves every plugin to its newest commit and every Mason tool that has a newer version to that version,
- runs the smoke test again,
- if it fails: puts the lock file, the plugins and the tools back as they were, and shows what failed,
- if it passes: shows the plugins that changed, commits `lazy-lock.json` and pushes it.

Before the commit and the push it asks once: commit and push, keep the update without committing, or undo it. The push is an ordinary one. It carries one commit that changes one file, and it is refused, never forced, when the remote has moved in the meantime.

To skip the question, set `push = "auto"` in `M.updates`. The changed plugins are still shown, and it still asks when something is not as expected: the smoke test passes with more warnings than before, the remote has moved, or a file other than `lazy-lock.json` changed.

The smoke test shows that the config starts and that every language bundle loads. It cannot show that every plugin still behaves, so the question is the place to notice a plugin you did not expect to move.

Mason tool versions are not recorded in the repository. `:LushBump` updates the tools on the machine it runs on; on other machines, `:Mason` and `U` does the same.


## Health Check and Diagnostics

LushNvim includes built-in commands for inspection, configuration, and reload:

| Command | Description |
|---------|-------------|
| `:checkhealth lush` / `:LushHealth` | Full diagnostic: nvim version, external tools, mason packages, LSP servers, shims, treesitter parsers, snacks modules, registry health |
| `:LushStatus` | At-a-glance config panel: colorscheme, statusline, enabled features, snacks modules, LSP clients, DAP adapters |
| `:LushInfo` | Current buffer's LSP clients, formatters, linters, DAP adapter, treesitter status |
| `:LushFeatures` | Telescope picker to toggle any `enable_plugins` flag with persistence and auto-reload (`<Tab>` to multi-select, `<C-a>` to batch-apply) |
| `:LushColors` | Live-preview colorscheme picker; selection persists to `user/config.lua` |
| `:LushStatusline` | Live-preview statusline style picker; selection persists |
| `:LushUpdate` | Bring this machine up to date with the repository: pull the config, put the plugins on the `lazy-lock.json` commits, install missing tools and parsers. See [Updating](#updating) |
| `:LushBump` | For maintainers: move plugins and tools to their newest versions, run the smoke test, undo on failure, commit and push `lazy-lock.json` on success |
| `:LushReload` | Hot-reload config — clears tracked keymaps and options, re-runs after/plugin, restarts LSPs |
| `:LushLayoutReset` | Escape hatch when a Claude diff layout gets stuck |
| `:LushInit` | Create `user/config.lua` from the example template (first-run helper) |

`:LushReload` is reload-aware:
- **Keymap registry** — every keymap LushNvim binds is tracked; on reload they're cleared first so disabled features actually unbind.
- **Option registry** — same for `vim.opt`; removing an option from `M.options` actually unsets it on reload.
- **after/plugin re-source** — every plugin's setup is re-run, so config changes take effect without restart.
- **LSP restart** — already-attached clients pick up new `lsp_configs` automatically.

### Smoke test

`scripts/smoke.sh` starts Neovim with this config, opens one sample file per enabled language bundle, loads the debugger, runs `:LushReload` and `:checkhealth lush`, and fails if anything raised an error. Run it before committing a `lazy-lock.json` bump or a config change:

```sh
scripts/smoke.sh
```

It takes about 30 seconds and exits non-zero on failure. It reads nothing from standard input and leaves the keyboard alone, so it runs the same from a terminal, in CI, from a git hook or from an agent, and Ctrl-C stops it without leaving anything behind. Deprecation notices and other warnings are listed but do not fail the run. Sample files live in a throwaway directory; when adding a bundle to `languages.lua`, add its sample to `scripts/smoke.lua`.

GitHub Actions runs the same test on Linux and macOS, on Neovim 0.12 and the current stable release, for every push to `master` (`.github/workflows/ci.yml`), together with `stylua --check`. To try another Neovim build locally: `LUSH_SMOKE_NVIM=/path/to/nvim scripts/smoke.sh`. The runners start with no plugins installed, so `scripts/bootstrap.lua` first waits for the plugins, Mason packages and treesitter parsers to install. It works the same way on a new machine:

```sh
nvim --headless -c "luafile scripts/bootstrap.lua"
```

### Shims

Workarounds for things outside this config (a Neovim bug, a plugin calling a deprecated function) live in `lua/lush/shims.lua`, each with the condition under which it can be deleted. `:checkhealth lush` tests those conditions and warns when a shim is no longer needed.


## Keybindings

LushNvim uses a mnemonic keybinding system with which-key integration. Press `<leader>` (space) and wait to see available groups with icons.

### Leader Groups

| Prefix | Purpose | Description |
|--------|---------|-------------|
| `<leader>a` | AI/Claude | Claude Code integration |
| `<leader>b` | Buffer | Buffer management |
| `<leader>c` | Code/LSP | LSP actions (code action, rename, format) |
| `<leader>d` | Debug | DAP debugging (breakpoints, step, terminate) |
| `<leader>T` | Test | Run and debug tests in any language (neotest) |
| `<leader>f` | Find | Telescope searches |
| `<leader>g` | Git | Git operations and hunks |
| `<leader>n` | Explorer | Neo-tree file explorer |
| `<leader>q` | Quit | Quit and close operations |
| `<leader>s` | Session | Session save/load |
| `<leader>t` | Tab | Tab management |
| `<leader>u` | UI | UI toggles + Lush pickers (features, status, health, colors, statusline) |
| `<leader>w` | Window | Window splits and navigation |
| `<leader>x` | Diagnostics | Trouble diagnostics |

### Language-Specific Leader Groups

| Prefix | Language | Examples |
|--------|----------|----------|
| `<leader>C` | C/C++ | Switch header/source, compile, debug |
| `<leader>G` | Go | Organize imports, struct tags, implement interface, `go mod tidy`, toggle autoformat |
| `<leader>p` | Python | Organize imports, fix all, format |
| `<leader>r` | Rust | Hover actions, runnables, expand macro |

Go buffers format themselves: imports are organized and the file is formatted (standard gofmt output, through gopls) before every write, and the file is formatted again whenever you leave Insert mode. `<leader>GF` turns both off for the current buffer; `go_format_on_save` and `go_format_on_insert_leave` in `M.autocommands` turn them off for good. Inlay hints (parameter names, inferred types, constant values) are on in Go buffers from the start; `<leader>uh` toggles them and `go_inlay_hints = false` leaves them off.

In a Go project that has a `.golangci.yml` (or `.yaml`, `.toml`, `.json`), [golangci-lint](https://golangci-lint.run/) runs on every save and adds its findings as diagnostics; findings gopls already shows are not repeated. Projects without that file are not linted by it. A `golangci-lint` on your `PATH` is preferred over Mason's, and a config file it cannot load is reported once. `go_golangci_lint = false` turns it off.

### Direct Navigation

| Key | Action |
|-----|--------|
| `Ctrl+h/j/k/l` | Navigate between windows |
| `[b` / `]b` | Previous/next buffer |
| `[t` / `]t` | Previous/next tab |
| `[d` / `]d` | Previous/next diagnostic |
| `[c` / `]c` | Previous/next git hunk |
| `<C-\>` | Toggle terminal |
| `<Esc>` | Clear search highlights / dismiss notifications |

### Testing

Tests are run the same way in every language, through [neotest](https://github.com/nvim-neotest/neotest). The plugin loads the first time one of these keys is pressed.

| Key | Action |
|-----|--------|
| `<leader>Tn` | Run the nearest test |
| `<leader>Tf` | Run the tests in the current file |
| `<leader>Ta` | Run all tests in the project |
| `<leader>Tl` | Run the last test again |
| `<leader>Td` | Debug the nearest test (nvim-dap) |
| `<leader>Tx` | Stop running tests |
| `<leader>Tw` | Watch the current file and rerun on change |
| `<leader>To` / `<leader>TO` | Show a test's output / toggle the output panel |
| `<leader>Ts` | Toggle the test tree |
| `]T` / `[T` | Next / previous failed test |

Failures appear as diagnostics on the failing line (so also in Trouble, `<leader>xx`) and in the quickfix list. Each language bundle brings its adapter: Go (neotest-golang), Python (neotest-python, pytest), Rust (rustaceanvim) and JS/TS (Vitest and Jest; the project's `package.json` decides which one runs).

### Debugging

| Key | Action |
|-----|--------|
| `<leader>db` | Toggle breakpoint |
| `<leader>dB` | Conditional breakpoint |
| `<leader>dc` | Start / continue debugging |
| `<leader>di` | Step into |
| `<leader>do` | Step over |
| `<leader>dO` | Step out |
| `<leader>dt` | Terminate debug session |
| `<leader>du` | Toggle DAP UI |

### Common Operations

| Key | Action |
|-----|--------|
| `<leader>;` | Dashboard |
| `<leader>ff` | Find files |
| `<leader>fg` | Live grep |
| `<leader>nl` | Neo-tree left |
| `<leader>gg` | Lazygit (auto-themed) |
| `<leader>gl` | Lazygit log (cwd) |
| `<leader>gL` | Lazygit log (current file) |
| `<leader>xx` | Diagnostics |
| `<leader>?` | Show keymaps |

### Lush pickers and toggles

| Key | Action |
|-----|--------|
| `<leader>uF` | `:LushFeatures` — toggle enable_plugins flags |
| `<leader>uS` | `:LushStatus` — config status panel |
| `<leader>uH` | `:LushHealth` — health report (opens in a new tab) |
| `<leader>uc` | `:LushColors` — colorscheme picker |
| `<leader>ul` | `:LushStatusline` — statusline style picker |
| `<leader>ur` | `:LushReload` — hot-reload config |
| `<leader>uR` | `:LushLayoutReset` — recover from stuck layout |
| `s` / `S` | Flash jump / treesitter (replaces hop) |


## Basic Usage

- On startup you'll be greeted with a dashboard with common actions.
  - What options appear depends on what features you have enabled and if you're in a git repo.
- LushNvim uses which-key so pressing `<leader>` (space) shows all available actions.
  - `?` will bring up buffer local keybindings in special windows (e.g. Neo-tree).
- `<C-\>` (Ctrl+backslash) toggles a floating terminal.
- Neo-tree file explorer: `<leader>nl` (left), `<leader>nr` (right), `<leader>nf` (float).
- Bufferline: `[b`/`]b` for quick buffer navigation, `<leader>b` for more options.
- Sessions: `<leader>ss` to save, `<leader>sl` to load, `l` on the dashboard for last session.
- LSP: autocompletion works out of the box, `<leader>c` for code actions, `<leader>xx` for diagnostics.
- Lazy package manager: `:Lazy` to manage plugins. Extra plugins added via `M.plugins` in user config.
- Mason: `:Mason` to manage LSP servers, formatters, and debuggers.
- CWD management: automatically changes to project root (via project.nvim) when inside a project, falls back to file directory otherwise. Special buffers (terminals, floating windows) never affect CWD.

### Claude Code: embedded or external

With the `claudecode` plugin enabled, `enable_plugins.claudecode_terminal` picks where Claude Code runs:

- **`true` (default) — embedded.** `<leader>aa` toggles Claude in a Neovim terminal split, and `<leader>aw` moves it left/right/top/bottom.
- **`false` — external.** Neovim never opens a Claude terminal. Start `claude --ide` in a separate terminal pane (Ghostty split, tmux pane, ...) from the project root, or run `/ide` inside an already-running session. The terminal keys (`<leader>aa`, `af`, `ar`, `aR`, `aw`) are not bound.

Both modes keep the editor integration: proposed edits open as a diff in a new tab (`<leader>ada` accept, `<leader>add` deny), and `<leader>as` / `<leader>ac` / `<leader>ab` / `<leader>at` send selections and files to Claude. Diffs only open when Claude has to ask permission for an edit; with edits auto-accepted there is nothing to approve.

Toggle it with `:LushFeatures`. Restart Neovim after switching if an embedded Claude session is still open.

### Reviewing what Claude changed

When edits are auto-accepted there is no diff to approve, so these keys review the work afterwards. A review point is a snapshot of the working tree; it touches neither the index nor the stash list, and lasts until Neovim exits.

| Key | Action |
|-----|--------|
| `<leader>am` | Mark a review point. Gutter signs and `]c` / `[c` now show only what changed since then |
| `<leader>av` | Toggle a diffview of everything changed since the review point, commits included (uncommitted changes when none is set) |
| `<leader>aq` | Put every changed hunk, plus new files, into the quickfix list; step through with `]q` / `[q` |
| `<leader>aM` | Clear the review point; gutter signs compare against the index again |

Typical loop: mark, give Claude the task, review when it stops, mark again. While a review point is set, hunk staging (`<leader>gs`) is relative to it too, so clear it before staging by hunk.


## Project Structure

```
lua/
  config/           Core configuration (do not modify for personal settings)
    autocommands.lua    Autocommand definitions (layout guardians, format-on-save, etc.)
    keybindings.lua     Global keybindings (via utils.map for reload-aware tracking)
    languages.lua       Language bundle definitions
    lazy.lua            Plugin specifications (lean — most setup lives in after/plugin/)
    lsp.lua             LSP and completion setup
    options.lua         Default Neovim options
    usercommands.lua    :LushInfo, :LushStatus, :LushHealth, :LushReload, :LushUpdate, etc.
    utils.lua           Utility functions + keymap/option registries
  user/             Your personal configuration
    config.lua          Main user config (copy from example_user_config.lua)
    usercommands.lua    Custom user commands
    plugin-configs/     Custom plugin configurations
  lush/
    health.lua          :checkhealth lush module
    dashboard.lua       snacks.dashboard config (header, keys, footer)
    projects.lua        Project picker (restore session or fresh workspace)
    review.lua          Review points for agent edits
    rustup.lua          rust-analyzer for the toolchain a project pins
    shims.lua           Temporary workarounds and when to delete them
    snacks_opts.lua     snacks.nvim opts builder (reload-aware)
    state.lua           State that survives :LushReload (registries, Claude position)
    update.lua          :LushUpdate, :LushBump and the notice that something is new
    statuslines/        Lualine style definitions (lush, fox, evil, etc.)
after/plugin/       Plugin-specific configuration (one file per plugin/feature)
scripts/            install.sh: the installer; smoke.sh + smoke.lua: the smoke test;
                    bootstrap.lua: installs what the config asks for; bump.lua: the installing half of :LushBump
.github/workflows/  CI: StyLua check and the smoke test on Linux and macOS
init.lua            Entry point
```

## snacks.nvim cluster

LushNvim leans on `snacks.nvim` (folke) for many features that used to be
separate plugins. Each snacks module is opt-in via a granular flag:

| Flag | Module | Replaces / Provides |
|------|--------|---------------------|
| `snacks_dashboard` | dashboard | Start screen (replaces alpha-nvim) |
| `snacks_indent` | indent + scope | Indent guides (replaces indent-blankline) |
| `snacks_scroll` | scroll | Smooth cursor scroll (replaces neoscroll) |
| `snacks_zen` | zen + dim | Focused mode (replaces zen-mode + twilight) |
| `snacks_lazygit` | lazygit | Auto-themed floating lazygit |
| `snacks_notifier` | notifier | (optional) replaces nvim-notify if disabled |
| `snacks_bigfile` | bigfile | Auto-disable expensive features on huge files |
| `snacks_quickfile` | quickfile | Fast first-frame render at startup |
| `snacks_words` | words | Highlight same-word occurrences |
| `snacks_bufdelete` | bufdelete | Layout-aware `:bdelete` |
| `snacks_toggle` | toggle | `<leader>u*` toggle infrastructure |
| `snacks_input` | input | Prettier `vim.ui.input` |
| `snacks_rename` | rename | LSP-aware file rename |
| `snacks_gitbrowse` | gitbrowse | Open file/line on GitHub/GitLab |
| `snacks_git` | git | Misc git helpers |
| `snacks_debug` | debug | `Snacks.debug.inspect`/`log`/`backtrace` |
| `snacks_win` | win | Floating-window helper (used by claudecode) |

Toggle any of these with `:LushFeatures` or edit `M.enable_plugins` in `user/config.lua`.


## Copyright

Michael Berry 2026


## License

This project is licensed under the GNU General Public License version 3

See the file COPYING for more information

[![License: GPL v3](https://img.shields.io/badge/License-GPLv3-blue.svg)](https://www.gnu.org/licenses/gpl-3.0)

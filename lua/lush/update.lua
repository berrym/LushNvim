-- Keeping an installation current.
--
--   check()    On start: say so when the repository has new commits or the
--              installed plugins are not at the lazy-lock.json commits. It
--              fetches at most once a day and changes nothing.
--   update()   :LushUpdate. Bring this machine in line with the repository:
--              fast-forward the config, put the plugins on the lock file
--              commits, install the tools and parsers the config asks for.
--   undo()     :LushUpdate undo. Back to where the last update started.
--   example()  :LushUpdate example. What the last update changed in
--              lua/example_user_config.lua, to carry over by hand.
--   bump()     :LushBump. For whoever maintains the repository: move the
--              plugins and Mason tools to their newest versions, run the
--              smoke test, put everything back when it fails, commit and
--              push lazy-lock.json when it passes.
--
-- Two rules hold throughout. lazy-lock.json is the authority on plugin
-- versions, and only bump() moves it. And whatever installs runs in a
-- headless Neovim of its own (scripts/bootstrap.lua, scripts/bump.lua): that
-- one loads the config as it is on disk now, not as this session loaded it
-- before the pull.
--
-- Settings, in lua/user/config.lua:
--   M.updates = { check = true, push = "ask" }
-- push is "ask" (show the changed plugins and ask before the commit and the
-- push) or "auto" (no question, unless something is not as expected).

local utils = require("config.utils")
local state = require("lush.state")

local M = {}

local TITLE = "LushUpdate"
local BUMP = "LushBump"
local DAY = 24 * 60 * 60
local EXAMPLE = "lua/example_user_config.lua"
local LOCK = "lazy-lock.json"

local function config_dir()
  return vim.fn.stdpath("config")
end

local function state_path(name)
  return vim.fs.joinpath(vim.fn.stdpath("state"), name)
end

-- ──────────────────────────────────────────────────────────────────────────
-- Small things everything below uses
-- ──────────────────────────────────────────────────────────────────────────

local function read_file(path)
  local file = io.open(path, "rb")
  if not file then
    return nil
  end
  local text = file:read("*a")
  file:close()
  return text
end

local function write_file(path, text)
  local file = assert(io.open(path, "wb"))
  file:write(text)
  file:close()
end

--- What is remembered between sessions: when the remote was last fetched,
--- what the last notice said, and where the last update started and ended.
local function load_record()
  local ok, record = pcall(vim.json.decode, read_file(state_path("lush-update.json")) or "")
  return ok and type(record) == "table" and record or {}
end

local function save_record(record)
  pcall(write_file, state_path("lush-update.json"), vim.json.encode(record))
end

--- Output of the headless runs and the smoke test, for when one of them
--- fails. Without lazy.nvim's colour codes and its two lines per plugin and
--- step; started afresh once it has grown past 1 MB.
local function log(heading, text)
  local path = state_path("lush-update.log")
  local stat = vim.uv.fs_stat(path)
  local file = io.open(path, (stat and stat.size > 1024 * 1024) and "w" or "a")
  if file then
    local kept = {}
    for line in ((text or ""):gsub("\27%[[%d;]*m", "") .. "\n"):gmatch("(.-)\r?\n") do
      if
        line ~= ""
        and not line:match("| Running task ")
        and not line:match("| Finished task ")
      then
        kept[#kept + 1] = line
      end
    end
    file:write(
      ("\n=== %s  %s ===\n%s\n"):format(
        os.date("%Y-%m-%d %H:%M:%S"),
        heading,
        table.concat(kept, "\n")
      )
    )
    file:close()
  end
end

local function settings()
  local opts = utils.get_user_config("updates")
  return type(opts) == "table" and opts or {}
end

--- The coroutines started here (start, M.check): the ones that may be
--- suspended while a command runs.
local ours = setmetatable({}, { __mode = "k" })

--- Run fn in a coroutine of ours. `failed` gets the traceback if it throws:
--- an error must not be lost in the callback that resumed the coroutine.
local function go(fn, failed)
  local co = coroutine.create(function()
    local ok, err = xpcall(fn, debug.traceback)
    if not ok then
      failed(err)
    end
  end)
  ours[co] = true
  coroutine.resume(co)
end

--- Run a command. Inside a running update, bump or check this does not
--- block the editor; anywhere else (:LushStatus, :checkhealth) it waits.
local function system(cmd, opts)
  opts = vim.tbl_extend("keep", opts or {}, { text = true })
  local co = coroutine.running()
  if not (co and ours[co]) then
    local ok, res = pcall(function()
      return vim.system(cmd, opts):wait()
    end)
    return ok and res or { code = 127, stdout = "", stderr = tostring(res) }
  end
  local ok, err = pcall(
    vim.system,
    cmd,
    opts,
    vim.schedule_wrap(function(res)
      coroutine.resume(co, res)
    end)
  )
  if not ok then
    return { code = 127, stdout = "", stderr = tostring(err) }
  end
  return coroutine.yield()
end

--- Wait inside a running update or bump without blocking the editor.
local function sleep(ms)
  local co = assert(coroutine.running())
  vim.defer_fn(function()
    coroutine.resume(co)
  end, ms)
  coroutine.yield()
end

--- Run git in the config directory. Returns ok, trimmed stdout, trimmed stderr.
local function git(args, opts)
  local cmd = { "git", "-C", config_dir() }
  vim.list_extend(cmd, args)
  local res = system(cmd, opts)
  return res.code == 0, vim.trim(res.stdout or ""), vim.trim(res.stderr or "")
end

--- Environment for the git commands that talk to the remote. They must never
--- stop to ask for a password or a passphrase: there is no terminal to ask
--- on, and ssh would otherwise write its question over the editor.
local function remote_env()
  local ssh = vim.env.GIT_SSH_COMMAND
  if not ssh or ssh == "" then
    local ok, configured = git({ "config", "--get", "core.sshCommand" })
    ssh = (ok and configured ~= "") and configured or "ssh"
  end
  return { GIT_TERMINAL_PROMPT = "0", GIT_SSH_COMMAND = ssh .. " -o BatchMode=yes" }
end

local function fetch()
  return git({ "fetch", "--quiet" }, { env = remote_env(), timeout = 60000 })
end

local function lines_of(text)
  return text == "" and {} or vim.split(text, "\n", { plain = true })
end

local function first_line(text)
  return (text:match("[^\n]+") or ""):sub(1, 200)
end

--- The line of git's error output that says what went wrong.
local function git_error(text)
  for _, line in ipairs(lines_of(text)) do
    if line:match("^fatal:") or line:match("^error:") or line:match("^ssh:") then
      return line:sub(1, 200)
    end
  end
  return first_line(text)
end

--- Where the checkout stands. `behind` and `ahead` count commits against the
--- branch it follows, as of the last fetch; `dirty` lists the tracked files
--- with uncommitted changes, and `lock_only` says that lazy-lock.json is the
--- one such file.
local function checkout()
  local repo = { behind = 0, ahead = 0, dirty = {} }
  local ok, head = git({ "rev-parse", "HEAD" })
  if not ok then
    return repo
  end
  repo.is_repo, repo.head = true, head
  local on_branch, branch = git({ "symbolic-ref", "--quiet", "--short", "HEAD" })
  repo.branch = on_branch and branch or nil
  local follows, upstream =
    git({ "rev-parse", "--abbrev-ref", "--symbolic-full-name", "@{upstream}" })
  if follows and upstream ~= "" then
    repo.upstream = upstream
    local counted, counts = git({ "rev-list", "--left-right", "--count", "HEAD...@{upstream}" })
    local ahead, behind = counts:match("^(%d+)%s+(%d+)$")
    if counted and ahead then
      repo.ahead, repo.behind = tonumber(ahead), tonumber(behind)
    end
  end
  local _, changed = git({ "diff", "--name-only", "HEAD" })
  repo.dirty = lines_of(changed)
  repo.lock_only = #repo.dirty == 1 and repo.dirty[1] == LOCK
  return repo
end

--- Plugin name -> commit, from the text of a lock file.
local function lock_commits(text)
  local ok, lock = pcall(vim.json.decode, text or "")
  local commits = {}
  if ok and type(lock) == "table" then
    for name, entry in pairs(lock) do
      commits[name] = type(entry) == "table" and entry.commit or nil
    end
  end
  return commits
end

local function lazy_options()
  local ok, lazy_config = pcall(require, "lazy.core.config")
  return ok and lazy_config.options or nil
end

--- Plugin name -> commit, for every plugin directory lazy.nvim manages.
--- lazy.nvim reads the commit from the files in .git, so this starts no
--- process.
local function installed_commits()
  local options = lazy_options()
  local commits = {}
  if not options then
    return commits
  end
  local lazy_git = require("lazy.manage.git")
  for name, kind in vim.fs.dir(options.root) do
    if kind == "directory" or kind == "link" then
      local ok, info = pcall(lazy_git.info, vim.fs.joinpath(options.root, name))
      if ok and info and info.commit then
        commits[name] = info.commit
      end
    end
  end
  return commits
end

--- Installed plugins that are not at the commit lazy-lock.json names, sorted.
--- lazy.nvim rewrites the lock file whenever it moves a plugin, so the two
--- only differ after the file itself changed: a pull, a checkout, a reset.
M.off_lock = function()
  local options = lazy_options()
  if not options then
    return {}
  end
  local locked = lock_commits(read_file(options.lockfile))
  local names = {}
  for name, commit in pairs(installed_commits()) do
    if locked[name] and locked[name] ~= commit then
      names[#names + 1] = name
    end
  end
  table.sort(names)
  return names
end

--- The plugins whose commit differs between two plugin -> commit tables
--- (lock files, or what is installed), as lines of "name  old -> new", sorted.
local function changes(before, after)
  local names = {}
  for name in pairs(vim.tbl_extend("keep", {}, before, after)) do
    if before[name] ~= after[name] then
      names[#names + 1] = name
    end
  end
  table.sort(names)
  local width = 0
  for _, name in ipairs(names) do
    width = math.max(width, #name)
  end
  local lines = {}
  for _, name in ipairs(names) do
    lines[#lines + 1] = ("%-" .. width .. "s  %s -> %s"):format(
      name,
      before[name] and before[name]:sub(1, 7) or "(new)",
      after[name] and after[name]:sub(1, 7) or "(gone)"
    )
  end
  return lines
end

--- The first `most` of a list as indented lines, and how many were left out.
local function shown(list, most)
  local lines = {}
  for i = 1, math.min(#list, most) do
    lines[#lines + 1] = "  " .. list[i]
  end
  if #list > most then
    lines[#lines + 1] = ("  … and %d more"):format(#list - most)
  end
  return lines
end

local function plural(n, word)
  return ("%d %s%s"):format(n, word, n == 1 and "" or "s")
end

local function notify(body, level, title)
  vim.notify(body, level or vim.log.levels.INFO, { title = title or TITLE })
end

--- True while the check on start is at work.
local checking = false

--- Run fn as the one update or bump in progress.
local function start(title, fn)
  if state.update_running then
    notify(state.update_running .. " is still running.", vim.log.levels.WARN, title)
    return
  end
  state.update_running = title
  go(function()
    -- Two fetches at once get in each other's way.
    for _ = 1, 300 do
      if not checking then
        break
      end
      sleep(200)
    end
    local ok, err = xpcall(fn, debug.traceback)
    state.update_running = nil
    if not ok then
      error(err, 0)
    end
  end, function(err)
    log(title .. " failed", err)
    notify("Stopped by an error:\n" .. tostring(err), vim.log.levels.ERROR, title)
  end)
end

--- Mason must not be installing in this session while another Neovim
--- installs: two installs of one package collide.
local function wait_for_mason(title)
  if utils.mason_settled() then
    return true
  end
  notify("Waiting for Mason to finish what it is installing…", nil, title)
  for _ = 1, 300 do
    sleep(1000)
    if utils.mason_settled() then
      return true
    end
  end
  return false
end

--- Run one of the scripts in a headless Neovim and wait for it. It starts
--- in the temp directory, so that no project and no session is recorded for
--- wherever this session happens to be.
local function headless(script, env)
  local res = system({
    vim.v.progpath,
    "--headless",
    "-c",
    "luafile " .. vim.fn.fnameescape(vim.fs.joinpath(config_dir(), "scripts", script)),
  }, { env = env, cwd = vim.uv.os_tmpdir() })
  return res
end

--- scripts/bootstrap.lua: plugins onto the lock file commits, then wait for
--- the tools and parsers the config asks for. Returns ok and its report.
local function bootstrap()
  local report = vim.fn.tempname()
  local res = headless("bootstrap.lua", { LUSH_BOOTSTRAP_OUT = report })
  local text = read_file(report) or ""
  os.remove(report)
  log("bootstrap (exit " .. res.code .. ")", text .. "\n" .. (res.stderr or ""))
  return res.code == 0, text
end

--- Bring plugins, tools and parsers in line with the config on disk. When
--- plugins moved, the script runs a second time: the first run loaded the
--- plugins as they were, and what it installed was what those asked for.
local function install(title)
  if not wait_for_mason(title) then
    return false, "Mason is still installing; try again when it has finished."
  end
  local before = installed_commits()
  local ok, report = bootstrap()
  if ok and not vim.deep_equal(before, installed_commits()) then
    ok, report = bootstrap()
  end
  if ok then
    return true
  end
  local problems = {}
  for _, line in ipairs(lines_of(report)) do
    if line:match("FAIL") or line:match("^%s+missing") or line:match("^%s+off the lock") then
      problems[#problems + 1] = line
    end
  end
  return false, #problems > 0 and table.concat(problems, "\n") or "the installer stopped early"
end

--- What a set of changed files asks for: "restart", "reload" or nothing.
--- :LushReload runs config.*, lush.* and after/plugin again; the plugin
--- specs, the settings snacks.nvim is set up with and the shims are read
--- once per session. A file this does not know is taken to need a restart.
local function needs(files)
  local need
  for _, file in ipairs(files) do
    if
      file == "init.lua"
      or file == "lua/config/lazy.lua"
      or file == "lua/lush/snacks_opts.lua"
      or file == "lua/lush/shims.lua"
      or file == "lua/lush/state.lua"
    then
      return "restart"
    elseif
      file:match("^after/plugin/")
      or file:match("^lua/config/")
      or file:match("^lua/lush/")
    then
      need = "reload"
    elseif
      -- The lock file is judged by what the plugins did. The rest is not
      -- loaded by the editor: README, COPYING, stylua.toml, scripts, CI.
      not (
        file == LOCK
        or file == EXAMPLE
        or file:match("^scripts/")
        or file:match("^%.github/")
        or not file:find("/", 1, true)
      )
    then
      return "restart"
    end
  end
  return need
end

-- ──────────────────────────────────────────────────────────────────────────
-- The notice on start
-- ──────────────────────────────────────────────────────────────────────────

--- What :LushStatus and :checkhealth lush show. Starts no network access.
M.status = function()
  local record = load_record()
  return { repo = checkout(), off_lock = M.off_lock(), checked = record.checked, last = record.last }
end

--- Tell the user, once, what there is to do. The same counts are not
--- repeated within a day; :LushStatus always shows them.
local function announce(repo, off_lock)
  local record = load_record()
  local said = record.said or {}
  if repo.behind == 0 and #off_lock == 0 then
    if record.said then
      record.said = nil
      save_record(record)
    end
    return
  end
  if
    said.behind == repo.behind
    and said.off_lock == #off_lock
    and os.time() - (said.time or 0) < DAY
  then
    return
  end
  local parts = {}
  if repo.behind > 0 then
    parts[#parts + 1] = plural(repo.behind, "new commit") .. " in " .. repo.upstream
  end
  if #off_lock > 0 then
    parts[#parts + 1] = plural(#off_lock, "plugin") .. " not at the lock file commit"
  end
  notify(table.concat(parts, ", ") .. ".\nRun :LushUpdate to bring this machine up to date.")
  record.said = { behind = repo.behind, off_lock = #off_lock, time = os.time() }
  save_record(record)
end

--- Look for something to update and say so. Runs once per session, some
--- seconds after the start; `force` (:LushUpdate check) runs it now and
--- fetches whatever the time of the last fetch.
M.check = function(force)
  if not force then
    -- Not in scripts and CI (no UI), not in the smoke test (a test of the
    -- config, with nobody reading), not twice (:LushReload).
    if
      state.update_checked
      or settings().check == false
      or #vim.api.nvim_list_uis() == 0
      or (vim.env.LUSH_SMOKE_REPORT or "") ~= ""
    then
      return
    end
  end
  state.update_checked = true
  if state.update_running then
    return
  end
  checking = true
  go(function()
    local repo = checkout()
    if repo.is_repo and repo.upstream then
      local record = load_record()
      if force or os.time() - (record.checked or 0) >= DAY then
        -- No network, no access: say nothing, and try again next start.
        if fetch() then
          record = load_record()
          record.checked = os.time()
          save_record(record)
          repo = checkout()
        elseif force then
          notify("Could not reach the remote.", vim.log.levels.WARN)
        end
      end
    end
    local off_lock = M.off_lock()
    if force then
      local record = load_record()
      record.said = nil
      save_record(record)
      if repo.behind == 0 and #off_lock == 0 then
        notify("Nothing to update.")
      end
    end
    checking = false
    announce(repo, off_lock)
  end, function(err)
    checking = false
    log("check failed", err)
  end)
end

-- ──────────────────────────────────────────────────────────────────────────
-- :LushUpdate
-- ──────────────────────────────────────────────────────────────────────────

--- Fast-forward the checkout to the branch it follows. Returns what was
--- done: { from, to, subjects, files, notes, set_aside, failed }.
local function pull()
  local repo = checkout()
  local done = { from = repo.head, to = repo.head, subjects = {}, files = {}, notes = {} }
  local function skip(reason)
    done.failed = true
    done.notes[#done.notes + 1] = "Not pulled: " .. reason
    return done
  end

  if not repo.is_repo then
    done.notes[#done.notes + 1] =
      "The config directory is not a git checkout, so there is nothing to pull."
    return done
  end
  if not repo.upstream then
    done.notes[#done.notes + 1] = (
      repo.branch and ("The branch " .. repo.branch .. " follows no remote branch")
      or "No branch is checked out"
    ) .. ", so there is nothing to pull."
    return done
  end

  -- lazy.nvim rewrites the lock file on its own (a plugin updated by hand, a
  -- plugin of your own settings that the repository does not list), so a
  -- change to that file alone is not work in progress. Any other is.
  if #repo.dirty > 0 and not repo.lock_only then
    return skip(
      "uncommitted changes in "
        .. table.concat(repo.dirty, ", ")
        .. ".\nCommit or stash them, then run :LushUpdate again."
    )
  end

  local fetched, _, fetch_err = fetch()
  if not fetched then
    return skip("could not reach the remote.\n  " .. git_error(fetch_err))
  end
  local record = load_record()
  record.checked = os.time()
  save_record(record)

  repo = checkout()
  if repo.behind == 0 then
    return done
  end
  if repo.ahead > 0 then
    return skip(
      ("%s here and %s in %s have gone separate ways.\nBring them together by hand: git pull --rebase"):format(
        plural(repo.ahead, "commit"),
        plural(repo.behind, "commit"),
        repo.upstream
      )
    )
  end

  local merged, _, merge_err = git({ "merge", "--ff-only", "--quiet", "@{upstream}" })
  if not merged and repo.lock_only then
    -- The new commits change the lock file too. The local version goes: the
    -- plugins are put on the new lock file below. It is kept for the undo.
    done.set_aside = read_file(vim.fs.joinpath(config_dir(), LOCK))
    git({ "checkout", "--", LOCK })
    merged, _, merge_err = git({ "merge", "--ff-only", "--quiet", "@{upstream}" })
    if merged then
      done.notes[#done.notes + 1] =
        "lazy-lock.json had local changes, which the new commits replace. :LushUpdate undo brings them back."
    else
      write_file(vim.fs.joinpath(config_dir(), LOCK), done.set_aside)
      done.set_aside = nil
    end
  end
  if not merged then
    return skip(git_error(merge_err))
  end

  local _, head = git({ "rev-parse", "HEAD" })
  done.to = head
  local _, subjects = git({ "log", "--format=%s", done.from .. ".." .. done.to })
  done.subjects = lines_of(subjects)
  local _, files = git({ "diff", "--name-only", done.from, done.to })
  done.files = lines_of(files)
  return done
end

M.update = function()
  start(TITLE, function()
    notify("Looking for updates…")
    local done = pull()
    local report, level = {}, vim.log.levels.INFO
    local pulled = done.to ~= done.from

    if pulled then
      report[#report + 1] = ("Pulled %s (now at %s):"):format(
        plural(#done.subjects, "commit"),
        done.to:sub(1, 7)
      )
      vim.list_extend(report, shown(done.subjects, 10))
      -- Remembered before anything is installed, so that the undo is there
      -- even when the rest fails.
      local record = load_record()
      record.last = { from = done.from, to = done.to, lock = done.set_aside, time = os.time() }
      save_record(record)
    end
    vim.list_extend(report, done.notes)
    if done.failed then
      level = vim.log.levels.WARN
    end

    -- Plugins, tools and parsers. With every plugin on the lock file and
    -- nothing pulled that the editor loads, there is nothing to install:
    -- what the config asks for is installed on every start as it is.
    local before = installed_commits()
    local plugins_moved = 0
    if #M.off_lock() > 0 or needs(done.files) then
      notify("Installing what the config asks for…")
      local ok, problem = install(TITLE)
      plugins_moved = #changes(before, installed_commits())
      if plugins_moved > 0 then
        report[#report + 1] = "Plugins: "
          .. plural(plugins_moved, "plugin")
          .. " brought in line with the lock file."
      end
      if not ok then
        level = vim.log.levels.WARN
        report[#report + 1] = "Installing did not finish:\n" .. problem
        report[#report + 1] = "The details are in " .. state_path("lush-update.log")
      end
    end

    if pulled and vim.list_contains(done.files, EXAMPLE) then
      report[#report + 1] = "The example settings changed. :LushUpdate example shows what is new,"
      report[#report + 1] = "to carry over into lua/user/config.lua."
    end

    local need = plugins_moved > 0 and "restart" or needs(done.files)
    if need == "reload" then
      -- First the reload, then the report: the reload clears the notices.
      local ok = pcall(vim.cmd, "LushReload")
      report[#report + 1] = ok and "The config was reloaded; nothing else to do."
        or "Restart LushNvim to finish."
    elseif need == "restart" then
      report[#report + 1] = "Restart LushNvim to finish."
    elseif pulled then
      report[#report + 1] = "Nothing in it that the editor loads; nothing else to do."
    elseif #done.notes == 0 and level == vim.log.levels.INFO then
      report[#report + 1] = "Already up to date."
    end
    if pulled then
      report[#report + 1] = ":LushUpdate undo goes back to " .. done.from:sub(1, 7) .. "."
    end
    notify(table.concat(report, "\n"), level)
  end)
end

M.undo = function()
  start(TITLE, function()
    local record = load_record()
    local last = record.last
    if not last or last.undone then
      notify("There is no update to undo.")
      return
    end
    local repo = checkout()
    if repo.head ~= last.to then
      notify(
        ("The config has moved on since that update (it is at %s, the update ended at %s).\nTo go back by hand: git reset --keep %s"):format(
          (repo.head or "?"):sub(1, 7),
          last.to:sub(1, 7),
          last.from:sub(1, 7)
        ),
        vim.log.levels.WARN
      )
      return
    end
    if #repo.dirty > 0 and not repo.lock_only then
      notify(
        "Uncommitted changes in "
          .. table.concat(repo.dirty, ", ")
          .. ".\nCommit or stash them, then run :LushUpdate undo again.",
        vim.log.levels.WARN
      )
      return
    end
    if repo.lock_only then
      git({ "checkout", "--", LOCK })
    end
    -- --keep moves the branch and the files that differ, and refuses when
    -- one of those files has local changes.
    local ok, _, err = git({ "reset", "--keep", "--quiet", last.from })
    if not ok then
      notify("Could not go back: " .. git_error(err), vim.log.levels.WARN)
      return
    end
    if last.lock then
      write_file(vim.fs.joinpath(config_dir(), LOCK), last.lock)
    end
    last.undone = true
    save_record(record)

    notify("Putting the plugins back…")
    local installed, problem = install(TITLE)
    local report = { "Back at " .. last.from:sub(1, 7) .. "." }
    if not installed then
      report[#report + 1] = "Installing did not finish:\n" .. problem
      report[#report + 1] = "The details are in " .. state_path("lush-update.log")
    end
    report[#report + 1] = "Restart LushNvim to finish."
    notify(table.concat(report, "\n"), installed and vim.log.levels.INFO or vim.log.levels.WARN)
  end)
end

--- Show text in a floating window; q or <Esc> closes it.
local function float(lines, title, filetype)
  local width = 60
  for _, line in ipairs(lines) do
    width = math.max(width, vim.fn.strdisplaywidth(line) + 2)
  end
  width = math.min(width, vim.o.columns - 4)
  local height = math.min(#lines, vim.o.lines - 6)
  local buf = vim.api.nvim_create_buf(false, true)
  vim.api.nvim_buf_set_lines(buf, 0, -1, false, lines)
  vim.bo[buf].modifiable = false
  vim.bo[buf].bufhidden = "wipe"
  if filetype then
    vim.bo[buf].filetype = filetype
  end
  vim.api.nvim_open_win(buf, true, {
    relative = "editor",
    width = width,
    height = height,
    row = math.floor((vim.o.lines - height) / 2),
    col = math.floor((vim.o.columns - width) / 2),
    style = "minimal",
    border = "rounded",
    title = " " .. title .. " ",
    title_pos = "center",
  })
  vim.keymap.set("n", "q", "<CMD>close<CR>", { buffer = buf, nowait = true })
  vim.keymap.set("n", "<Esc>", "<CMD>close<CR>", { buffer = buf, nowait = true })
end

M.example = function()
  local last = load_record().last
  if not last then
    notify("No update on record.")
    return
  end
  local ok, diff = git({ "diff", last.from, last.to, "--", EXAMPLE })
  if not ok or diff == "" then
    notify("The last update did not change the example settings.")
    return
  end
  float(lines_of(diff), "Example settings: what the last update changed", "diff")
end

-- ──────────────────────────────────────────────────────────────────────────
-- :LushBump
-- ──────────────────────────────────────────────────────────────────────────

--- Mason package name -> installed version.
local function mason_versions()
  local versions = {}
  local ok, registry = pcall(require, "mason-registry")
  if ok then
    for _, pkg in ipairs(registry.get_installed_packages()) do
      local read, version = pcall(pkg.get_installed_version, pkg)
      versions[pkg.name] = read and version or nil
    end
  end
  return versions
end

--- Run scripts/smoke.sh. Returns passed, its RESULT line, the number of
--- warnings and the lines that say what failed.
local function smoke(heading)
  local res = system(
    { vim.fs.joinpath(config_dir(), "scripts", "smoke.sh") },
    { env = { LUSH_SMOKE_NVIM = vim.v.progpath }, cwd = vim.uv.os_tmpdir() }
  )
  local out = res.stdout or ""
  log(heading .. " (exit " .. res.code .. ")", out .. (res.stderr or ""))
  local failures = {}
  for _, line in ipairs(lines_of(out)) do
    if line:match("^%s*FAIL") then
      failures[#failures + 1] = line
    end
  end
  local result = out:match("RESULT: [^\n]*") or "the smoke test wrote no result"
  return res.code == 0, result, tonumber(result:match("(%d+) warnings")) or 0, failures
end

--- Undo a bump: the lock file as it was committed, the plugins back on it,
--- the Mason packages back at the versions they had. Returns what could not
--- be put back.
local function roll_back(tools_before)
  git({ "checkout", "--", LOCK })
  local revert, any = {}, false
  for name, version in pairs(mason_versions()) do
    if tools_before[name] and tools_before[name] ~= version then
      revert[name], any = tools_before[name], true
    end
  end
  if any then
    local list = vim.fn.tempname()
    write_file(list, vim.json.encode(revert))
    local res = headless("bump.lua", { LUSH_BUMP_REVERT = list })
    os.remove(list)
    log(
      "bump.lua, putting tools back (exit " .. res.code .. ")",
      (res.stdout or "") .. (res.stderr or "")
    )
  end
  install(BUMP)

  local left = {}
  for _, name in ipairs(M.off_lock()) do
    left[#left + 1] = "plugin " .. name
  end
  local tools_now = mason_versions()
  for name, version in pairs(tools_before) do
    if tools_now[name] ~= version then
      left[#left + 1] = ("tool %s (was %s, is %s)"):format(name, version, tostring(tools_now[name]))
    end
  end
  table.sort(left)
  return left
end

M.bump = function()
  start(BUMP, function()
    local warn = vim.log.levels.WARN
    local function stop(reason)
      notify(reason .. "\nNothing was changed.", warn, BUMP)
    end

    -- A bump ends in a commit of the lock file alone, pushed as the one new
    -- commit on top of the remote branch. So it starts from exactly there.
    local repo = checkout()
    if not repo.is_repo then
      return stop("The config directory is not a git checkout.")
    end
    if not (repo.branch and repo.upstream) then
      return stop("The checkout is not on a branch that follows a remote branch.")
    end
    if #repo.dirty > 0 then
      return stop(
        "Uncommitted changes in "
          .. table.concat(repo.dirty, ", ")
          .. ".\nCommit or stash them first."
      )
    end
    if vim.fn.executable(vim.fs.joinpath(config_dir(), "scripts", "smoke.sh")) ~= 1 then
      return stop("scripts/smoke.sh is missing or cannot be run.")
    end
    notify("Checking the remote…", nil, BUMP)
    local fetched, _, fetch_err = fetch()
    if not fetched then
      return stop("Could not reach the remote.\n  " .. git_error(fetch_err))
    end
    repo = checkout()
    if repo.behind > 0 then
      return stop(
        plural(repo.behind, "new commit") .. " in " .. repo.upstream .. ". Run :LushUpdate first."
      )
    end
    if repo.ahead > 0 then
      return stop(plural(repo.ahead, "commit") .. " here not pushed yet. Push first.")
    end
    if #M.off_lock() > 0 then
      return stop("The plugins are not at the lock file commits. Run :LushUpdate first.")
    end
    if not wait_for_mason(BUMP) then
      return stop("Mason is still installing.")
    end

    -- A failure after the update must mean the update caused it.
    notify("Smoke test before the update (about half a minute)…", nil, BUMP)
    local passed, result, warnings_before, failures = smoke("smoke test before the bump")
    if not passed then
      return stop(
        "The smoke test fails as things are:\n"
          .. table.concat(failures, "\n")
          .. "\n"
          .. result
          .. "\nFix that first; the output is in "
          .. state_path("lush-update.log")
      )
    end

    local lock_path = vim.fs.joinpath(config_dir(), LOCK)
    local lock_before = lock_commits(read_file(lock_path))
    local tools_before = mason_versions()

    notify("Updating plugins and tools…", nil, BUMP)
    local res = headless("bump.lua")
    log("bump.lua (exit " .. res.code .. ")", (res.stdout or "") .. (res.stderr or ""))
    local updated = res.code == 0
    -- Parsers and anything the new plugin versions ask for, in a Neovim
    -- that loads those versions.
    local installed, problem = true, nil
    if updated then
      installed, problem = install(BUMP)
    end

    local plugins = changes(lock_before, lock_commits(read_file(lock_path)))
    local tools = {}
    for name, version in pairs(mason_versions()) do
      if tools_before[name] and tools_before[name] ~= version then
        tools[#tools + 1] = ("%s  %s -> %s"):format(name, tools_before[name], version)
      end
    end
    table.sort(tools)

    local function undo_all(why, level)
      level = level or warn
      notify(why .. "\nPutting everything back…", level, BUMP)
      local left = roll_back(tools_before)
      local report = { why, "" }
      if #left == 0 then
        report[#report + 1] = "Everything is back as it was: lock file, plugins and tools."
      else
        report[#report + 1] = "Put back, except:"
        vim.list_extend(report, shown(left, 20))
      end
      report[#report + 1] = "The output is in " .. state_path("lush-update.log")
      notify(table.concat(report, "\n"), #left == 0 and level or warn, BUMP)
    end

    if not updated or not installed then
      return undo_all(
        "The update did not go through:\n" .. (problem or first_line(res.stderr or ""))
      )
    end
    if #plugins == 0 and #tools == 0 then
      notify("Every plugin and tool is at its newest version already.", nil, BUMP)
      return
    end

    notify("Smoke test after the update…", nil, BUMP)
    local warnings_after
    passed, result, warnings_after, failures = smoke("smoke test after the bump")
    if not passed then
      return undo_all(
        "The smoke test fails with the new versions:\n"
          .. table.concat(failures, "\n")
          .. "\n"
          .. result
      )
    end

    local summary = {}
    if #plugins > 0 then
      summary[#summary + 1] = plural(#plugins, "plugin") .. " updated:"
      vim.list_extend(summary, shown(plugins, 25))
    end
    if #tools > 0 then
      summary[#summary + 1] = plural(#tools, "tool") .. " updated:"
      vim.list_extend(summary, shown(tools, 15))
    end
    summary[#summary + 1] = "Smoke test: " .. result:gsub("^RESULT: ", "")
    local restart = "Restart LushNvim to load the new versions."

    if #plugins == 0 then
      -- Mason versions are not recorded in the repository: nothing to commit.
      summary[#summary + 1] = restart
      notify(table.concat(summary, "\n"), nil, BUMP)
      return
    end

    -- Commit and push. "auto" skips the question only when everything is as
    -- expected; the list above is shown either way.
    local ask = settings().push ~= "auto"
    local doubts = {}
    if warnings_after > warnings_before then
      doubts[#doubts + 1] = ("The smoke test has %d warnings, %d before the update."):format(
        warnings_after,
        warnings_before
      )
    end
    repo = checkout()
    if not repo.lock_only then
      doubts[#doubts + 1] = "Files other than lazy-lock.json changed: "
        .. table.concat(repo.dirty, ", ")
    end
    if not fetch() then
      doubts[#doubts + 1] = "The remote cannot be reached now."
    else
      repo = checkout()
      if repo.behind > 0 or repo.ahead > 0 then
        doubts[#doubts + 1] = repo.upstream .. " has moved since the update started."
      end
    end

    local choice = 1
    if ask or #doubts > 0 then
      if #vim.api.nvim_list_uis() == 0 then
        choice = 2 -- nobody to ask
      else
        local question = vim.list_extend(vim.list_extend({}, summary), doubts)
        question[#question + 1] = ""
        question[#question + 1] = "Commit lazy-lock.json and push it to " .. repo.upstream .. "?"
        choice = vim.fn.confirm(
          table.concat(question, "\n"),
          "&Commit and push\n&Keep without committing\n&Undo the update",
          #doubts > 0 and 2 or 1
        )
      end
    end

    if choice == 3 then
      return undo_all("Undone on request.", vim.log.levels.INFO)
    end
    if choice ~= 1 then
      summary[#summary + 1] = "Kept without committing: lazy-lock.json is modified."
      summary[#summary + 1] = restart
      notify(table.concat(summary, "\n"), nil, BUMP)
      return
    end

    local message = { "Update plugins", "" }
    message[#message + 1] = plural(#plugins, "plugin")
      .. " moved to the newest commit. The smoke test passes."
    message[#message + 1] = ""
    for _, change in ipairs(plugins) do
      message[#message + 1] = "  " .. change
    end
    local committed, _, commit_err =
      git({ "commit", "--quiet", "-m", table.concat(message, "\n"), "--", LOCK })
    if not committed then
      summary[#summary + 1] = "Not committed: " .. git_error(commit_err)
      summary[#summary + 1] = "lazy-lock.json is modified; commit it by hand."
      summary[#summary + 1] = restart
      notify(table.concat(summary, "\n"), warn, BUMP)
      return
    end
    local _, commit = git({ "rev-parse", "--short", "HEAD" })
    -- A plain push: it is refused, never forced, when the remote has moved.
    local pushed, _, push_err = git({ "push", "--quiet" }, { env = remote_env(), timeout = 120000 })
    if pushed then
      summary[#summary + 1] = "Committed as " .. commit .. " and pushed to " .. repo.upstream .. "."
    elseif push_err:match("rejected") then
      -- Never forced: the remote has commits that are not here.
      summary[#summary + 1] = ("Committed as %s, but not pushed: %s has moved."):format(
        commit,
        repo.upstream
      )
      summary[#summary + 1] = "Bring the two together by hand: git pull --rebase, then git push"
    else
      summary[#summary + 1] = ("Committed as %s, but not pushed: %s"):format(
        commit,
        git_error(push_err)
      )
      summary[#summary + 1] = "Push it by hand when the remote can be reached: git push"
    end
    summary[#summary + 1] = restart
    notify(table.concat(summary, "\n"), pushed and vim.log.levels.INFO or warn, BUMP)
  end)
end

return M

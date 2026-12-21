-- State that has to outlive :LushReload.
--
-- The reload clears every config.*, user.* and lush.* module so that
-- `require` runs them again. This one module is left alone: what it holds
-- describes the running editor, not the config files.

return {
  -- Every option set through utils.vim_opts, as "scope:name" keys, so a
  -- reload can reset the ones that were removed from the config.
  tracked_opts = {},
  -- Every global keymap set through utils.map / utils.track_keymap, as
  -- { mode, lhs } pairs, so a reload can drop those of disabled features.
  tracked_keymaps = {},
  -- Where the embedded Claude terminal sits: "left", "right", "top", "bottom".
  claude_position = "right",
  -- Mason packages being installed right now (name -> true), kept current by
  -- utils.mason_busy. nil until the first call has hooked Mason's events.
  mason_installing = nil,
  -- Mason install requests that have not reached Mason yet: callers waiting
  -- for the package list (utils.when_mason_ready, mason_ensure) and setups
  -- held back by utils.when_mason_idle.
  mason_pending = 0,
  -- The update or bump in progress ("LushUpdate", "LushBump"), so that a
  -- second one is not started; and whether this session has looked for
  -- updates yet (lua/lush/update.lua).
  update_running = nil,
  update_checked = false,
}

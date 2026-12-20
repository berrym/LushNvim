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
}

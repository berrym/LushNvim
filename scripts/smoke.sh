#!/usr/bin/env bash
# LushNvim smoke test: start Neovim with this config, open one sample file per
# enabled language bundle, load the debugger, run :LushReload and
# :checkhealth lush, and fail if anything raised an error.
#
# Run it before committing a lazy-lock.json bump or a config change:
#
#   scripts/smoke.sh
#
# To test another Neovim build with the same config:
#
#   LUSH_SMOKE_NVIM=/path/to/nvim scripts/smoke.sh
#
# It uses the real config and plugin directories, in a throwaway work
# directory. The project.nvim history is restored afterwards. Do not run it
# while another headless Neovim is installing Mason packages.
#
# Exit status: 0 on PASS, 1 on FAIL.

set -u

here=$(cd "$(dirname "$0")" && pwd)
app=${NVIM_APPNAME:-nvim}
data=${XDG_DATA_HOME:-$HOME/.local/share}/$app
state=${XDG_STATE_HOME:-$HOME/.local/state}/$app
history=$data/project_nvim/project_history.json
errlog=$state/lush-errors.log

work=$(mktemp -d "${TMPDIR:-/tmp}/lush-smoke.XXXXXX")
# Resolve symlinks (macOS /tmp), so paths match what Neovim reports.
work=$(cd "$work" && pwd -P)
report=$work/report.txt
mkdir "$work/files"

if [ -f "$history" ]; then
  cp "$history" "$work/project_history.json"
fi

cleanup() {
  if [ -f "$work/project_history.json" ]; then
    cp "$work/project_history.json" "$history"
  fi
  # Views saved for the sample files (remember_file_state in autocommands.lua).
  rm -f "$state"/view/*"$(basename "$work")"*
  rm -rf "$work"
}
trap cleanup EXIT

errlog_size=0
if [ -f "$errlog" ]; then
  errlog_size=$(wc -c <"$errlog" | tr -d ' ')
fi

export LUSH_SMOKE_DIR=$work/files
export LUSH_SMOKE_REPORT=$report
# LUSH_SMOKE_NVIM: test another Neovim build, e.g. a release tarball.
nvim=${LUSH_SMOKE_NVIM:-nvim}
run="stty cols 160 rows 50 2>/dev/null; '$nvim' -c 'luafile $here/smoke.lua'"

cd "$work/files" || exit 1
if command -v script >/dev/null 2>&1; then
  # A pseudo-terminal gives Neovim a real UI, so noice and the statusline run
  # as they do in normal use. util-linux and BSD script take different flags.
  if script --version >/dev/null 2>&1; then
    script -qec "$run" /dev/null >/dev/null 2>&1
  else
    script -q /dev/null sh -c "$run" >/dev/null 2>&1
  fi
else
  "$nvim" --headless -c "luafile $here/smoke.lua" >/dev/null 2>&1
fi
cd "$here" || exit 1

status=0
if [ -f "$report" ]; then
  cat "$report"
  grep -q '^RESULT: PASS' "$report" || status=1
else
  echo "FAIL: Neovim exited without writing a report (crash or startup error)"
  status=1
fi

# Errors that never reach vim.notify (async Lua errors, emsg output) are
# appended to this log by the lushlog noice backend.
if [ -f "$errlog" ]; then
  new_size=$(wc -c <"$errlog" | tr -d ' ')
  if [ "$new_size" -gt "$errlog_size" ]; then
    echo
    echo "FAIL: new entries in $errlog during the run:"
    tail -c "+$((errlog_size + 1))" "$errlog" | sed 's/^/  /'
    status=1
  fi
fi

exit $status

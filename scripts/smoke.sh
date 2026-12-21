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
# It reads nothing from standard input and leaves the keyboard alone, so it
# runs the same from a terminal, in CI, from a hook or from an agent. Ctrl-C
# stops it.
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

# Put the project history back as it was before the test.
#
# Every running Neovim watches this file and reads it again when it changes,
# and project.nvim raises an error on a file it finds empty or cut short. A
# plain cp empties the file before it fills it. Here the file is never
# shorter than what a reader expects and always holds complete JSON: it is
# first made as long as it has to be with spaces at the end (JSON allows
# them), then the saved contents go in with one write over the whole of it,
# and only then is it cut to length.
restore_history() {
  saved=$work/project_history.json
  padded=$work/project_history.padded
  want=$(wc -c <"$saved" | tr -d ' ')
  have=$(wc -c <"$history" | tr -d ' ')
  cp "$saved" "$padded"
  if [ "$have" -lt "$want" ]; then
    printf '%*s' "$((want - have))" '' >>"$history"
  elif [ "$have" -gt "$want" ]; then
    printf '%*s' "$((have - want))" '' >>"$padded"
  fi
  # One read and one write (the block is larger than the file), no truncation.
  dd if="$padded" of="$history" bs=1048576 conv=notrunc 2>/dev/null
  # dd cuts its output file at the seek position.
  dd if=/dev/null of="$history" bs=1 seek="$want" 2>/dev/null
}

cleanup() {
  # A Neovim that is still running here means the test was stopped part-way
  # (Ctrl-C, a signal, the terminal closed). Tell it to quit and wait: it
  # saves the project history and views for the sample files on its way
  # out, and those must not land after the history is put back and the
  # views are removed below. One that has not gone after 10 seconds is
  # killed.
  if [ -f "$work/nvim.pid" ]; then
    nvim_pid=$(cat "$work/nvim.pid")
    kill -HUP "$nvim_pid" 2>/dev/null
    tries=0
    while kill -0 "$nvim_pid" 2>/dev/null && [ "$tries" -lt 110 ]; do
      tries=$((tries + 1))
      if [ "$tries" -eq 100 ]; then
        kill -KILL "$nvim_pid" 2>/dev/null
      fi
      sleep 0.1
    done
  fi
  if [ ! -f "$work/project_history.json" ]; then
    # There was none before, so this one holds only the sample directories.
    rm -f "$history"
  elif [ -f "$history" ]; then
    restore_history
  else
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
export LUSH_SMOKE_LUA=$here/smoke.lua
# Where the exit status of Neovim is left, to tell a Neovim that died from
# one that was never started.
export LUSH_SMOKE_STATUS=$work/nvim.status
# LUSH_SMOKE_NVIM: test another Neovim build, e.g. a release tarball.
export LUSH_SMOKE_NVIM=${LUSH_SMOKE_NVIM:-nvim}
# The paths come from the environment, so one with a space in it works.
load='execute "luafile" fnameescape($LUSH_SMOKE_LUA)'
# Neovim leaves its process id as soon as it starts, for cleanup to wait on.
export LUSH_SMOKE_PID=$work/nvim.pid
leave_pid='call writefile([getpid()], $LUSH_SMOKE_PID)'

cd "$work/files" || exit 1
wrapper=
interrupted=
if command -v script >/dev/null 2>&1; then
  # A pseudo-terminal gives Neovim a real UI, so noice and the statusline run
  # as they do in normal use.
  #
  # script(1) copies its standard input to the pseudo-terminal. That is no
  # use here, and with the standard input of whoever starts the test it does
  # harm:
  #   - from a terminal, what is typed during the test, Ctrl-C included,
  #     goes to the test's Neovim;
  #   - text waiting on a pipe is typed into it;
  #   - BSD script (macOS) refuses to start on a socket or a FIFO
  #     ("tcgetattr/ioctl: Operation not supported on socket"), which is
  #     what agents and some task runners pass.
  # So it always gets /dev/null. Both kinds of script pass that end-of-file
  # on by typing Ctrl-D, which run.sh takes before Neovim starts.
  #
  # The commands are in a file so that they run in bash whatever shell
  # script(1) picks, with nothing to quote twice.
  cat >"$work/run.sh" <<EOF
stty cols 160 rows 50 2>/dev/null
IFS= read -r -t 2 _
"\$LUSH_SMOKE_NVIM" --cmd '$leave_pid' -c '$load'
echo \$? >"\$LUSH_SMOKE_STATUS"
EOF
  # Ctrl-C reaches script(1) too. BSD script dies of it; util-linux script
  # ends its command and exits normally, and bash would then carry on and
  # report a Neovim that failed. Note the interrupt, and end on it below.
  trap 'interrupted=1' INT
  # util-linux and BSD script take different flags.
  if script --version </dev/null >/dev/null 2>&1; then
    script -qec "bash ../run.sh" /dev/null </dev/null >/dev/null 2>"$work/wrapper.err"
  else
    script -q /dev/null bash ../run.sh </dev/null >/dev/null 2>"$work/wrapper.err"
  fi
  wrapper=$?
  trap - INT
  if [ -n "$interrupted" ] && [ ! -f "$report" ]; then
    kill -INT $$ # cleanup runs from the EXIT trap
  fi
else
  "$LUSH_SMOKE_NVIM" --headless --cmd "$leave_pid" -c "$load" </dev/null >/dev/null 2>&1
  echo $? >"$LUSH_SMOKE_STATUS"
fi
cd "$here" || exit 1

status=0
if [ -f "$report" ]; then
  cat "$report"
  grep -q '^RESULT: PASS' "$report" || status=1
else
  status=1
  if [ -f "$LUSH_SMOKE_STATUS" ]; then
    code=$(cat "$LUSH_SMOKE_STATUS")
    if [ "$code" = 126 ] || [ "$code" = 127 ]; then
      echo "FAIL: could not start Neovim ('$LUSH_SMOKE_NVIM', exit status $code)"
    elif [ "$code" -gt 128 ] 2>/dev/null; then
      echo "FAIL: Neovim was killed by signal $((code - 128)) before it wrote a report"
    else
      echo "FAIL: Neovim exited with status $code without writing a report (crash or startup error)"
    fi
  else
    echo "FAIL: Neovim was not started, or was stopped before it finished"
    echo "  script(1) exited with status $wrapper"
    sed 's/^/  /' "$work/wrapper.err"
  fi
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

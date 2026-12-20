#!/usr/bin/env bash
# LushNvim installer.
#
# Installs LushNvim next to your normal Neovim setup, not over it: the config
# goes to ~/.config/lushnvim, its plugins and tools to ~/.local/share/lushnvim,
# and a `lushnvim` command starts it. Plain `nvim` keeps using ~/.config/nvim.
#
#   curl -fsSL https://raw.githubusercontent.com/berrym/LushNvim/master/scripts/install.sh | bash
#
# With options:
#
#   curl -fsSL .../scripts/install.sh | bash -s -- --alias lvi
#   scripts/install.sh --link ~/src/LushNvim     # use a checkout you already have
#   scripts/install.sh --uninstall
#
# Run it again to update an installation. See --help for every option.

set -u

REPO_DEFAULT=https://github.com/berrym/LushNvim.git
MARKER="# LushNvim launcher (written by scripts/install.sh)"
MIN_MAJOR=0
MIN_MINOR=12

usage() {
  cat <<'EOF'
Usage: install.sh [options]

  --name NAME       App name and command (default: lushnvim). The config lives
                    in ~/.config/NAME, data in ~/.local/share/NAME.
  --alias NAME      Also install a second, shorter command. Repeatable.
  --link DIR        Use the LushNvim checkout in DIR (linked, not cloned).
  --repo URL        Clone from URL (default: the LushNvim repository).
  --branch REF      Branch or tag to clone (default: the repository's default).
  --bin DIR         Where the command goes (default: ~/.local/bin).
  --no-bootstrap    Skip installing plugins and tools now; they are installed
                    the first time the command runs.
  --uninstall       Remove the command, the config and its data directories.
  --yes             Do not ask before removing anything.
  -h, --help        Show this help.
EOF
}

say() { printf '%s\n' "$*"; }
step() { printf '\n==> %s\n' "$*"; }
warn() { printf 'warning: %s\n' "$*" >&2; }
die() {
  printf 'error: %s\n' "$*" >&2
  exit 1
}

have() { command -v "$1" >/dev/null 2>&1; }

# Ask a yes/no question on the terminal, also when the script is piped in.
confirm() {
  if [ "$assume_yes" = 1 ]; then
    return 0
  fi
  if ! { true </dev/tty; } 2>/dev/null; then
    die "no terminal to ask on; run again with --yes to confirm: $1"
  fi
  printf '%s [y/N] ' "$1" >/dev/tty
  read -r answer </dev/tty || answer=
  case $answer in
    y | Y | yes | YES) return 0 ;;
    *) return 1 ;;
  esac
}

valid_name() {
  case $1 in
    '' | *[!A-Za-z0-9._-]* | .* | -*) return 1 ;;
    *) return 0 ;;
  esac
}

is_our_launcher() {
  [ -f "$1" ] && grep -qF "$MARKER" "$1" 2>/dev/null
}

# A command name is free when nothing uses it, or what uses it is ours.
check_command_name() {
  target=$bin_dir/$1
  if [ -L "$target" ] && is_our_launcher "$target"; then
    return 0
  fi
  if [ -e "$target" ] || [ -L "$target" ]; then
    is_our_launcher "$target" || die "$target exists and was not written by this installer"
    return 0
  fi
  if have "$1"; then
    die "a '$1' command already exists ($(command -v "$1")); choose another with --name or --alias"
  fi
}

check_requirements() {
  step "Checking requirements"
  have nvim || die "Neovim is not installed (need $MIN_MAJOR.$MIN_MINOR or later)"
  version=$(nvim --version | sed -n '1s/^NVIM v\([0-9][0-9]*\.[0-9][0-9]*\).*/\1/p')
  major=${version%%.*}
  minor=${version#*.}
  if [ -z "$version" ]; then
    warn "could not read the Neovim version; need $MIN_MAJOR.$MIN_MINOR or later"
  elif [ "$major" -lt "$MIN_MAJOR" ] || { [ "$major" -eq "$MIN_MAJOR" ] && [ "$minor" -lt "$MIN_MINOR" ]; }; then
    die "Neovim $version is too old (need $MIN_MAJOR.$MIN_MINOR or later)"
  else
    say "  ok       Neovim $version"
  fi
  have git || die "git is not installed"
  say "  ok       git"
  if have cc || have gcc || have clang; then
    say "  ok       C compiler"
  else
    warn "no C compiler found; treesitter parsers cannot be built"
  fi

  # Not needed to start, but parts of the config stay off without them.
  for entry in \
    "tree-sitter:builds treesitter parsers" \
    "node:JS/TS, web and several language servers" \
    "go:Go tools (gopls, delve)" \
    "cargo:Rust support" \
    "python3:Python support" \
    "rg:live grep" \
    "fd:faster file finding"; do
    tool=${entry%%:*}
    if have "$tool"; then
      say "  ok       $tool"
    else
      say "  missing  $tool (${entry#*:})"
    fi
  done
}

install_config() {
  step "Installing the config in $config_dir"
  mkdir -p "$(dirname "$config_dir")" || die "cannot create $(dirname "$config_dir")"

  if [ -n "$link_dir" ]; then
    [ -f "$link_dir/init.lua" ] && [ -f "$link_dir/lua/example_user_config.lua" ] ||
      die "$link_dir is not a LushNvim checkout"
    link_dir=$(cd "$link_dir" && pwd -P)
    if [ -L "$config_dir" ]; then
      rm "$config_dir"
    elif [ -e "$config_dir" ]; then
      die "$config_dir exists and is not a link; move it away first"
    fi
    ln -s "$link_dir" "$config_dir" || die "cannot link $config_dir"
    say "  linked to $link_dir"
  elif [ -d "$config_dir/.git" ]; then
    [ -f "$config_dir/lua/example_user_config.lua" ] ||
      die "$config_dir is a git checkout, but not of LushNvim"
    if [ -L "$config_dir" ]; then
      say "  $config_dir is a link to your own checkout; not updating it"
    else
      say "  already installed; updating"
      git -C "$config_dir" pull --ff-only ||
        warn "could not update (local changes?); continuing with what is there"
    fi
  elif [ -e "$config_dir" ] || [ -L "$config_dir" ]; then
    die "$config_dir exists and is not a LushNvim checkout; move it away or pick another --name"
  else
    if [ -n "$branch" ]; then
      git clone --branch "$branch" "$repo" "$config_dir" || die "git clone failed"
    else
      git clone "$repo" "$config_dir" || die "git clone failed"
    fi
  fi

  if [ ! -f "$config_dir/lua/user/config.lua" ]; then
    mkdir -p "$config_dir/lua/user"
    cp "$config_dir/lua/example_user_config.lua" "$config_dir/lua/user/config.lua" ||
      die "cannot create lua/user/config.lua"
    say "  created lua/user/config.lua from the example"
  else
    say "  kept your lua/user/config.lua"
  fi
}

install_commands() {
  step "Installing the command in $bin_dir"
  mkdir -p "$bin_dir" || die "cannot create $bin_dir"
  launcher=$bin_dir/$name
  rm -f "$launcher"
  cat >"$launcher" <<EOF
#!/bin/sh
$MARKER
# Starts Neovim with the LushNvim config; plain \`nvim\` is unaffected.
NVIM_APPNAME=$name exec nvim "\$@"
EOF
  chmod +x "$launcher" || die "cannot make $launcher executable"
  say "  $launcher"
  for alias_name in $aliases; do
    rm -f "$bin_dir/$alias_name"
    ln -s "$name" "$bin_dir/$alias_name" || die "cannot create $bin_dir/$alias_name"
    say "  $bin_dir/$alias_name -> $name"
  done
}

bootstrap() {
  step "Installing plugins, tools and parsers (this takes a few minutes)"
  mkdir -p "$state_dir" || die "cannot create $state_dir"
  log=$state_dir/install.log
  say "  downloading plugins..."
  # The progress lines come through descriptor 3; everything else Neovim
  # prints (lazy.nvim's clone output, mostly) goes to the log.
  if NVIM_APPNAME=$name LUSH_BOOTSTRAP_OUT=/dev/fd/3 \
    nvim --headless -c "luafile $config_dir/scripts/bootstrap.lua" 3>&1 >"$log" 2>&1; then
    return 0
  fi
  warn "the first-run install did not finish cleanly; '$name' will carry on with it when started"
  warn "the full output is in $log"
}

finish_message() {
  step "Done"
  say "Start LushNvim with:  $name"
  say "Your settings:        $config_dir/lua/user/config.lua"
  say "Plain 'nvim' still uses its own config."
  case ":$PATH:" in
    *":$bin_dir:"*) ;;
    *)
      say ""
      warn "$bin_dir is not on your PATH. Add this to your shell startup file:"
      say "  export PATH=\"$bin_dir:\$PATH\""
      ;;
  esac
}

uninstall() {
  step "Uninstalling $name"
  found=
  for target in "$config_dir" "$data_dir" "$state_dir" "$cache_dir"; do
    if [ -e "$target" ] || [ -L "$target" ]; then
      found="$found $target"
    fi
  done
  commands=
  if [ -d "$bin_dir" ]; then
    for candidate in "$bin_dir"/*; do
      # The launcher itself, and links to it (aliases).
      if is_our_launcher "$candidate" && grep -qF "NVIM_APPNAME=$name " "$candidate"; then
        commands="$commands $candidate"
      fi
    done
  fi
  if [ -z "$found" ] && [ -z "$commands" ]; then
    say "Nothing to remove."
    return 0
  fi

  say "This removes:"
  for target in $commands; do
    say "  $target"
  done
  for target in $found; do
    if [ -L "$target" ]; then
      say "  $target (link only; $(readlink "$target") is kept)"
    else
      say "  $target"
    fi
  done
  if [ -f "$config_dir/lua/user/config.lua" ] && [ ! -L "$config_dir" ]; then
    say "Your settings in $config_dir/lua/user/config.lua are removed with it."
  fi
  confirm "Remove these?" || die "nothing was removed"

  for target in $commands; do
    rm -f "$target"
  done
  for target in $found; do
    if [ -L "$target" ]; then
      rm -f "$target"
    else
      rm -rf "$target"
    fi
  done
  say "Removed."
}

main() {
  name=lushnvim
  aliases=
  link_dir=
  repo=${LUSHNVIM_REPO:-$REPO_DEFAULT}
  branch=
  bin_dir=$HOME/.local/bin
  do_bootstrap=1
  do_uninstall=0
  assume_yes=0

  while [ $# -gt 0 ]; do
    case $1 in
      --name | --alias | --link | --repo | --branch | --bin)
        [ $# -ge 2 ] || die "$1 needs a value"
        case $1 in
          --name) name=$2 ;;
          --alias) aliases="$aliases $2" ;;
          --link) link_dir=$2 ;;
          --repo) repo=$2 ;;
          --branch) branch=$2 ;;
          --bin) bin_dir=$2 ;;
        esac
        shift 2
        ;;
      --no-bootstrap)
        do_bootstrap=0
        shift
        ;;
      --uninstall)
        do_uninstall=1
        shift
        ;;
      --yes | -y)
        assume_yes=1
        shift
        ;;
      -h | --help)
        usage
        exit 0
        ;;
      *) die "unknown option: $1 (see --help)" ;;
    esac
  done

  valid_name "$name" || die "invalid --name: '$name'"
  # NVIM_APPNAME=nvim is the normal config; this installer never touches it.
  [ "$name" != nvim ] || die "--name nvim would be your normal Neovim config; choose another name"
  for alias_name in $aliases; do
    valid_name "$alias_name" || die "invalid --alias: '$alias_name'"
    [ "$alias_name" != nvim ] || die "--alias nvim would replace the nvim command"
  done

  config_dir=${XDG_CONFIG_HOME:-$HOME/.config}/$name
  data_dir=${XDG_DATA_HOME:-$HOME/.local/share}/$name
  state_dir=${XDG_STATE_HOME:-$HOME/.local/state}/$name
  cache_dir=${XDG_CACHE_HOME:-$HOME/.cache}/$name

  if [ "$do_uninstall" = 1 ]; then
    uninstall
    exit 0
  fi

  check_requirements
  for command_name in $name $aliases; do
    check_command_name "$command_name"
  done
  install_config
  install_commands
  if [ "$do_bootstrap" = 1 ]; then
    bootstrap
  fi
  finish_message
}

# Everything above only defines functions, so a download that is cut off
# part-way runs nothing.
main "$@"

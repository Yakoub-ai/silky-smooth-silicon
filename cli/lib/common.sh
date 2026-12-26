#!/usr/bin/env bash
# Shared helpers for the silky CLI. Compatible with macOS Bash 3.2.

SILKY_VERSION="1.3.2"
SILKY_DRY_RUN="${SILKY_DRY_RUN:-0}"
SILKY_SUPPORT_DIR="${HOME}/Library/Application Support/Silky Smooth Silicon"
SILKY_EXIT_CANCELLED=77
export SILKY_VERSION SILKY_DRY_RUN

if [ "${SILKY_TEST:-0}" = "1" ]; then
  # Tests put mocks first on PATH and may redirect the sudoers directory.
  SILKY_SUDOERS_DIR="${SILKY_SUDOERS_DIR:-/etc/sudoers.d}"
else
  # Use Apple's tools only. Homebrew's GNU versions of du, find and stat take
  # different flags, and privileged commands must never come from a user path.
  PATH="/usr/bin:/bin:/usr/sbin:/sbin"
  export PATH
  SILKY_SUDOERS_DIR="/etc/sudoers.d"
fi
SILKY_SUDOERS_FILE="${SILKY_SUDOERS_DIR}/silky-smooth-silicon"

silky_have() {
  command -v "$1" >/dev/null 2>&1
}

PMSET_BIN="$(command -v pmset || echo /usr/bin/pmset)"
SYSCTL_BIN="$(command -v sysctl || echo /usr/sbin/sysctl)"
SUDO_BIN="$(command -v sudo || echo /usr/bin/sudo)"
OSASCRIPT_BIN="$(command -v osascript || echo /usr/bin/osascript)"

silky_info() {
  printf '%s\n' "$*"
}

silky_warn() {
  printf 'WARN  %s\n' "$*" >&2
}

silky_err() {
  printf 'ERROR %s\n' "$*" >&2
}

silky_die() {
  silky_err "$*"
  exit 1
}

silky_is_dry_run() {
  [ "${SILKY_DRY_RUN}" = "1" ]
}

# Ask before a destructive command. $1 is 1 when --yes was given.
# $2 is printed if the person declines. Dry-run skips the question.
# Returns 1 when nothing should change.
silky_confirm() {
  if [ "${1:-0}" = "1" ] || silky_is_dry_run; then
    return 0
  fi
  [ -t 0 ] || silky_die "Run again with --yes to confirm."
  printf 'Continue? [y/N] '
  read -r _answer
  case "$_answer" in
    y|Y|yes|YES) return 0 ;;
  esac
  silky_info "${2:-Nothing was changed.}"
  return 1
}

silky_is_number() {
  case "$1" in
    ''|*[!0-9]*) return 1 ;;
  esac
  [ "${#1}" -le 9 ]
}

silky_shell_quote() {
  # Single-quote a string for safe inclusion in a shell command.
  printf "'%s'" "$(printf '%s' "$1" | sed "s/'/'\\\\''/g")"
}

silky_join_quoted() {
  _out=""
  for _arg in "$@"; do
    _q="$(silky_shell_quote "$_arg")"
    _out="${_out:+$_out }$_q"
  done
  printf '%s\n' "$_out"
}

# Run one shell command line as root through a single administrator prompt.
# Returns SILKY_EXIT_CANCELLED when the user dismisses the prompt.
silky_admin_prompt() {
  _escaped="$(printf '%s' "$1" | sed 's/\\/\\\\/g; s/"/\\"/g')"
  _prompt_rc=0
  _prompt_err="$("$OSASCRIPT_BIN" -e "do shell script \"$_escaped\" with administrator privileges with prompt \"Silky Smooth Silicon wants to change system settings.\"" 2>&1 >/dev/null)" || _prompt_rc=$?
  if [ "$_prompt_rc" -eq 0 ]; then
    return 0
  fi
  case "$_prompt_err" in
    *"-128"*)
      silky_err "Cancelled. Administrator approval is needed for this change."
      return "$SILKY_EXIT_CANCELLED"
      ;;
  esac
  silky_err "${_prompt_err:-Administrator approval failed.}"
  return 1
}

# Run privileged commands from stdin, one shell-quoted command per line.
# Passwordless sudo is tried first. Whatever sudo refuses goes into ONE
# administrator prompt, so a mode change never asks for a password twice.
silky_privileged_batch() {
  _pending=""
  while IFS= read -r _line; do
    [ -n "$_line" ] || continue
    if silky_is_dry_run; then
      printf 'DRY   sudo %s\n' "$(printf '%s' "$_line" | tr -d "'")"
      continue
    fi
    if [ -z "$_pending" ]; then
      _rc=0
      if [ "$(id -u)" = "0" ]; then
        _err="$(eval "$_line" 2>&1 >/dev/null </dev/null)" || _rc=$?
      else
        _err="$(eval "LC_ALL=C \"\$SUDO_BIN\" -n $_line" 2>&1 >/dev/null </dev/null)" || _rc=$?
      fi
      if [ "$_rc" -eq 0 ]; then
        continue
      fi
      case "$_err" in
        *"password is required"*|*"terminal is required"*|*"no tty"*|*"not allowed"*|*"may not run"*|*"not in the sudoers"*) ;;
        *)
          # sudo ran the command and the command itself failed.
          silky_err "${_err:-Command failed: $_line}"
          return "$_rc"
          ;;
      esac
    fi
    _pending="${_pending:+$_pending && }$_line"
  done
  [ -n "$_pending" ] || return 0
  silky_admin_prompt "$_pending"
}

silky_pmset() {
  "$PMSET_BIN" "$@"
}

silky_sysctl_n() {
  "$SYSCTL_BIN" -n "$1" 2>/dev/null
}

# /usr/bin/git, python3 and xcrun are stubs that open an "install developer
# tools" dialog on Macs without them, so always check before calling one.
silky_have_devtools() {
  _dev="$(xcode-select -p 2>/dev/null)" || return 1
  [ -d "$_dev" ]
}

silky_have_simctl() {
  silky_have_devtools && xcrun --find simctl >/dev/null 2>&1
}

silky_git_bin() {
  if [ "${SILKY_TEST:-0}" != "1" ]; then
    for _git in /opt/homebrew/bin/git /usr/local/bin/git; do
      if [ -x "$_git" ]; then
        printf '%s\n' "$_git"
        return 0
      fi
    done
  fi
  silky_have_devtools || return 1
  command -v git
}

# Follow symlinks to the real file, so a settings file kept in a dotfiles
# folder is updated in place instead of being replaced by a plain copy.
silky_resolve_link() {
  _target="$1"
  _hops=0
  while [ -L "$_target" ] && [ "$_hops" -lt 20 ]; do
    _next="$(readlink "$_target")"
    case "$_next" in
      /*) _target="$_next" ;;
      *) _target="$(dirname "$_target")/$_next" ;;
    esac
    _hops=$((_hops + 1))
  done
  printf '%s\n' "$_target"
}

# Set cleanupPeriodDays while keeping every other key, in its original order.
silky_json_set_cleanup_days() {
  _path="$(silky_resolve_link "$1")"
  _days="$2"

  if silky_is_dry_run; then
    printf 'DRY   set %s cleanupPeriodDays=%s (preserve existing keys)\n' "$_path" "$_days"
    return 0
  fi

  mkdir -p "$(dirname "$_path")"
  # A malformed file makes JSON.parse throw, and the original is left alone.
  if ! _new="$("$OSASCRIPT_BIN" -l JavaScript - "$_path" "$_days" 2>/dev/null <<'JXA'
function run(argv) {
  ObjC.import("Foundation");
  var text = "";
  if ($.NSFileManager.defaultManager.fileExistsAtPath(argv[0])) {
    text = $.NSString.stringWithContentsOfFileEncodingError(argv[0], $.NSUTF8StringEncoding, null).js;
    if (text === undefined) { throw new Error("unreadable"); }
  }
  var data = text.trim() ? JSON.parse(text) : {};
  if (data === null || typeof data !== "object" || Array.isArray(data)) {
    throw new Error("not a JSON object");
  }
  data.cleanupPeriodDays = parseInt(argv[1], 10);
  return JSON.stringify(data, null, 2);
}
JXA
)" || [ -z "$_new" ]; then
    silky_err "$_path is not valid JSON, so it was left unchanged."
    return 1
  fi

  _tmp="${_path}.silky-tmp"
  if [ -e "$_path" ]; then
    cp -p "$_path" "$_tmp" # carries over the file permissions
  fi
  printf '%s\n' "$_new" >"$_tmp"
  mv -f "$_tmp" "$_path"
}

silky_human_kb() {
  awk -v kb="${1:-0}" 'BEGIN {
    if (kb >= 1048576) printf "%.1f GB\n", kb / 1048576
    else if (kb >= 1024) printf "%.0f MB\n", kb / 1024
    else printf "%d KB\n", kb
  }'
}

silky_human_gb_from_bytes() {
  echo $((${1:-0} / 1024 / 1024 / 1024))
}

silky_ram_mb() {
  _bytes="$(silky_sysctl_n hw.memsize || true)"
  echo $((${_bytes:-0} / 1024 / 1024))
}

# --- Trash ---

silky_trash() {
  if [ "${SILKY_TEST:-0}" = "1" ]; then
    # The real call ignores HOME and would fill the tester's own Trash.
    _dest="${HOME}/.Trash/$(basename "$1")"
    while [ -e "$_dest" ]; do _dest="$_dest 2"; done
    mkdir -p "${HOME}/.Trash" && mv "$1" "$_dest" 2>/dev/null
    return
  fi
  "$OSASCRIPT_BIN" -l JavaScript - "$1" >/dev/null 2>&1 <<'JXA'
function run(argv) {
  ObjC.import("Foundation");
  var url = $.NSURL.fileURLWithPath(argv[0]);
  if (!$.NSFileManager.defaultManager.trashItemAtURLResultingItemURLError(url, null, null)) {
    throw new Error("could not move to the Trash");
  }
}
JXA
}

# silky_trash_row <path> <size in KB>: move to the Trash and print the result.
silky_trash_row() {
  if silky_trash "$1" && [ ! -e "$1" ]; then
    printf 'trashed\t%s\t%s\t\n' "${2:-0}" "$1"
  else
    printf 'failed\t0\t%s\tmacOS did not allow it. Drag it to the Trash in Finder.\n' "$1"
    return 1
  fi
}

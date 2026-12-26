#!/usr/bin/env bash
# Password-free mode switching and complete removal.

SILKY_BUNDLE_ID="dev.silkysilicon.SilkySmoothSilicon"

# sudo's plain "*" wildcard also matches spaces, which would let extra sysctl
# settings through. These rules are anchored regular expressions instead, and
# need sudo 1.9.10 or later (macOS 14 and up have it).
silky_sudoers_body() {
  cat <<EOF
# Silky Smooth Silicon: change power modes without a password.
# Limited to six pmset settings and the GPU memory limit.
Cmnd_Alias SILKY_PMSET = /usr/bin/pmset ^-[bc] (powermode|lowpowermode|powernap|lessbright|sleep|womp) [0-9]{1,3}\$
Cmnd_Alias SILKY_GPU = /usr/sbin/sysctl ^iogpu\\.wired_limit_mb=[0-9]{1,7}\$
$1 ALL=(root) NOPASSWD: SILKY_PMSET, SILKY_GPU
EOF
}

# on | outdated | off
silky_permissions_status() {
  if [ ! -e "$SILKY_SUDOERS_FILE" ]; then
    echo off
    return
  fi
  case "$(LC_ALL=C "$SUDO_BIN" -n -l 2>/dev/null || true)" in
    # Version 1.0 installed a broader rule.
    *"/usr/sbin/sysctl iogpu.wired_limit_mb"*"=*"*) echo outdated ;;
    *) echo on ;;
  esac
}

# Run a root shell script: sudo in a terminal, one admin prompt in the app.
# If sudo needs no password, neither is used, so nothing waits for an answer.
silky_root_script() {
  if [ "$(id -u)" = "0" ]; then
    /bin/sh -c "$1"
  elif "$SUDO_BIN" -n /usr/bin/true >/dev/null 2>&1; then
    "$SUDO_BIN" -n /bin/sh -c "$1"
  elif [ -t 0 ] && [ -t 1 ]; then
    "$SUDO_BIN" /bin/sh -c "$1"
  else
    silky_admin_prompt "/bin/sh -c $(silky_shell_quote "$1")"
  fi
}

silky_permissions_install() {
  _user="$1"
  case "$_user" in
    ''|root|ALL|*[!A-Za-z0-9._-]*|-*) silky_die "Can't write a sudo rule for the user name '$_user'." ;;
  esac
  id "$_user" >/dev/null 2>&1 || silky_die "There is no user named '$_user' on this Mac."

  _body="$(silky_sudoers_body "$_user")"
  _tmp="$(mktemp "${TMPDIR:-/tmp}/silky-sudoers.XXXXXX")"
  printf '%s\n' "$_body" >"$_tmp"
  _check=0
  _msg="$(visudo -cf "$_tmp" 2>&1)" || _check=$?
  rm -f "$_tmp"
  if [ "$_check" -ne 0 ]; then
    silky_err "$_msg"
    silky_die "visudo rejected the rule, so nothing was installed."
  fi

  if silky_is_dry_run; then
    printf '%s\n' "$_body"
    silky_info "visudo accepted this rule."
    silky_info "DRY   install it as $SILKY_SUDOERS_FILE"
    return 0
  fi

  silky_load_power
  silky_save_original_power
  # Written under a dotted name (sudo ignores those), checked again as root,
  # then moved into place. The live file is never half-written.
  _dest="$(silky_shell_quote "$SILKY_SUDOERS_FILE")"
  _stage="$(silky_shell_quote "${SILKY_SUDOERS_FILE}.new")"
  _visudo="$(command -v visudo)"
  silky_root_script "umask 077; mkdir -p $(silky_shell_quote "$SILKY_SUDOERS_DIR"); printf '%s\\n' $(silky_shell_quote "$_body") > $_stage && $_visudo -cf $_stage >/dev/null && chmod 440 $_stage && mv -f $_stage $_dest || { rm -f $_stage; exit 1; }" || return $?
  silky_info "Mode switching no longer needs a password."
}

silky_permissions_remove() {
  if [ ! -e "$SILKY_SUDOERS_FILE" ]; then
    silky_info "No password-free rule is installed."
    return 0
  fi
  if silky_is_dry_run; then
    silky_info "DRY   remove $SILKY_SUDOERS_FILE"
    return 0
  fi
  silky_root_script "rm -f $(silky_shell_quote "$SILKY_SUDOERS_FILE")" || return $?
  silky_info "Removed the password-free rule."
}

silky_permissions() {
  _what="${1:-status}"
  if [ "$#" -gt 0 ]; then shift; fi
  _user="$(id -un)"
  while [ "$#" -gt 0 ]; do
    case "$1" in
      --dry-run) SILKY_DRY_RUN=1 ;;
      --user)
        [ "$#" -ge 2 ] || silky_die "--user needs a name"
        _user="$2"
        shift
        ;;
      *) silky_die "Unknown flag for silky permissions: $1" ;;
    esac
    shift
  done
  case "$_what" in
    status) silky_permissions_status ;;
    install) silky_permissions_install "$_user" ;;
    remove) silky_permissions_remove ;;
    *) silky_die "Usage: silky permissions <status|install|remove>" ;;
  esac
}

silky_uninstall() {
  _yes=0
  while [ "$#" -gt 0 ]; do
    case "$1" in
      --dry-run) SILKY_DRY_RUN=1 ;;
      --yes) _yes=1 ;;
      *) silky_die "Unknown flag for silky uninstall: $1" ;;
    esac
    shift
  done

  silky_info "This removes the Silky Smooth Silicon app, the silky command, its settings"
  silky_info "and its password-free rule, and restores your power settings."
  if [ "$_yes" != "1" ] && ! silky_is_dry_run; then
    [ -t 0 ] || silky_die "Run again with --yes to confirm."
    printf 'Continue? [y/N] '
    read -r _answer
    case "$_answer" in y|Y|yes|YES) ;; *) silky_info "Nothing was removed."; return 0 ;; esac
  fi

  # Reset first, while the password-free rule still works.
  silky_reset || silky_warn "Power settings were not restored. You can change them in System Settings, under Battery or Energy."
  silky_permissions_remove || silky_warn "Couldn't remove $SILKY_SUDOERS_FILE"

  for _dir in "${SILKY_APPS_DIR:-/Applications}" "${HOME}/Applications"; do
    _app="$_dir/Silky Smooth Silicon.app"
    [ -d "$_app" ] || continue
    if silky_is_dry_run; then
      silky_info "DRY   remove $_app"
      continue
    fi
    "$_app/Contents/MacOS/SilkySmoothSilicon" --unregister-login-item >/dev/null 2>&1 || true
    pkill -x SilkySmoothSilicon 2>/dev/null || true
    if rm -rf "$_app" 2>/dev/null; then silky_info "Removed $_app"; else silky_warn "Couldn't remove $_app"; fi
  done

  for _link in "${HOME}/.local/bin/silky" /usr/local/bin/silky; do
    if [ -L "$_link" ] || [ -f "$_link" ]; then
      # Only remove our own command, not another tool that is also named silky.
      case "$(readlink "$_link" 2>/dev/null || true)$(head -n 2 "$_link" 2>/dev/null || true)" in
        *"Silky Smooth Silicon"*|*silky-smooth-silicon*)
          if silky_is_dry_run; then
            silky_info "DRY   remove $_link"
          elif rm -f "$_link" 2>/dev/null; then
            silky_info "Removed $_link"
          else
            silky_warn "Couldn't remove $_link"
          fi
          ;;
      esac
    fi
  done

  if silky_is_dry_run; then
    silky_info "DRY   remove $SILKY_SUPPORT_DIR and app preferences"
    return 0
  fi
  rm -rf "$SILKY_SUPPORT_DIR" "${HOME}/.local/share/silky-smooth-silicon"
  defaults delete "$SILKY_BUNDLE_ID" >/dev/null 2>&1 || true
  silky_info "Silky Smooth Silicon is uninstalled."
}

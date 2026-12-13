#!/usr/bin/env bash
# ==============================================================================
# Safari Resource & Privacy Optimizer for macOS Ventura (MacBook Pro A1708)
#
# Tailored for dual-core Intel macOS Ventura 13.7.x with 1Password:
#   - Disables Safari AutoFill / password storage (defers to 1Password)
#   - Disables Siri / Search Suggestions & background link/hit preloading
#   - Minimizes Start Page, GPU/WindowServer, and disk/history churn
#   - Optionally installs a native Safari Content Blocker (AdGuard via mas)
#   - 100% reversible via --revert; TCC-aware for Safari's sandboxed container
#
# Package manager note: MacPorts (/opt/local/bin/port) is used on this host.
# ==============================================================================

set -uo pipefail

SCRIPT_NAME="$(basename "$0")"
SCRIPT_VERSION="1.0.0"

# --- Resolve real target user (safe even if invoked via sudo) -----------------
if [[ -n "${SUDO_USER:-}" && "${SUDO_USER}" != "root" ]]; then
  TARGET_USER="$SUDO_USER"
else
  TARGET_USER="$(id -un)"
fi
TARGET_UID="$(id -u "$TARGET_USER")"
TARGET_HOME="$(dscl . -read "/Users/$TARGET_USER" NFSHomeDirectory 2>/dev/null | awk '{print $2}')"
TARGET_HOME="${TARGET_HOME:-$HOME}"

SAFARI_CONTAINER="$TARGET_HOME/Library/Containers/com.apple.Safari"
SAFARI_PLIST="$SAFARI_CONTAINER/Data/Library/Preferences/com.apple.Safari.plist"
STATE_DIR="$TARGET_HOME/.ventura-a1708-optimizer/safari"
ORIG_PLIST_BACKUP="$STATE_DIR/original-com.apple.Safari.plist"

# AdGuard for Safari (free native Content Blocking API app on Mac App Store)
ADGUARD_MAS_ID="1440147259"

# --- Options & defaults -------------------------------------------------------
ACTION=""
INSTALL_BLOCKER=false
HISTORY_DAYS=14
ASSUME_YES=false

# --- Counters -----------------------------------------------------------------
CNT_OK=0
CNT_SKIP=0
CNT_BLOCKED=0
CNT_WARN=0
TCC_SAFARI_BLOCKED=false

# --- Colors -------------------------------------------------------------------
if [[ -t 1 ]]; then
  C_RESET=$'\033[0m'
  C_BOLD=$'\033[1m'
  C_DIM=$'\033[2m'
  C_GREEN=$'\033[32m'
  C_YELLOW=$'\033[33m'
  C_RED=$'\033[31m'
  C_CYAN=$'\033[36m'
  C_BLUE=$'\033[34m'
else
  C_RESET="" C_BOLD="" C_DIM="" C_GREEN="" C_YELLOW="" C_RED="" C_CYAN="" C_BLUE=""
fi

# ==============================================================================
# Safari Preference Table: "key|type|value|description"
# ==============================================================================
build_safari_prefs() {
  SAFARI_PREFS=(
    # 1. Disable built-in AutoFill & password storage (use 1Password instead)
    "AutoFillPasswords|-bool|false|Disable Safari password storage/AutoFill"
    "AutoFillCreditCardData|-bool|false|Disable Safari credit card AutoFill"
    "AutoFillFromAddressBook|-bool|false|Disable Safari contact/address AutoFill"
    "AutoFillMiscellaneousForms|-bool|false|Disable Safari other forms AutoFill"

    # 2. Disable Apple / Siri / Search Suggestions & background preloading
    "UniversalSearchEnabled|-bool|false|Disable Safari Suggestions (Apple/Spotlight)"
    "SuppressSearchSuggestions|-bool|true|Disable search engine live suggestions"
    "PreloadTopHit|-bool|false|Disable background Preload Top Hit"
    "WebsiteSpecificSearchEnabled|-bool|false|Disable Quick Website Search indexing"
    "ShowSiriSuggestionsPreference|-bool|false|Disable Siri Suggestions on Start Page"
    "HideStartPageSiriSuggestionsEmptyItemView|-bool|true|Hide Siri Suggestions empty view"

    # 3. Minimize Start Page, GPU/WindowServer, and background resource churn
    "NewWindowBehavior|-int|1|Open new windows to Empty Page (avoid Start Page)"
    "NewTabBehavior|-int|1|Open new tabs to Empty Page (avoid Start Page)"
    "HomePage|-string|about:blank|Set HomePage to about:blank"
    "ShowHighlightsInStartPage|-bool|false|Disable Shared with You on Start Page"
    "ShowReadingListInStartPage|-bool|false|Disable Reading List on Start Page"
    "ShowFrequentlyVisitedSites|-bool|false|Disable Frequently Visited on Start Page"
    "HideStartPageFrecentsEmptyItemView|-bool|true|Hide Frequently Visited empty view"
    "ShowBackgroundImageInStartPage|-bool|false|Disable Start Page background wallpaper"
    "AutoOpenSafeDownloads|-bool|false|Disable auto-opening downloaded files"
    "CanPromptForPushNotifications|-bool|false|Block website push notification prompts"
    "WebKitJavaScriptCanOpenWindowsAutomatically|-bool|false|Block JS-initiated pop-up windows"
    "SendDoNotTrackHTTPHeader|-bool|true|Send Do Not Track header"
    "HistoryAgeInDaysLimit|-int|${HISTORY_DAYS}|Trim Safari history after ${HISTORY_DAYS} days"
  )
}

# ==============================================================================
# Helpers
# ==============================================================================

usage() {
  cat <<EOF
${C_BOLD}${SCRIPT_NAME}${C_RESET} v${SCRIPT_VERSION} — Safari Resource & Privacy Optimizer (Ventura / A1708)

${C_BOLD}USAGE:${C_RESET}
  ./${SCRIPT_NAME} [ACTION] [OPTIONS]

${C_BOLD}ACTIONS:${C_RESET}
  --dry-run            Preview all changes without modifying Safari (default)
  --apply              Snapshot Safari prefs and apply optimizations
  --revert             Restore Safari prefs from pre-change snapshot
  --status             Show current Safari optimization & blocker status

${C_BOLD}OPTIONS:${C_RESET}
  --install-blocker    Install AdGuard for Safari via mas (Mac App Store CLI)
  --history-days <N>   Set HistoryAgeInDaysLimit in days (default: 14)
  -y, --yes            Skip interactive confirmation prompts
  -h, --help           Show this help message

${C_BOLD}EXAMPLES:${C_RESET}
  ./${SCRIPT_NAME} --status
  ./${SCRIPT_NAME} --dry-run
  ./${SCRIPT_NAME} --apply
  ./${SCRIPT_NAME} --apply --install-blocker
  ./${SCRIPT_NAME} --revert
EOF
}

section() {
  echo ""
  echo "${C_BOLD}${C_BLUE}==> $1${C_RESET}"
}

log_ok() {
  CNT_OK=$((CNT_OK + 1))
  echo "  ${C_GREEN}[OK]${C_RESET}      $1"
}

log_dry() {
  echo "  ${C_CYAN}[DRY-RUN]${C_RESET} $1"
}

log_skip() {
  CNT_SKIP=$((CNT_SKIP + 1))
  echo "  ${C_DIM}[SKIP]${C_RESET}    $1"
}

log_blocked() {
  CNT_BLOCKED=$((CNT_BLOCKED + 1))
  echo "  ${C_YELLOW}[BLOCKED]${C_RESET} $1"
}

log_warn() {
  CNT_WARN=$((CNT_WARN + 1))
  echo "  ${C_YELLOW}[WARN]${C_RESET}    $1"
}

is_dry_run() {
  [[ "$ACTION" == "dry-run" ]]
}

run_as_user() {
  if [[ "$(id -un)" == "$TARGET_USER" ]]; then
    "$@"
  else
    sudo -u "$TARGET_USER" "$@"
  fi
}

find_bin() {
  local name="$1"
  if command -v "$name" >/dev/null 2>&1; then
    command -v "$name"
    return 0
  fi
  if [[ -x "/opt/local/bin/$name" ]]; then
    echo "/opt/local/bin/$name"
    return 0
  fi
  return 1
}

safari_is_running() {
  pgrep -u "$TARGET_UID" -x "Safari" >/dev/null 2>&1
}

quit_safari_if_running() {
  if ! safari_is_running; then
    return 0
  fi

  if is_dry_run; then
    log_dry "Quit running Safari cleanly before modifying container preferences"
    return 0
  fi

  if run_as_user osascript -e 'tell application "Safari" to quit' >/dev/null 2>&1; then
    local waited=0
    while safari_is_running && [[ $waited -lt 10 ]]; do
      sleep 0.5
      waited=$((waited + 1))
    done
  fi

  if safari_is_running; then
    log_warn "Safari is still running; preferences may be overwritten when Safari exits."
  else
    log_ok "Quit Safari cleanly"
  fi
}

refresh_cfprefsd() {
  if is_dry_run; then
    log_dry "Refresh user cfprefsd cache"
    return 0
  fi
  run_as_user killall cfprefsd >/dev/null 2>&1 || true
}

set_safari_default() {
  local key="$1"
  local type="$2"
  local val="$3"
  local desc="$4"

  if is_dry_run; then
    log_dry "defaults write \"$SAFARI_PLIST\" \"$key\" $type $val  # $desc"
    return 0
  fi

  local err
  if err="$(run_as_user defaults write "$SAFARI_PLIST" "$key" "$type" "$val" 2>&1)"; then
    log_ok "$desc"
  else
    TCC_SAFARI_BLOCKED=true
    log_blocked "$desc (${err%%$'\n'*})"
  fi
}

del_safari_default() {
  local key="$1"
  local desc="$2"

  if is_dry_run; then
    log_dry "defaults delete \"$SAFARI_PLIST\" \"$key\""
    return 0
  fi

  if run_as_user defaults read "$SAFARI_PLIST" "$key" >/dev/null 2>&1; then
    if run_as_user defaults delete "$SAFARI_PLIST" "$key" >/dev/null 2>&1; then
      log_ok "$desc"
    else
      TCC_SAFARI_BLOCKED=true
      log_blocked "$desc"
    fi
  else
    log_skip "$desc (already unset)"
  fi
}

# ==============================================================================
# Environment & Backup
# ==============================================================================

check_environment() {
  section "Environment Check"

  local os_ver hw_model
  os_ver="$(sw_vers -productVersion 2>/dev/null || echo 'unknown')"
  hw_model="$(sysctl -n hw.model 2>/dev/null || echo 'unknown')"
  echo "  Host:          ${hw_model} | macOS ${os_ver} | User: ${TARGET_USER} (uid=${TARGET_UID})"

  if [[ ! -d "$SAFARI_CONTAINER" ]]; then
    log_warn "Safari container does not exist yet ($SAFARI_CONTAINER). Launch Safari once first if writes fail."
  fi

  if [[ -f "$SAFARI_PLIST" ]]; then
    echo "  Safari plist:  $SAFARI_PLIST (present)"
  else
    echo "  Safari plist:  $SAFARI_PLIST (not yet created)"
  fi

  local port_bin mas_bin
  port_bin="$(find_bin port || true)"
  mas_bin="$(find_bin mas || true)"
  echo "  MacPorts:      ${port_bin:-not found (/opt/local/bin/port)}"
  echo "  mas CLI:       ${mas_bin:-not installed}"
}

backup_state() {
  local ts backup_dir
  ts="$(date +%Y%m%d-%H%M%S)"
  backup_dir="${STATE_DIR}/backup-${ts}"

  if is_dry_run; then
    log_dry "Create Safari backup snapshot in ${backup_dir}"
    return 0
  fi

  run_as_user mkdir -p "$backup_dir"
  if [[ -f "$SAFARI_PLIST" ]]; then
    if run_as_user cp "$SAFARI_PLIST" "${backup_dir}/com.apple.Safari.plist" 2>/dev/null; then
      if [[ ! -f "$ORIG_PLIST_BACKUP" ]]; then
        run_as_user cp "$SAFARI_PLIST" "$ORIG_PLIST_BACKUP" 2>/dev/null || true
      fi
      run_as_user defaults read "$SAFARI_PLIST" > "${backup_dir}/defaults-safari.txt" 2>&1 || true
      log_ok "Saved Safari plist snapshot to ${backup_dir}"
    else
      TCC_SAFARI_BLOCKED=true
      log_blocked "Could not copy Safari plist (Terminal may need Full Disk Access)"
    fi
  else
    log_skip "No existing Safari plist to snapshot"
  fi
}

# ==============================================================================
# Status
# ==============================================================================

do_status() {
  check_environment

  section "Safari Optimization Keys"
  if [[ ! -f "$SAFARI_PLIST" ]]; then
    echo "  (Safari plist not found)"
  else
    local entry key type val desc cur
    for entry in "${SAFARI_PREFS[@]}"; do
      IFS='|' read -r key type val desc <<< "$entry"
      cur="$(run_as_user defaults read "$SAFARI_PLIST" "$key" 2>/dev/null || echo "<unset>")"
      printf "  %-42s current=%-12s target=%s\n" "$key" "$cur" "$val"
    done
  fi

  section "Content Blockers & 1Password"
  local blocker_found=false
  local app
  for app in "/Applications/AdGuard for Safari.app" "/Applications/Wipr.app" "/Applications/1Blocker.app"; do
    if [[ -d "$app" ]]; then
      echo "  [INSTALLED] $app"
      blocker_found=true
    fi
  done
  if ! $blocker_found; then
    echo "  [NONE] No common native Safari Content Blocker found in /Applications"
  fi

  if [[ -d "/Applications/1Password.app" ]]; then
    echo "  [INSTALLED] /Applications/1Password.app"
  else
    echo "  [MISSING]   /Applications/1Password.app not found"
  fi
}

# ==============================================================================
# Apply & Blocker Install
# ==============================================================================

install_adguard_blocker() {
  section "Native Content Blocker (AdGuard for Safari)"

  if [[ -d "/Applications/AdGuard for Safari.app" ]]; then
    log_skip "AdGuard for Safari is already installed"
    return 0
  fi

  local mas_bin port_bin
  mas_bin="$(find_bin mas || true)"
  port_bin="$(find_bin port || true)"

  if is_dry_run; then
    if [[ -n "$mas_bin" ]]; then
      log_dry "$mas_bin install $ADGUARD_MAS_ID  # AdGuard for Safari"
    else
      log_dry "mas CLI not found; would prompt to install mas via MacPorts (sudo port install mas) then run: mas install $ADGUARD_MAS_ID"
    fi
    return 0
  fi

  if [[ -z "$mas_bin" ]]; then
    if [[ -n "$port_bin" ]]; then
      log_warn "mas CLI not found. Install it via MacPorts first: sudo $port_bin install mas"
    else
      log_warn "mas CLI and MacPorts not found. Install AdGuard for Safari from the Mac App Store (ID: $ADGUARD_MAS_ID)."
    fi
    return 0
  fi

  if run_as_user "$mas_bin" install "$ADGUARD_MAS_ID"; then
    log_ok "Installed AdGuard for Safari (Mac App Store ID: $ADGUARD_MAS_ID)"
  else
    log_warn "mas install failed (ensure you are signed into the Mac App Store)"
  fi
}

do_apply() {
  check_environment

  if ! is_dry_run && ! $ASSUME_YES; then
    echo ""
    echo "${C_BOLD}About to optimize Safari preferences for resource savings & 1Password.${C_RESET}"
    echo "Backups will be saved to: ${STATE_DIR}"
    read -r -p "Continue? [y/N] " reply
    if [[ ! "$reply" =~ ^[Yy]$ ]]; then
      echo "Aborted."
      exit 0
    fi
  fi

  quit_safari_if_running
  backup_state

  section "Applying Safari Resource, Privacy & 1Password Preferences"
  local entry key type val desc
  for entry in "${SAFARI_PREFS[@]}"; do
    IFS='|' read -r key type val desc <<< "$entry"
    set_safari_default "$key" "$type" "$val" "$desc"
  done

  refresh_cfprefsd

  if $INSTALL_BLOCKER; then
    install_adguard_blocker
  fi
}

# ==============================================================================
# Revert
# ==============================================================================

do_revert() {
  check_environment

  if ! is_dry_run && ! $ASSUME_YES; then
    echo ""
    echo "${C_BOLD}About to revert Safari preferences.${C_RESET}"
    read -r -p "Continue? [y/N] " reply
    if [[ ! "$reply" =~ ^[Yy]$ ]]; then
      echo "Aborted."
      exit 0
    fi
  fi

  quit_safari_if_running

  section "Reverting Safari Preferences"
  if [[ -f "$ORIG_PLIST_BACKUP" ]]; then
    if is_dry_run; then
      log_dry "Restore $ORIG_PLIST_BACKUP -> $SAFARI_PLIST"
    else
      if run_as_user cp "$ORIG_PLIST_BACKUP" "$SAFARI_PLIST" 2>/dev/null; then
        log_ok "Restored original Safari plist from $ORIG_PLIST_BACKUP"
      else
        TCC_SAFARI_BLOCKED=true
        log_blocked "Failed to restore $SAFARI_PLIST (Terminal may need Full Disk Access)"
      fi
    fi
  else
    local entry key type val desc
    for entry in "${SAFARI_PREFS[@]}"; do
      IFS='|' read -r key type val desc <<< "$entry"
      del_safari_default "$key" "Reset $key"
    done
  fi

  refresh_cfprefsd
}

# ==============================================================================
# Summary & Manual Checklist
# ==============================================================================

print_summary() {
  section "Summary"
  if is_dry_run; then
    echo "  Mode: ${C_CYAN}DRY-RUN${C_RESET} (no changes made). Re-run with ${C_BOLD}--apply${C_RESET} to apply."
  else
    echo "  Applied/OK: ${C_GREEN}${CNT_OK}${C_RESET} | Skipped: ${CNT_SKIP} | Blocked: ${C_YELLOW}${CNT_BLOCKED}${C_RESET} | Warnings: ${C_YELLOW}${CNT_WARN}${C_RESET}"
  fi

  if $TCC_SAFARI_BLOCKED; then
    echo ""
    echo "  ${C_YELLOW}TCC / Full Disk Access Note:${C_RESET}"
    echo "  macOS blocked modifying Safari's sandboxed container plist."
    echo "  Grant Full Disk Access to your terminal app:"
    echo "    System Settings -> Privacy & Security -> Full Disk Access"
    echo "  Then re-run: ./${SCRIPT_NAME} --apply"
  fi

  echo ""
  echo "  ${C_BOLD}One-Time Manual Steps (cannot be scripted due to macOS security):${C_RESET}"
  echo "  1. Safari -> Settings -> Extensions:"
  echo "     Enable ${C_BOLD}1Password for Safari${C_RESET} and your ${C_BOLD}Ad Blocker${C_RESET} extensions."
  echo "  2. System Settings -> Passwords -> Password Options:"
  echo "     Uncheck ${C_BOLD}iCloud Keychain${C_RESET} and enable ${C_BOLD}1Password${C_RESET}."
  echo "  3. Safari -> Settings -> Websites -> Auto-Play:"
  echo "     Set 'When visiting other websites' to ${C_BOLD}Never Auto-Play${C_RESET}."
}

# ==============================================================================
# Argument Parsing
# ==============================================================================

while [[ $# -gt 0 ]]; do
  case "$1" in
    --dry-run)
      ACTION="dry-run"
      shift
      ;;
    --apply)
      ACTION="apply"
      shift
      ;;
    --revert)
      ACTION="revert"
      shift
      ;;
    --status)
      ACTION="status"
      shift
      ;;
    --install-blocker)
      INSTALL_BLOCKER=true
      shift
      ;;
    --history-days)
      if [[ $# -lt 2 || ! "$2" =~ ^[0-9]+$ ]]; then
        echo "Error: --history-days requires a positive integer." >&2
        exit 1
      fi
      HISTORY_DAYS="$2"
      shift 2
      ;;
    -y|--yes)
      ASSUME_YES=true
      shift
      ;;
    -h|--help)
      usage
      exit 0
      ;;
    *)
      echo "Unknown option: $1" >&2
      usage
      exit 1
      ;;
  esac
done

ACTION="${ACTION:-dry-run}"
build_safari_prefs

case "$ACTION" in
  status)
    do_status
    ;;
  dry-run|apply)
    do_apply
    print_summary
    ;;
  revert)
    do_revert
    print_summary
    ;;
esac

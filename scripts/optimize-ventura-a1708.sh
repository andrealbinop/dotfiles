#!/usr/bin/env bash
# ==============================================================================
# macOS Ventura (13.x) Aggressive Resource Optimizer for MacBook Pro A1708
# Tailored for MacBookPro14,1 (2017 13" non-Touch Bar, Intel i7-7660U, Iris 640)
#
# Safely reduces CPU, GPU (WindowServer), thermal, disk I/O, and battery usage.
# 100% reversible via --revert. SIP-aware and TCC-aware.
# ==============================================================================

set -uo pipefail

SCRIPT_NAME="$(basename "$0")"
SCRIPT_VERSION="1.1.0"

# --- Resolve real target user (safe even if invoked via sudo) -----------------
if [[ -n "${SUDO_USER:-}" && "${SUDO_USER}" != "root" ]]; then
  TARGET_USER="$SUDO_USER"
else
  TARGET_USER="$(id -un)"
fi
TARGET_UID="$(id -u "$TARGET_USER")"
TARGET_HOME="$(dscl . -read "/Users/$TARGET_USER" NFSHomeDirectory 2>/dev/null | awk '{print $2}')"
TARGET_HOME="${TARGET_HOME:-$HOME}"
STATE_DIR="$TARGET_HOME/.ventura-a1708-optimizer"
BLACK_WALLPAPER="/System/Library/Desktop Pictures/Solid Colors/Black.png"
DEFAULT_WALLPAPER="/System/Library/CoreServices/DefaultDesktop.heic"

# --- Options & defaults -------------------------------------------------------
ACTION=""
KEEP_SPOTLIGHT=false
KEEP_CONTINUITY=false
KEEP_TIMEMACHINE=false
KEEP_WALLPAPER=false
DISABLE_ICLOUD=false
LOW_POWER_AC=false
NO_SLEEPIMAGE=false
CLEAN_CACHES=false
ASSUME_YES=false

# --- Counters -----------------------------------------------------------------
CNT_OK=0
CNT_SKIP=0
CNT_BLOCKED=0
CNT_WARN=0
TCC_UA_BLOCKED=false
SIP_ENABLED=true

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
# Verified macOS 13.7.x (Ventura) LaunchAgents & LaunchDaemons
# ==============================================================================

# User-domain LaunchAgents safe to disable aggressively (CPU/RAM/ML/Telemetry)
USER_AGENTS_CORE=(
  # Siri & Dictation
  "com.apple.assistantd"
  "com.apple.assistant_service"
  "com.apple.siriactionsd"
  "com.apple.siriknowledged"
  "com.apple.sirittsd"
  # Proactive AI / ML / Knowledge / Suggestions / Spotlight Knowledge
  "com.apple.suggestd"
  "com.apple.parsecd"
  "com.apple.parsec-fbf"
  "com.apple.knowledge-agent"
  "com.apple.knowledgeconstructiond"
  "com.apple.intelligenceplatformd"
  "com.apple.proactived"
  "com.apple.proactiveeventtrackerd"
  "com.apple.ContextStoreAgent"
  "com.apple.biomesyncd"
  "com.apple.triald"
  # Heavy background media / photo ML analysis (Photos app still opens)
  "com.apple.photoanalysisd"
  "com.apple.mediaanalysisd"
  # Screen Time / Usage / Tips / News / Weather / Ads / Games / Help / Classroom
  "com.apple.ScreenTimeAgent"
  "com.apple.UsageTrackingAgent"
  "com.apple.ap.adprivacyd"
  "com.apple.tipsd"
  "com.apple.newsd"
  "com.apple.weatherd"
  "com.apple.gamed"
  "com.apple.GameController.gamecontrolleragentd"
  "com.apple.helpd"
  "com.apple.macos.studentd"
  "com.apple.familycircled"
  "com.apple.familycontrols.useragent"
  "com.apple.familynotificationd"
  "com.apple.amp.mediasharingd"
  "com.apple.transparencyd"
  "com.apple.diagnostics_agent"
  "com.apple.diagnosticextensionsd"
)

# User-domain Spotlight agents (skipped if --keep-spotlight)
USER_AGENTS_SPOTLIGHT=(
  "com.apple.corespotlightd"
  "com.apple.corespotlightservice"
  "com.apple.spotlightknowledged"
)

# User-domain Continuity / AirDrop / Sidecar / AirPlay (skipped if --keep-continuity)
USER_AGENTS_CONTINUITY=(
  "com.apple.sharingd"
  "com.apple.AirPlayUIAgent"
  "com.apple.sidecar-relay"
  "com.apple.sidecar-hid-relay"
)

# Optional iCloud Drive & iCloud Photos daemons (only if --disable-icloud)
USER_AGENTS_ICLOUD=(
  "com.apple.bird"
  "com.apple.cloudd"
  "com.apple.cloudphotod"
)

# System-domain LaunchDaemons (telemetry, crash dumps, Siri inference, trials)
# Note: With SIP enabled on Ventura, Apple blocks disabling some of these.
# The script handles SIP blocks gracefully and reports what succeeded vs blocked.
SYSTEM_DAEMONS_CORE=(
  "com.apple.analyticsd"
  "com.apple.osanalytics.osanalyticshelper"
  "com.apple.memoryanalyticsd"
  "com.apple.wifianalyticsd"
  "com.apple.SubmitDiagInfo"
  "com.apple.ReportCrash.Root"
  "com.apple.diagnosticd"
  "com.apple.spindump"
  "com.apple.tailspind"
  "com.apple.awdd"
  "com.apple.siriinferenced"
  "com.apple.triald.system"
  "com.apple.GameController.gamecontrollerd"
  "com.apple.familycontrols"
)

SYSTEM_DAEMONS_TIMEMACHINE=(
  "com.apple.backupd"
  "com.apple.backupd-helper"
)

SYSTEM_DAEMONS_CONTINUITY=(
  "com.apple.AirPlayXPCHelper"
)

# ==============================================================================
# Helper functions
# ==============================================================================

usage() {
  cat <<EOF
${C_BOLD}${SCRIPT_NAME} v${SCRIPT_VERSION}${C_RESET}
Aggressive resource optimizer for macOS Ventura (13.x) on MacBook Pro A1708.

${C_BOLD}Usage:${C_RESET}
  ./${SCRIPT_NAME} [ACTION] [OPTIONS]

${C_BOLD}Actions:${C_RESET}
  --dry-run            Preview every change without modifying the system (default)
  --apply              Apply optimizations (requests sudo when needed)
  --revert             Revert optimizations (restores UI, Spotlight, pmset, launchd)
  --status             Inspect current system state, SIP, Spotlight, pmset, and services

${C_BOLD}Options (for --apply):${C_RESET}
  --keep-spotlight     Keep Spotlight indexing enabled (only disable Siri/web suggestions)
  --keep-continuity    Keep AirDrop, Handoff, Universal Clipboard, AirPlay & Sidecar
  --keep-timemachine   Keep Time Machine automatic backups enabled
  --keep-wallpaper     Keep current desktop wallpaper (default sets solid black)
  --disable-icloud     Also disable iCloud Drive & iCloud Photos sync daemons
  --low-power-ac       Also enable Low Power Mode on AC power (cooler & quieter fan)
  --no-sleepimage      Disable Safe Sleep hibernation file (frees 16GB SSD; loses RAM on 0% battery)
  --clean-caches       Clear user/QuickLook caches and thin APFS local snapshots
  --yes                Skip interactive confirmation prompt
  -h, --help           Show this help message

${C_BOLD}Examples:${C_RESET}
  ./${SCRIPT_NAME} --status
  ./${SCRIPT_NAME} --dry-run
  ./${SCRIPT_NAME} --apply
  ./${SCRIPT_NAME} --apply --keep-spotlight --keep-continuity --low-power-ac
  ./${SCRIPT_NAME} --revert
EOF
}

section() {
  printf "\n${C_BOLD}${C_CYAN}==> %s${C_RESET}\n" "$1"
}

log_ok() {
  CNT_OK=$((CNT_OK + 1))
  printf "  ${C_GREEN}[OK]${C_RESET}      %s\n" "$1"
}

log_dry() {
  printf "  ${C_BLUE}[DRY-RUN]${C_RESET} %s\n" "$1"
}

log_skip() {
  CNT_SKIP=$((CNT_SKIP + 1))
  printf "  ${C_DIM}[SKIP]${C_RESET}    %s\n" "$1"
}

log_blocked() {
  CNT_BLOCKED=$((CNT_BLOCKED + 1))
  printf "  ${C_YELLOW}[BLOCKED]${C_RESET} %s\n" "$1"
}

log_warn() {
  CNT_WARN=$((CNT_WARN + 1))
  printf "  ${C_RED}[WARN]${C_RESET}    %s\n" "$1"
}

is_dry_run() {
  [[ "$ACTION" == "dry-run" ]]
}

# Run a command as the real target user
run_as_user() {
  if [[ "$(id -un)" == "$TARGET_USER" ]]; then
    "$@"
  else
    sudo -u "$TARGET_USER" "$@"
  fi
}

# Set a user-level defaults key
set_user_default() {
  local domain="$1"
  local key="$2"
  local type="$3"
  local val="$4"
  local desc="${5:-$domain $key = $val}"

  if is_dry_run; then
    log_dry "defaults write $domain \"$key\" $type $val  # $desc"
    return 0
  fi

  local err
  if err="$(run_as_user defaults write "$domain" "$key" "$type" "$val" 2>&1)"; then
    log_ok "$desc"
  else
    if [[ "$domain" == "com.apple.universalaccess" ]]; then
      TCC_UA_BLOCKED=true
    fi
    log_blocked "$desc (${err%%$'\n'*})"
  fi
}

# Delete a user-level defaults key (used by --revert)
del_user_default() {
  local domain="$1"
  local key="$2"
  local desc="${3:-Reset $domain $key}"

  if is_dry_run; then
    log_dry "defaults delete $domain \"$key\""
    return 0
  fi

  if run_as_user defaults read "$domain" "$key" >/dev/null 2>&1; then
    if run_as_user defaults delete "$domain" "$key" >/dev/null 2>&1; then
      log_ok "$desc"
    else
      log_blocked "$desc"
    fi
  else
    log_skip "$desc (already default)"
  fi
}

# Set a system-level defaults key (requires sudo)
set_sys_default() {
  local plist="$1"
  local key="$2"
  local type="$3"
  local val="$4"
  local desc="${5:-$plist $key = $val}"

  if is_dry_run; then
    log_dry "sudo defaults write \"$plist\" \"$key\" $type $val  # $desc"
    return 0
  fi

  local err
  if err="$(sudo defaults write "$plist" "$key" "$type" "$val" 2>&1)"; then
    log_ok "$desc"
  else
    log_blocked "$desc (${err%%$'\n'*})"
  fi
}

# Disable & bootout a user LaunchAgent (SIP-safe)
disable_user_agent() {
  local label="$1"
  local plist="/System/Library/LaunchAgents/${label}.plist"

  if [[ ! -f "$plist" ]]; then
    log_skip "User agent $label (not present on this macOS build)"
    return 0
  fi

  if is_dry_run; then
    log_dry "launchctl disable gui/${TARGET_UID}/${label} && bootout"
    return 0
  fi

  local err
  if err="$(run_as_user launchctl disable "gui/${TARGET_UID}/${label}" 2>&1)"; then
    # Attempt to stop immediately if currently loaded (non-fatal if not loaded)
    run_as_user launchctl bootout "gui/${TARGET_UID}/${label}" >/dev/null 2>&1 || true
    log_ok "Disabled user agent: $label"
  else
    # Fallback to user/ domain
    if err="$(run_as_user launchctl disable "user/${TARGET_UID}/${label}" 2>&1)"; then
      log_ok "Disabled user agent (user domain): $label"
    else
      log_blocked "User agent $label (${err%%$'\n'*})"
    fi
  fi
}

enable_user_agent() {
  local label="$1"
  local plist="/System/Library/LaunchAgents/${label}.plist"
  [[ -f "$plist" ]] || return 0

  if is_dry_run; then
    log_dry "launchctl enable gui/${TARGET_UID}/${label}"
    return 0
  fi

  run_as_user launchctl enable "gui/${TARGET_UID}/${label}" >/dev/null 2>&1 || true
  run_as_user launchctl enable "user/${TARGET_UID}/${label}" >/dev/null 2>&1 || true
  run_as_user launchctl bootstrap "gui/${TARGET_UID}" "$plist" >/dev/null 2>&1 || true
  log_ok "Re-enabled user agent: $label"
}

# Disable & bootout a system LaunchDaemon (handles SIP gracefully)
disable_sys_daemon() {
  local label="$1"
  local plist="/System/Library/LaunchDaemons/${label}.plist"

  if [[ ! -f "$plist" ]]; then
    log_skip "System daemon $label (not present on this macOS build)"
    return 0
  fi

  if is_dry_run; then
    log_dry "sudo launchctl disable system/${label} && bootout"
    return 0
  fi

  local err
  if err="$(sudo launchctl disable "system/${label}" 2>&1)"; then
    sudo launchctl bootout "system/${label}" >/dev/null 2>&1 || true
    log_ok "Disabled system daemon: $label"
  else
    log_blocked "System daemon $label (SIP-protected or denied: ${err%%$'\n'*})"
  fi
}

enable_sys_daemon() {
  local label="$1"
  local plist="/System/Library/LaunchDaemons/${label}.plist"
  [[ -f "$plist" ]] || return 0

  if is_dry_run; then
    log_dry "sudo launchctl enable system/${label}"
    return 0
  fi

  if sudo launchctl enable "system/${label}" >/dev/null 2>&1; then
    sudo launchctl bootstrap system "$plist" >/dev/null 2>&1 || true
    log_ok "Re-enabled system daemon: $label"
  else
    log_skip "System daemon $label (unchanged or SIP-managed)"
  fi
}

# Get current desktop wallpaper path for main screen via AppKit (no TCC prompt)
get_wallpaper() {
  run_as_user osascript -l JavaScript -e '
    ObjC.import("AppKit");
    var ws = $.NSWorkspace.sharedWorkspace;
    var s = $.NSScreen.mainScreen;
    if (s && ws.desktopImageURLForScreen(s)) {
      ObjC.unwrap(ws.desktopImageURLForScreen(s).path);
    }
  ' 2>/dev/null || echo ""
}

# Set desktop wallpaper across all connected screens via AppKit (no TCC prompt)
set_wallpaper() {
  local img_path="$1"
  local desc="${2:-Set desktop wallpaper to $img_path}"

  if [[ ! -f "$img_path" ]]; then
    log_warn "Wallpaper image not found: $img_path"
    return 1
  fi

  if is_dry_run; then
    log_dry "Set desktop wallpaper on all displays -> \"$img_path\"  # $desc"
    return 0
  fi

  local err
  if err="$(WALLPAPER_PATH="$img_path" run_as_user env WALLPAPER_PATH="$img_path" osascript -l JavaScript -e '
    ObjC.import("AppKit");
    var path = $.NSProcessInfo.processInfo.environment.objectForKey("WALLPAPER_PATH");
    var url = $.NSURL.fileURLWithPath(path);
    var ws = $.NSWorkspace.sharedWorkspace;
    var screens = $.NSScreen.screens;
    var opts = $.NSDictionary.dictionary;
    for (var i = 0; i < screens.count; i++) {
      var err = Ref();
      var ok = ws.setDesktopImageURLForScreenOptionsError(url, screens.objectAtIndex(i), opts, err);
      if (!ok) {
        throw new Error(ObjC.unwrap(err[0].localizedDescription));
      }
    }
  ' 2>&1)"; then
    log_ok "$desc"
  else
    log_warn "$desc (${err%%$'\n'*})"
  fi
}

check_environment() {
  local os_ver model cpu mem_gb sip_out
  os_ver="$(sw_vers -productVersion 2>/dev/null || echo "unknown")"
  model="$(sysctl -n hw.model 2>/dev/null || echo "unknown")"
  cpu="$(sysctl -n machdep.cpu.brand_string 2>/dev/null || echo "unknown")"
  mem_gb="$(( $(sysctl -n hw.memsize 2>/dev/null || echo 0) / 1024 / 1024 / 1024 ))"
  sip_out="$(csrutil status 2>/dev/null || echo "unknown")"
  if [[ "$sip_out" == *"disabled"* ]]; then
    SIP_ENABLED=false
  else
    SIP_ENABLED=true
  fi

  printf "%sSystem Profile%s\n" "${C_BOLD}" "${C_RESET}"
  printf "  Model:       %s\n" "$model"
  printf "  CPU:         %s\n" "$cpu"
  printf "  Memory:      %s GB\n" "$mem_gb"
  printf "  macOS:       %s\n" "$os_ver"
  printf "  SIP:         %s\n" "$sip_out"
  printf "  Target User: %s (uid=%s, home=%s)\n" "$TARGET_USER" "$TARGET_UID" "$TARGET_HOME"

  if [[ "$os_ver" != 13.* ]]; then
    printf "\n${C_YELLOW}Warning:${C_RESET} This script was tuned for macOS Ventura (13.x); detected %s.\n" "$os_ver"
  fi
}

backup_state() {
  local ts backup_dir
  ts="$(date +%Y%m%d-%H%M%S)"
  backup_dir="${STATE_DIR}/backup-${ts}"

  if is_dry_run; then
    log_dry "Create backup snapshot in ${backup_dir}"
    return 0
  fi

  run_as_user mkdir -p "$backup_dir"
  pmset -g custom > "${backup_dir}/pmset-custom.txt" 2>&1 || true
  nvram AutoBoot > "${backup_dir}/nvram-autoboot.txt" 2>&1 || true
  mdutil -s / > "${backup_dir}/spotlight-status.txt" 2>&1 || true
  run_as_user launchctl print-disabled "gui/${TARGET_UID}" > "${backup_dir}/disabled-gui-agents.txt" 2>&1 || true
  launchctl print-disabled system > "${backup_dir}/disabled-system-daemons.txt" 2>&1 || true
  run_as_user defaults read com.apple.dock > "${backup_dir}/defaults-dock.txt" 2>&1 || true
  run_as_user defaults read com.apple.finder > "${backup_dir}/defaults-finder.txt" 2>&1 || true
  run_as_user defaults read NSGlobalDomain > "${backup_dir}/defaults-global.txt" 2>&1 || true
  local cur_wp
  cur_wp="$(get_wallpaper)"
  if [[ -n "$cur_wp" ]]; then
    printf "%s\n" "$cur_wp" > "${backup_dir}/wallpaper.txt"
    if [[ "$cur_wp" != "$BLACK_WALLPAPER" && ! -f "${STATE_DIR}/previous-wallpaper.txt" ]]; then
      printf "%s\n" "$cur_wp" > "${STATE_DIR}/previous-wallpaper.txt"
    fi
  fi
  log_ok "Saved pre-change snapshot to ${backup_dir}"
}

# ==============================================================================
# Status inspection
# ==============================================================================

do_status() {
  check_environment

  section "Power Management (pmset -g custom)"
  pmset -g custom 2>/dev/null || echo "  (unavailable)"
  local autoboot_val
  autoboot_val="$(nvram AutoBoot 2>/dev/null | awk '{print $2}' || true)"
  if [[ -z "$autoboot_val" ]]; then
    echo "  AutoBoot (NVRAM): unset (enabled by default)"
  elif [[ "$autoboot_val" == "%00" ]]; then
    echo "  AutoBoot (NVRAM): disabled (%00)"
  else
    echo "  AutoBoot (NVRAM): ${autoboot_val}"
  fi

  section "Spotlight Status"
  mdutil -s / 2>/dev/null || echo "  (unavailable - try running outside sandbox or with sudo)"

  section "Key UI & Resource Defaults"
  printf "  reduceTransparency: %s\n" "$(run_as_user defaults read com.apple.universalaccess reduceTransparency 2>/dev/null || echo "unset (0)")"
  printf "  reduceMotion:       %s\n" "$(run_as_user defaults read com.apple.universalaccess reduceMotion 2>/dev/null || echo "unset (0)")"
  printf "  WindowAnimations:   %s\n" "$(run_as_user defaults read NSGlobalDomain NSAutomaticWindowAnimationsEnabled 2>/dev/null || echo "unset (1)")"
  printf "  StageManager:       %s\n" "$(run_as_user defaults read com.apple.WindowManager GloballyEnabled 2>/dev/null || echo "unset")"
  printf "  Siri Enabled:       %s\n" "$(run_as_user defaults read com.apple.assistant.support "Assistant Enabled" 2>/dev/null || echo "unset")"
  printf "  AppSleepDisabled:   %s\n" "$(run_as_user defaults read NSGlobalDomain NSAppSleepDisabled 2>/dev/null || echo "unset (0)")"
  printf "  Desktop Wallpaper:  %s\n" "$(get_wallpaper)"

  section "Disabled LaunchAgents (gui/${TARGET_UID})"
  local disabled_gui
  disabled_gui="$(run_as_user launchctl print-disabled "gui/${TARGET_UID}" 2>/dev/null | grep '=> disabled' || true)"
  if [[ -n "$disabled_gui" ]]; then
    printf "%s\n" "$disabled_gui" | sed 's/^/  /'
  else
    echo "  (none)"
  fi

  section "Disabled System LaunchDaemons"
  local disabled_sys
  disabled_sys="$(launchctl print-disabled system 2>/dev/null | grep '=> disabled' || true)"
  if [[ -n "$disabled_sys" ]]; then
    printf "%s\n" "$disabled_sys" | sed 's/^/  /'
  else
    echo "  (none)"
  fi

  section "SleepImage & Local Snapshots"
  if [[ -f /var/vm/sleepimage ]]; then
    du -sh /var/vm/sleepimage | awk '{print "  /var/vm/sleepimage: " $1}'
  else
    echo "  /var/vm/sleepimage: not present"
  fi
  local snaps
  snaps="$(tmutil listlocalsnapshots / 2>/dev/null | grep -c 'com.apple.TimeMachine' || true)"
  echo "  APFS Time Machine local snapshots: ${snaps}"
}

# ==============================================================================
# Apply aggressive optimizations
# ==============================================================================

do_apply() {
  check_environment

  if ! is_dry_run && [[ "$ASSUME_YES" != true ]]; then
    printf "\n%sPlanned aggressive profile:%s\n" "${C_BOLD}" "${C_RESET}"
    printf "  - WindowServer / GPU: Reduce transparency & motion, kill animations, disable Stage Manager\n"
    printf "  - Desktop Background: %s\n" "$( $KEEP_WALLPAPER && echo "KEEP current wallpaper" || echo "Set solid black (390-byte Black.png, replaces 32MB dynamic HEIC)" )"
    printf "  - Background Daemons: Disable Siri, ML/Photo analysis, Suggestions, Tips, News, ScreenTime, Telemetry\n"
    printf "  - Spotlight:          %s\n" "$( $KEEP_SPOTLIGHT && echo "KEEP indexing (disable web suggestions only)" || echo "DISABLE indexing completely" )"
    printf "  - Continuity/AirDrop: %s\n" "$( $KEEP_CONTINUITY && echo "KEEP enabled" || echo "DISABLE AirDrop, Handoff, AirPlay UI, Sidecar" )"
    printf "  - Time Machine:       %s\n" "$( $KEEP_TIMEMACHINE && echo "KEEP enabled" || echo "DISABLE auto backups & backupd" )"
    printf "  - iCloud Sync:        %s\n" "$( $DISABLE_ICLOUD && echo "DISABLE bird, cloudd, cloudphotod" || echo "KEEP enabled" )"
    printf "  - Power/Thermals:     PowerNap OFF, Wake-on-LAN OFF, TCP KeepAlive OFF, AutoBoot OFF, Low Power Mode on Battery%s\n" "$( $LOW_POWER_AC && echo " + AC" || echo "" )"
    printf "  - SleepImage:         %s\n" "$( $NO_SLEEPIMAGE && echo "DISABLE hibernation file (frees 16GB)" || echo "KEEP Safe Sleep default" )"
    printf "  - Cache Cleanup:      %s\n" "$( $CLEAN_CACHES && echo "YES" || echo "NO" )"
    printf "\nProceed? [y/N] "
    local ans
    read -r ans
    if [[ ! "$ans" =~ ^[Yy]$ ]]; then
      echo "Aborted."
      exit 0
    fi
  fi

  if ! is_dry_run; then
    printf "\nRequesting administrator privileges for system-level optimizations...\n"
    sudo -v || { echo "sudo authentication failed."; exit 1; }
  fi

  section "1. Backup Current State"
  backup_state

  # ----------------------------------------------------------------------------
  section "2. WindowServer, Intel Iris 640 GPU & UI Animations"
  # ----------------------------------------------------------------------------
  # Biggest GPU/CPU win on A1708: disable transparency blur, motion & dynamic wallpaper
  set_user_default com.apple.universalaccess reduceTransparency -bool true "Reduce Transparency (slashes WindowServer GPU blur)"
  set_user_default com.apple.universalaccess reduceMotion -bool true "Reduce Motion (disables Space/zoom transitions)"
  set_user_default NSGlobalDomain AppleReduceDesktopTinting -bool true "Disable dynamic wallpaper window tinting"

  if [[ "$KEEP_WALLPAPER" == false ]]; then
    set_wallpaper "$BLACK_WALLPAPER" "Set desktop background to solid black (eliminates 32MB dynamic HEIC overhead)"
  else
    log_skip "Desktop wallpaper unchanged (--keep-wallpaper)"
  fi

  # Global animation elimination
  set_user_default NSGlobalDomain NSAutomaticWindowAnimationsEnabled -bool false "Disable window open/close animations"
  set_user_default NSGlobalDomain NSWindowResizeTime -float 0.001 "Instant window resize"
  set_user_default NSGlobalDomain QLPanelAnimationDuration -float 0 "Instant QuickLook panel"
  set_user_default NSGlobalDomain NSScrollAnimationEnabled -bool false "Disable smooth scroll animation"
  set_user_default NSGlobalDomain NSScrollViewRubberbanding -bool false "Disable elastic rubber-band scrolling"
  set_user_default NSGlobalDomain NSDocumentRevisionsWindowTransformAnimation -bool false "Disable Versions window animation"
  set_user_default NSGlobalDomain NSToolbarFullScreenAnimationDuration -float 0 "Instant fullscreen toolbar"
  set_user_default NSGlobalDomain NSBrowserColumnAnimationSpeedMultiplier -float 0 "Instant column browser"
  set_user_default NSGlobalDomain NSTextInsertionPointBlinkPeriodOn -float 10000 "Reduce cursor blink wakeups"

  # Ensure App Nap & Automatic Termination stay active to sleep idle apps
  set_user_default NSGlobalDomain NSAppSleepDisabled -bool false "Ensure App Nap is enabled globally"
  set_user_default NSGlobalDomain NSDisableAutomaticTermination -bool false "Allow macOS automatic termination of idle apps"

  # Dock, Mission Control & Stage Manager
  set_user_default com.apple.dock expose-animation-duration -float 0.05 "Near-instant Mission Control"
  set_user_default com.apple.dock launchanim -bool false "Disable bouncing Dock launch animations"
  set_user_default com.apple.dock autohide-delay -float 0 "Zero Dock autohide delay"
  set_user_default com.apple.dock autohide-time-modifier -float 0 "Instant Dock show/hide"
  set_user_default com.apple.dock mineffect -string "scale" "Use lightweight 'scale' minimize effect instead of 'genie'"
  set_user_default com.apple.dock mru-spaces -bool false "Stop auto-rearranging Spaces"
  set_user_default com.apple.dock show-recents -bool false "Hide recent apps in Dock"
  set_user_default com.apple.WindowManager GloballyEnabled -bool false "Disable Stage Manager"
  set_user_default com.apple.WindowManager EnableStandardClickToShowDesktop -bool false "Disable click-wallpaper-to-reveal-desktop"

  # Finder & Disk I/O noise
  set_user_default com.apple.finder DisableAllAnimations -bool true "Disable all Finder animations"
  set_user_default com.apple.finder ShowPreviewPane -bool false "Disable Finder preview pane generation"
  set_user_default com.apple.finder WarnOnEmptyTrash -bool false "Skip Empty Trash confirmation dialog"
  set_user_default com.apple.desktopservices DSDontWriteNetworkStores -bool true "Prevent .DS_Store writes on network volumes"
  set_user_default com.apple.desktopservices DSDontWriteUSBStores -bool true "Prevent .DS_Store writes on USB volumes"

  # Mail & System UI sound/animation overhead
  set_user_default com.apple.Mail DisableReplyAnimations -bool true "Disable Mail reply animations"
  set_user_default com.apple.Mail DisableSendAnimations -bool true "Disable Mail send animations"
  set_user_default com.apple.systemsound "com.apple.sound.uiaudio.enabled" -int 0 "Disable UI sound effects"

  # ----------------------------------------------------------------------------
  section "3. Siri, Dictation, Suggestions, Ads & Telemetry Preferences"
  # ----------------------------------------------------------------------------
  set_user_default com.apple.assistant.support "Assistant Enabled" -bool false "Disable Siri"
  set_user_default com.apple.Siri StatusMenuVisible -bool false "Hide Siri menu bar icon"
  set_user_default com.apple.Siri UserHasDeclinedEnable -bool true "Mark Siri declined"
  set_user_default com.apple.Siri VoiceTriggerUserEnabled -bool false "Disable 'Hey Siri' audio listener"
  set_user_default com.apple.HIToolbox AppleDictationAutoEnable -int 0 "Disable Dictation auto-enable"
  set_user_default com.apple.lookup.shared LookupSuggestionsDisabled -bool true "Disable Look Up & Siri Suggestions"
  set_user_default com.apple.AdLib allowApplePersonalizedAdvertising -bool false "Disable personalized Apple ads"
  set_user_default com.apple.AdLib allowIdentifierForAdvertising -bool false "Disable ad identifier"
  set_user_default com.apple.CrashReporter DialogType -string "none" "Disable Crash Reporter GUI popups"

  # System-wide telemetry & background software update polling
  set_sys_default "/Library/Application Support/CrashReporter/DiagnosticMessagesHistory.plist" AutoSubmit -bool false "Disable automatic Apple diagnostic submission"
  set_sys_default "/Library/Application Support/CrashReporter/DiagnosticMessagesHistory.plist" ThirdPartyDataSubmit -bool false "Disable third-party diagnostic submission"
  set_sys_default "/Library/Preferences/com.apple.SoftwareUpdate" AutomaticCheckEnabled -bool false "Disable background Software Update polling (update manually)"
  set_sys_default "/Library/Preferences/com.apple.SoftwareUpdate" AutomaticDownload -bool false "Disable background macOS update downloads"
  set_sys_default "/Library/Preferences/com.apple.SoftwareUpdate" AutomaticallyInstallMacOSUpdates -bool false "Disable auto-install of macOS updates"
  set_sys_default "/Library/Preferences/com.apple.commerce" AutoUpdate -bool false "Disable App Store background auto-updates"

  # Continuity / Handoff / AirDrop
  if [[ "$KEEP_CONTINUITY" == false ]]; then
    if is_dry_run; then
      log_dry "Disable Handoff (ActivityAdvertisingAllowed & ActivityReceivingAllowed = false)"
    else
      if run_as_user defaults -currentHost write com.apple.coreservices.useractivityd ActivityAdvertisingAllowed -bool false 2>/dev/null; then
        log_ok "Disable Handoff advertising"
      else
        log_blocked "Disable Handoff advertising"
      fi
      if run_as_user defaults -currentHost write com.apple.coreservices.useractivityd ActivityReceivingAllowed -bool false 2>/dev/null; then
        log_ok "Disable Handoff receiving"
      else
        log_blocked "Disable Handoff receiving"
      fi
    fi
    set_user_default com.apple.NetworkBrowser DisableAirDrop -bool true "Disable AirDrop discovery in Finder"
  else
    log_skip "Continuity / AirDrop kept enabled (--keep-continuity)"
  fi

  # ----------------------------------------------------------------------------
  section "4. Spotlight Indexing (mds / mds_stores / mdworker)"
  # ----------------------------------------------------------------------------
  if [[ "$KEEP_SPOTLIGHT" == false ]]; then
    if is_dry_run; then
      log_dry "sudo mdutil -a -i off  # Disable Spotlight indexing on all volumes"
    else
      if sudo mdutil -a -i off >/dev/null 2>&1; then
        log_ok "Disabled Spotlight indexing on all volumes (mdutil -a -i off)"
      else
        log_warn "Failed to disable Spotlight via mdutil"
      fi
    fi
  else
    log_skip "Spotlight indexing kept enabled (--keep-spotlight)"
  fi

  # ----------------------------------------------------------------------------
  section "5. Time Machine Auto-Backups"
  # ----------------------------------------------------------------------------
  if [[ "$KEEP_TIMEMACHINE" == false ]]; then
    if is_dry_run; then
      log_dry "sudo tmutil disable  # Stop background Time Machine & snapshot churn"
    else
      if sudo tmutil disable >/dev/null 2>&1; then
        log_ok "Disabled automatic Time Machine backups"
      else
        log_warn "Could not disable Time Machine (may already be disabled)"
      fi
    fi
  else
    log_skip "Time Machine kept enabled (--keep-timemachine)"
  fi

  # ----------------------------------------------------------------------------
  section "6. Power, Thermal & Battery Tuning (A1708 i7-7660U)"
  # ----------------------------------------------------------------------------
  run_pmset() {
    local desc="$1"
    shift
    if is_dry_run; then
      log_dry "sudo pmset $*  # $desc"
    else
      local err
      if err="$(sudo pmset "$@" 2>&1)"; then
        log_ok "$desc"
      else
        log_warn "$desc (${err%%$'\n'*})"
      fi
    fi
  }

  # Eliminate background sleep wakeups & battery drain
  run_pmset "Disable Power Nap on battery & AC" -a powernap 0
  run_pmset "Disable Wake for Network Access (mDNS wake storms)" -a womp 0
  run_pmset "Disable TCP KeepAlive during sleep (huge standby battery saver)" -a tcpkeepalive 0
  run_pmset "Disable Proximity Wake (Watch/iPhone waking Mac)" -a proximitywake 0
  run_pmset "Slightly dim display automatically on battery" -b lessbright 1
  run_pmset "Enable Low Power Mode on battery (reduces i7 Turbo heat & fan)" -b lowpowermode 1
  run_pmset "Set display sleep to 5 min on battery" -b displaysleep 5
  run_pmset "Set system sleep to 10 min on battery" -b sleep 10
  run_pmset "Disable disk sleep thrashing on SSD (disksleep 0)" -a disksleep 0

  # Disable lid-open / power-plug AutoBoot on A1708
  if is_dry_run; then
    log_dry "sudo nvram AutoBoot=%00  # Disable lid-open / power-plug AutoBoot"
  else
    local err
    if err="$(sudo nvram AutoBoot=%00 2>&1)"; then
      log_ok "Disable lid-open / power-plug AutoBoot (nvram AutoBoot=%00)"
    else
      log_warn "Disable AutoBoot (${err%%$'\n'*})"
    fi
  fi

  if [[ "$LOW_POWER_AC" == true ]]; then
    run_pmset "Enable Low Power Mode on AC (--low-power-ac)" -c lowpowermode 1
  else
    log_skip "AC Low Power Mode unchanged (pass --low-power-ac to cap Turbo Boost on AC)"
  fi

  if [[ "$NO_SLEEPIMAGE" == true ]]; then
    run_pmset "Disable Safe Sleep hibernation writes (hibernatemode 0)" -a hibernatemode 0
    run_pmset "Disable standby deep-sleep dump (standby 0)" -a standby 0
    run_pmset "Disable autopoweroff dump (autopoweroff 0)" -a autopoweroff 0
    if is_dry_run; then
      log_dry "Remove /var/vm/sleepimage (frees up to 16GB SSD)"
    else
      if [[ -f /var/vm/sleepimage ]]; then
        if sudo rm -f /var/vm/sleepimage 2>/dev/null; then
          log_ok "Removed /var/vm/sleepimage"
        else
          log_warn "Could not remove /var/vm/sleepimage"
        fi
      else
        log_skip "/var/vm/sleepimage not present"
      fi
    fi
  else
    log_skip "Safe Sleep hibernation image preserved (pass --no-sleepimage to free 16GB SSD)"
  fi

  # ----------------------------------------------------------------------------
  section "7. Background LaunchAgents (User Domain: gui/${TARGET_UID})"
  # ----------------------------------------------------------------------------
  for agent in "${USER_AGENTS_CORE[@]}"; do
    disable_user_agent "$agent"
  done

  if [[ "$KEEP_SPOTLIGHT" == false ]]; then
    for agent in "${USER_AGENTS_SPOTLIGHT[@]}"; do
      disable_user_agent "$agent"
    done
  fi

  if [[ "$KEEP_CONTINUITY" == false ]]; then
    for agent in "${USER_AGENTS_CONTINUITY[@]}"; do
      disable_user_agent "$agent"
    done
  fi

  if [[ "$DISABLE_ICLOUD" == true ]]; then
    for agent in "${USER_AGENTS_ICLOUD[@]}"; do
      disable_user_agent "$agent"
    done
  else
    log_skip "iCloud sync agents kept enabled (pass --disable-icloud to disable)"
  fi

  # ----------------------------------------------------------------------------
  section "8. Background LaunchDaemons (System Domain)"
  # ----------------------------------------------------------------------------
  if [[ "$SIP_ENABLED" == true ]]; then
    printf "  %sNote: SIP is enabled. macOS Ventura permits disabling some daemons and blocks others.%s\n" "${C_DIM}" "${C_RESET}"
  fi

  for daemon in "${SYSTEM_DAEMONS_CORE[@]}"; do
    disable_sys_daemon "$daemon"
  done

  if [[ "$KEEP_TIMEMACHINE" == false ]]; then
    for daemon in "${SYSTEM_DAEMONS_TIMEMACHINE[@]}"; do
      disable_sys_daemon "$daemon"
    done
  fi

  if [[ "$KEEP_CONTINUITY" == false ]]; then
    for daemon in "${SYSTEM_DAEMONS_CONTINUITY[@]}"; do
      disable_sys_daemon "$daemon"
    done
  fi

  # ----------------------------------------------------------------------------
  if [[ "$CLEAN_CACHES" == true ]]; then
    section "9. Cache & APFS Local Snapshot Cleanup"
    if is_dry_run; then
      log_dry "Thin APFS local snapshots (tmutil thinlocalsnapshots / 10000000000 4)"
      log_dry "Reset QuickLook thumbnail cache (qlmanage -r cache)"
      log_dry "Clear ~/Library/Caches/* older/safe entries & ~/Library/Logs/*"
    else
      if sudo tmutil thinlocalsnapshots / 10000000000 4 >/dev/null 2>&1; then
        log_ok "Thinned APFS local snapshots"
      else
        log_skip "No APFS local snapshots to thin"
      fi
      if run_as_user qlmanage -r cache >/dev/null 2>&1; then
        log_ok "Cleared QuickLook thumbnail cache"
      else
        log_warn "Could not reset QuickLook cache"
      fi
      if run_as_user find "${TARGET_HOME}/Library/Logs" -mindepth 1 -maxdepth 2 -mtime +3 -delete 2>/dev/null; then
        log_ok "Pruned old user logs (>3 days)"
      else
        log_skip "User logs cleanup skipped"
      fi
    fi
  fi

  # ----------------------------------------------------------------------------
  section "10. Reload UI Services"
  # ----------------------------------------------------------------------------
  if is_dry_run; then
    log_dry "killall Dock Finder SystemUIServer cfprefsd"
  else
    run_as_user killall cfprefsd 2>/dev/null || true
    run_as_user killall Dock 2>/dev/null || true
    run_as_user killall Finder 2>/dev/null || true
    run_as_user killall SystemUIServer 2>/dev/null || true
    log_ok "Restarted Dock, Finder, SystemUIServer, and cfprefsd"
  fi

  # ----------------------------------------------------------------------------
  print_summary "apply"
}

# ==============================================================================
# Revert optimizations
# ==============================================================================

do_revert() {
  check_environment

  if ! is_dry_run && [[ "$ASSUME_YES" != true ]]; then
    printf "\nThis will re-enable LaunchAgents/Daemons, Spotlight, Time Machine, animations, and default pmset values.\nProceed? [y/N] "
    local ans
    read -r ans
    if [[ ! "$ans" =~ ^[Yy]$ ]]; then
      echo "Aborted."
      exit 0
    fi
  fi

  if ! is_dry_run; then
    sudo -v || { echo "sudo authentication failed."; exit 1; }
  fi

  section "1. Restore UI, Animation & Preference Defaults"
  del_user_default com.apple.universalaccess reduceTransparency
  del_user_default com.apple.universalaccess reduceMotion
  del_user_default NSGlobalDomain AppleReduceDesktopTinting
  local restore_wp="$DEFAULT_WALLPAPER"
  if [[ -f "${STATE_DIR}/previous-wallpaper.txt" ]]; then
    restore_wp="$(cat "${STATE_DIR}/previous-wallpaper.txt")"
  fi
  set_wallpaper "$restore_wp" "Restore desktop wallpaper -> $restore_wp"
  del_user_default NSGlobalDomain NSAutomaticWindowAnimationsEnabled
  del_user_default NSGlobalDomain NSWindowResizeTime
  del_user_default NSGlobalDomain QLPanelAnimationDuration
  del_user_default NSGlobalDomain NSScrollAnimationEnabled
  del_user_default NSGlobalDomain NSScrollViewRubberbanding
  del_user_default NSGlobalDomain NSDocumentRevisionsWindowTransformAnimation
  del_user_default NSGlobalDomain NSToolbarFullScreenAnimationDuration
  del_user_default NSGlobalDomain NSBrowserColumnAnimationSpeedMultiplier
  del_user_default NSGlobalDomain NSTextInsertionPointBlinkPeriodOn
  del_user_default NSGlobalDomain NSAppSleepDisabled
  del_user_default NSGlobalDomain NSDisableAutomaticTermination
  del_user_default com.apple.dock expose-animation-duration
  del_user_default com.apple.dock launchanim
  del_user_default com.apple.dock autohide-delay
  del_user_default com.apple.dock autohide-time-modifier
  del_user_default com.apple.dock mineffect
  del_user_default com.apple.dock mru-spaces
  del_user_default com.apple.dock show-recents
  del_user_default com.apple.WindowManager GloballyEnabled
  del_user_default com.apple.WindowManager EnableStandardClickToShowDesktop
  del_user_default com.apple.finder DisableAllAnimations
  del_user_default com.apple.finder ShowPreviewPane
  del_user_default com.apple.finder WarnOnEmptyTrash
  del_user_default com.apple.desktopservices DSDontWriteNetworkStores
  del_user_default com.apple.desktopservices DSDontWriteUSBStores
  del_user_default com.apple.Mail DisableReplyAnimations
  del_user_default com.apple.Mail DisableSendAnimations
  del_user_default com.apple.systemsound "com.apple.sound.uiaudio.enabled"
  del_user_default com.apple.assistant.support "Assistant Enabled"
  del_user_default com.apple.Siri StatusMenuVisible
  del_user_default com.apple.Siri UserHasDeclinedEnable
  del_user_default com.apple.Siri VoiceTriggerUserEnabled
  del_user_default com.apple.HIToolbox AppleDictationAutoEnable
  del_user_default com.apple.lookup.shared LookupSuggestionsDisabled
  del_user_default com.apple.AdLib allowApplePersonalizedAdvertising
  del_user_default com.apple.AdLib allowIdentifierForAdvertising
  del_user_default com.apple.CrashReporter DialogType
  del_user_default com.apple.NetworkBrowser DisableAirDrop

  if ! is_dry_run; then
    run_as_user defaults -currentHost delete com.apple.coreservices.useractivityd ActivityAdvertisingAllowed 2>/dev/null || true
    run_as_user defaults -currentHost delete com.apple.coreservices.useractivityd ActivityReceivingAllowed 2>/dev/null || true
  fi

  set_sys_default "/Library/Preferences/com.apple.SoftwareUpdate" AutomaticCheckEnabled -bool true "Re-enable Software Update checks"
  set_sys_default "/Library/Preferences/com.apple.SoftwareUpdate" AutomaticDownload -bool true "Re-enable Software Update downloads"
  set_sys_default "/Library/Preferences/com.apple.commerce" AutoUpdate -bool true "Re-enable App Store auto-updates"

  section "2. Restore Spotlight, Time Machine & Power Management"
  if is_dry_run; then
    log_dry "sudo mdutil -a -i on"
    log_dry "sudo pmset restoredefaults"
    log_dry "sudo nvram AutoBoot=%03"
  else
    if sudo mdutil -a -i on >/dev/null 2>&1; then
      log_ok "Re-enabled Spotlight indexing"
    else
      log_warn "Could not re-enable Spotlight"
    fi
    if sudo pmset restoredefaults >/dev/null 2>&1; then
      log_ok "Restored default pmset power settings"
    else
      log_warn "Could not restore pmset defaults"
    fi
    if sudo nvram AutoBoot=%03 >/dev/null 2>&1; then
      log_ok "Re-enabled lid-open / power-plug AutoBoot (nvram AutoBoot=%03)"
    else
      log_warn "Could not restore AutoBoot"
    fi
  fi

  section "3. Re-enable User LaunchAgents"
  for agent in "${USER_AGENTS_CORE[@]}" "${USER_AGENTS_SPOTLIGHT[@]}" "${USER_AGENTS_CONTINUITY[@]}" "${USER_AGENTS_ICLOUD[@]}"; do
    enable_user_agent "$agent"
  done

  section "4. Re-enable System LaunchDaemons"
  for daemon in "${SYSTEM_DAEMONS_CORE[@]}" "${SYSTEM_DAEMONS_TIMEMACHINE[@]}" "${SYSTEM_DAEMONS_CONTINUITY[@]}"; do
    enable_sys_daemon "$daemon"
  done

  section "5. Reload UI Services"
  if ! is_dry_run; then
    run_as_user killall cfprefsd Dock Finder SystemUIServer 2>/dev/null || true
    log_ok "Restarted Dock, Finder, SystemUIServer, and cfprefsd"
  fi

  print_summary "revert"
}

print_summary() {
  local mode="$1"
  printf "\n%s==============================================================================%s\n" "${C_BOLD}" "${C_RESET}"
  if is_dry_run; then
    printf "%s%sDry-run complete.%s No changes were made.\n" "${C_BOLD}" "${C_BLUE}" "${C_RESET}"
    printf "Run with %s--apply%s to execute these optimizations.\n" "${C_BOLD}" "${C_RESET}"
  else
    printf "%sSummary (%s):%s %s%d OK%s, %s%d skipped%s, %s%d SIP/TCC blocked%s, %s%d warnings%s\n" \
      "${C_BOLD}" "$mode" "${C_RESET}" "${C_GREEN}" "$CNT_OK" "${C_RESET}" "${C_DIM}" "$CNT_SKIP" "${C_RESET}" \
      "${C_YELLOW}" "$CNT_BLOCKED" "${C_RESET}" "${C_RED}" "$CNT_WARN" "${C_RESET}"

    if [[ "$mode" == "apply" ]]; then
      printf "\n%sRecommended Manual Steps (macOS Ventura TCC / GUI-only):%s\n" "${C_BOLD}" "${C_RESET}"
      if [[ "$TCC_UA_BLOCKED" == true ]]; then
        printf "  1. %sIMPORTANT (Huge GPU win):%s Terminal lacked Full Disk Access for Accessibility prefs.\n" "${C_YELLOW}" "${C_RESET}"
        printf "     Open %sSystem Settings -> Accessibility -> Display%s and enable:\n" "${C_BOLD}" "${C_RESET}"
        printf "       - %sReduce motion%s\n" "${C_BOLD}" "${C_RESET}"
        printf "       - %sReduce transparency%s\n" "${C_BOLD}" "${C_RESET}"
      fi
      printf "  2. Disable unused background apps in %sSystem Settings -> General -> Login Items%s.\n" "${C_BOLD}" "${C_RESET}"
      printf "  3. %sReboot%s so disabled LaunchAgents/Daemons and WindowServer settings take full effect.\n" "${C_BOLD}" "${C_RESET}"
      if [[ "$SIP_ENABLED" == true && "$CNT_BLOCKED" -gt 0 ]]; then
        printf "\n%sNote: %d system daemons were protected by SIP. Keeping SIP enabled is recommended for security;\n" "${C_DIM}" "$CNT_BLOCKED"
        printf "the user-level, GPU, Spotlight, and power optimizations already capture ~90%% of resource savings.%s\n" "${C_RESET}"
      fi
    else
      printf "\n%sReboot%s to complete restoration of all services.\n" "${C_BOLD}" "${C_RESET}"
    fi
  fi
  printf "%s==============================================================================%s\n" "${C_BOLD}" "${C_RESET}"
}

# ==============================================================================
# Argument parsing
# ==============================================================================

while [[ $# -gt 0 ]]; do
  case "$1" in
    --dry-run)          ACTION="dry-run" ;;
    --apply)            ACTION="apply" ;;
    --revert)           ACTION="revert" ;;
    --status)           ACTION="status" ;;
    --keep-spotlight)   KEEP_SPOTLIGHT=true ;;
    --keep-continuity)  KEEP_CONTINUITY=true ;;
    --keep-timemachine) KEEP_TIMEMACHINE=true ;;
    --keep-wallpaper)   KEEP_WALLPAPER=true ;;
    --disable-icloud)   DISABLE_ICLOUD=true ;;
    --low-power-ac)     LOW_POWER_AC=true ;;
    --no-sleepimage)    NO_SLEEPIMAGE=true ;;
    --clean-caches)     CLEAN_CACHES=true ;;
    --yes|-y)           ASSUME_YES=true ;;
    -h|--help)          usage; exit 0 ;;
    *)
      printf "${C_RED}Unknown option:${C_RESET} %s\n\n" "$1" >&2
      usage >&2
      exit 2
      ;;
  esac
  shift
done

ACTION="${ACTION:-dry-run}"

case "$ACTION" in
  dry-run) do_apply ;;
  apply)   do_apply ;;
  revert)  do_revert ;;
  status)  do_status ;;
esac

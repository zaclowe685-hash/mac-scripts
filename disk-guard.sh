#!/bin/zsh
# disk-guard: stops the Mac running out of disk space (2026-10-08, after a full-disk crash during SAN ANDREAS work).
# Runs every 2 minutes from launchd (com.zac.disk-guard).
#   under WARN_GB free  -> notification (at most every 30 min)
#   under PAUSE_GB free -> pauses (SIGSTOP, not kill) Blender, Godot and Unreal so nothing can fill the last bit
#   back over RESUME_GB -> resumes whatever it paused
#   once a week -> cleans junk (render leftovers, stale Chrome copies, npm/brew/uv caches)
# Manual:  disk-guard.sh status   |   disk-guard.sh resume   (un-pause everything now)   |   disk-guard.sh clean
# Log: ~/Library/Logs/disk-guard.log

WARN_GB=40
CAP_GB=10     # Zac's hard cap (23 Dec 2026): the queue lets nothing spill below this. Only for the message here; the real one is KEEP in ~/scripts/heavy
PAUSE_GB=7    # (Zac, 23 Dec 2026: 15 -> 7. Freezing is the last resort, a frozen program keeps its memory)
RESUME_GB=10
HEAVY='Blender|Godot|UnrealEditor|ShaderCompileWorker'
STATE="$HOME/Library/Application Support/disk-guard"
LOG="$HOME/Library/Logs/disk-guard.log"
mkdir -p "$STATE"

free_gb=$(df -g /System/Volumes/Data | awk 'NR==2{print $4}')
log() { echo "$(date '+%F %T') free=${free_gb}GB $*" >> "$LOG"; }
notify() { osascript -e "display notification \"$2\" with title \"$1\" sound name \"Basso\"" 2>/dev/null; }

resume_all() {
  [[ -s "$STATE/paused" ]] || return
  while read pid; do kill -CONT "$pid" 2>/dev/null; done < "$STATE/paused"
  log "resumed: $(tr '\n' ' ' < "$STATE/paused")"
  notify "Disk guard" "Space is back (${free_gb} GB). Paused jobs resumed."
  : > "$STATE/paused"
}

# Weekly junk clean (added 2026-12-21): render leftovers older than a day, stale Chrome
# code-sign copies, and the npm/brew/uv download caches. Never while a render is running.
weekly_clean() {
  { pgrep -x ffmpeg || pgrep -f "^[^ ]*node .*remotion" } >/dev/null && { log "weekly clean skipped: render running"; return; }   # (25 Dec: "-f ffmpeg" also matched any chat's command that only mentions it)
  local T X before=$free_gb
  T=$(getconf DARWIN_USER_TEMP_DIR); X="${T%/T/}/X"
  find "$T" -maxdepth 1 -name 'remotion-*' -mtime +1 -exec rm -rf {} + 2>/dev/null
  find "$X/com.google.Chrome.code_sign_clone" -mindepth 1 -maxdepth 1 -type d -mtime +1 -exec rm -rf {} + 2>/dev/null
  /usr/local/bin/npm cache clean --force >/dev/null 2>&1
  /opt/homebrew/bin/brew cleanup -s >/dev/null 2>&1
  /opt/homebrew/bin/uv cache clean >/dev/null 2>&1
  date +%s > "$STATE/last-clean"
  free_gb=$(df -g /System/Volumes/Data | awk 'NR==2{print $4}')
  log "weekly clean done (was ${before}GB)"
}

case "$1" in
  status) echo "free: ${free_gb} GB (warn <${WARN_GB}, pause <${PAUSE_GB})"; echo "paused pids: $(cat "$STATE/paused" 2>/dev/null)"; echo "last weekly clean: $(date -r "$(cat "$STATE/last-clean" 2>/dev/null || echo 0)" '+%F %T')"; tail -5 "$LOG" 2>/dev/null; exit ;;
  resume) resume_all; exit ;;
  clean)  weekly_clean; exit ;;
esac

last_clean=$(cat "$STATE/last-clean" 2>/dev/null || echo 0)
(( $(date +%s) - last_clean > 604800 )) && weekly_clean

if (( free_gb < PAUSE_GB )); then
  pids=$(pgrep "^($HEAVY)")   # process names only, so a shell command that mentions "Godot" is never paused
  if [[ -n "$pids" ]]; then
    for pid in ${(f)pids}; do
      grep -qx "$pid" "$STATE/paused" 2>/dev/null && continue
      kill -STOP "$pid" 2>/dev/null && echo "$pid" >> "$STATE/paused"
    done
    log "PAUSED heavy jobs: $(tr '\n' ' ' < "$STATE/paused")"
    notify "Disk almost full: ${free_gb} GB left" "Blender/Godot/Unreal paused. Free some space; they resume by themselves at ${RESUME_GB} GB."
  fi
elif (( free_gb >= RESUME_GB )); then
  resume_all
fi

if (( free_gb < WARN_GB )); then
  last=$(cat "$STATE/last-warn" 2>/dev/null || echo 0)
  if (( $(date +%s) - last > 1800 )); then
    date +%s > "$STATE/last-warn"
    log "warning"
    (( free_gb >= PAUSE_GB )) && notify "Disk getting full" "${free_gb} GB free. Under ${CAP_GB} GB big jobs wait, under ${PAUSE_GB} GB renders freeze."
  fi
fi

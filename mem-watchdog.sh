#!/bin/zsh
# mem-watchdog: keeps the Mac usable while games and builds run (Zac, 21 Nov 2026: one 24 GB Godot screenshot run
# pushed 11 GB into swap and made the Mac unusable).
#
# Every 5 s it looks at the heavy jobs (Godot, Blender). It STOPS (kills) the biggest one when:
#   - one heavy job uses more than JOB_GB, or
#   - free memory falls under FREE_PCT %, or
#   - swap has grown more than SWAP_GROWTH_MB since the last moment no heavy job was running.
# It never pauses: a paused job keeps all its memory (the disk guard's pause did exactly that on 21 Nov).
# It also clears a stale CREED game lock (/tmp/creed-game.lock older than 3 min with no heavy job running).
#
# Log: ~/Library/Logs/mem-watchdog.log. The last stop is written to /tmp/mem-watchdog.last so a chat whose run died
# can read why. Runs from launchd (~/Library/LaunchAgents/com.zac.mem-watchdog.plist).
#   mem-watchdog.sh            the loop (launchd runs this)
#   mem-watchdog.sh status     limits, swap, free memory, heavy jobs now, last lines of the log

JOB_GB=${JOB_GB:-8}
FREE_PCT=${FREE_PCT:-20}
SWAP_GROWTH_MB=${SWAP_GROWTH_MB:-512}
HEAVY=${HEAVY:-'^(Godot|Godot_mono|Blender)$'}
LOG=$HOME/Library/Logs/mem-watchdog.log
LAST=/tmp/mem-watchdog.last
LOCK=/tmp/creed-game.lock

log() { echo "$(date '+%F %T') $*" >> "$LOG"; }
notify() { osascript -e "display notification \"$2\" with title \"$1\"" >/dev/null 2>&1; }
swap_mb() { sysctl -n vm.swapusage | awk '{for(i=1;i<=NF;i++) if($i=="used"){v=$(i+2); sub(/M$/,"",v); printf "%d", v}}'; }
free_pct() { memory_pressure 2>/dev/null | awk -F': ' '/free percentage/{gsub(/%/,"",$2); print $2+0}'; }

# "pid mem_mb name" for every heavy job (top's MEM counts compressed memory too, unlike ps's RSS)
heavy_jobs() {
  local pids=(${(f)"$(pgrep "$HEAVY" 2>/dev/null)"})
  (( ${#pids} )) || return
  local args=(); for p in $pids; do args+=(-pid $p); done
  top -l 1 -stats pid,mem,command $args 2>/dev/null | awk '
    $1 ~ /^[0-9]+$/ {
      m=$2; u=substr(m,length(m)); gsub(/[^0-9.]/,"",m)
      if(u=="G") m*=1024; else if(u=="K") m/=1024; else if(u=="B") m/=1048576
      printf "%s %d %s\n", $1, m, $3 }'
}

stop_job() {   # pid mb name reason
  local pid=$1 mb=$2 name=$3 why=$4
  kill -TERM "$pid" 2>/dev/null
  for i in {1..10}; do kill -0 "$pid" 2>/dev/null || break; sleep 0.5; done
  kill -0 "$pid" 2>/dev/null && kill -9 "$pid" 2>/dev/null
  local msg="stopped $name (pid $pid, $(( mb / 1024 )).$(( mb % 1024 * 10 / 1024 )) GB): $why"
  log "$msg"
  echo "$(date '+%F %T') $msg" > "$LAST"
  notify "Memory watchdog" "Stopped $name ($(( mb / 1024 )) GB): $why"
}

if [[ $1 == status ]]; then
  echo "limits: one job > ${JOB_GB} GB, free < ${FREE_PCT}%, swap growth > ${SWAP_GROWTH_MB} MB"
  echo "swap used: $(swap_mb) MB   free memory: $(free_pct)%"
  echo "heavy jobs (pid MB name):"; heavy_jobs | sed 's/^/  /'
  [[ -f $LAST ]] && echo "last stop: $(cat $LAST)"
  tail -5 "$LOG" 2>/dev/null
  exit
fi

base=$(swap_mb)
log "started (job > ${JOB_GB} GB, free < ${FREE_PCT}%, swap growth > ${SWAP_GROWTH_MB} MB; swap now ${base} MB)"
while true; do
  jobs_now=$(heavy_jobs)
  swap=$(swap_mb)
  if [[ -z $jobs_now ]]; then
    base=$swap     # nothing heavy running: whatever swap there is isn't the jobs' doing
    if [[ -d $LOCK ]] && (( $(date +%s) - $(stat -f %m "$LOCK") > 180 )); then
      rmdir "$LOCK" 2>/dev/null && log "cleared a stale $LOCK (no game or Blender running for 3+ min)"
    fi
    sleep 5; continue
  fi
  free=$(free_pct)
  biggest=$(echo "$jobs_now" | sort -k2 -rn | head -1)
  read pid mb name <<< "$biggest"
  why=""
  (( mb > JOB_GB * 1024 )) && why="it used more than ${JOB_GB} GB"
  [[ -z $why && -n $free ]] && (( free < FREE_PCT )) && why="free memory fell to ${free}%"
  [[ -z $why ]] && (( swap - base > SWAP_GROWTH_MB )) && why="swap grew $(( swap - base )) MB"
  [[ -n $why ]] && stop_job "$pid" "$mb" "$name" "$why"
  sleep 5
done

#!/bin/zsh
# render-guard: keeps background render jobs (dad-60-film renders etc.) out of the way.
#  - every 10 s: lowest CPU priority (nice 20) + background QoS (efficiency cores, throttled disk)
#    for every matching process AND all its children (new Chrome/ffmpeg get caught too)
#  - if memory gets tight or swap starts growing: PAUSE the jobs (SIGSTOP), resume when it's fine
#  - exits by itself once no matching jobs are left for 2 minutes
# Usage: render-guard.sh ['pgrep -f pattern']   (log: ~/Library/Logs/render-guard.log)

PATTERN=${1:-'render\.mjs|night18/.*\.sh|dad-60-film.*queue'}
LOG=~/Library/Logs/render-guard.log
PAUSE_BELOW=20     # kern.memorystatus_level (% memory free incl. reclaimable): pause under this
RESUME_ABOVE=35    # resume once back above this
SWAP_GROW_MB=300   # or pause if swap grows this much past where it was at start

swap_mb() { sysctl -n vm.swapusage | awk '{gsub("M","",$6); print int($6)}'; }
tree() { local p; for p in "$@"; do echo $p; tree $(pgrep -P $p); done; }

SWAP0=$(swap_mb); paused=0; idle=0
echo "$(date '+%F %T') start, swap ${SWAP0}MB, pattern: $PATTERN" >> $LOG

while true; do
  roots=($(pgrep -f "$PATTERN" | grep -vx $$))
  if (( ${#roots} == 0 )); then
    (( ++idle >= 12 )) && { echo "$(date '+%F %T') no jobs left, exiting" >> $LOG; exit 0; }
    sleep 10; continue
  fi
  idle=0
  pids=($(tree $roots | sort -u))
  renice -n 20 -p $pids >/dev/null 2>&1
  for p in $pids; do taskpolicy -b -p $p 2>/dev/null; done

  level=$(sysctl -n kern.memorystatus_level); swap=$(swap_mb)
  if (( !paused && (level < PAUSE_BELOW || swap - SWAP0 > SWAP_GROW_MB) )); then
    kill -STOP $pids 2>/dev/null; paused=1
    echo "$(date '+%F %T') PAUSED (mem free ${level}%, swap ${swap}MB)" >> $LOG
  elif (( paused && level > RESUME_ABOVE )); then
    SWAP0=$swap   # accept the current swap as the new baseline
    kill -CONT $pids 2>/dev/null; paused=0
    echo "$(date '+%F %T') resumed (mem free ${level}%, swap ${swap}MB)" >> $LOG
  fi
  sleep 10
done

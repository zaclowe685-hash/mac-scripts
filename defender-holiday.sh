#!/bin/zsh
# Holiday Defender skip (Zac, 5 Dec 2026): until school is back on 29 Jan 2027, Defender skips
# every folder in ~ EXCEPT Downloads and Desktop (those stay scanned: that's where viruses come in).
# Runs as root from /Library/LaunchDaemons/com.zac.defender-holiday.plist (at boot + daily 9am):
#   before 29 Jan -> adds any home folder not yet skipped (so new projects get covered too)
#   on/after 29 Jan -> removes ONLY the skips this script added, then deletes its own daemon.
# Manual: sudo zsh ~/scripts/defender-holiday.sh [--undo]
setopt null_glob
export PATH=/usr/local/bin:/usr/bin:/bin:/usr/sbin:/sbin   # launchd's PATH has no mdatp
HOME_DIR=/Users/zac09
END=20270129
LOG=$HOME_DIR/scripts/logs/defender-holiday.log
ADDED=$HOME_DIR/scripts/logs/defender-holiday-added.txt
PLIST=/Library/LaunchDaemons/com.zac.defender-holiday.plist
KEEP_SCANNED=("$HOME_DIR/Downloads" "$HOME_DIR/Desktop")
mkdir -p ${LOG:h}; touch $ADDED
log() { print "$(date '+%F %T')  $*" >> $LOG; }

if [[ $1 == --undo ]] || (( $(date +%Y%m%d) >= END )); then
  while IFS= read -r d; do
    [[ -n $d ]] && mdatp exclusion folder remove --path "$d" >/dev/null 2>&1 && log "removed $d"
  done < $ADDED
  : > $ADDED
  log "holiday skip ended"
  launchctl bootout system $PLIST 2>/dev/null; rm -f $PLIST
  exit 0
fi

excluded=$(mdatp exclusion list 2>/dev/null | sed -n 's/.*Path: "\(.*\)"/\1/p')
for d in $HOME_DIR/*(/D); do
  (( ${KEEP_SCANNED[(Ie)$d]} )) && continue
  print -r -- "$excluded" | grep -qxF -- "$d" && continue
  if mdatp exclusion folder add --path "$d" >/dev/null 2>&1; then print -r -- "$d" >> $ADDED; log "added $d"
  else log "FAILED $d"; fi
done

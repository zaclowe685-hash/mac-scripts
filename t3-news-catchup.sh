#!/bin/zsh
# T3 Code daily news: fires the brief at 7pm, or as soon as the Mac is on/awake after a missed 7pm.
# Run by launchd (~/Library/LaunchAgents/com.zac.t3-news.plist) at login and every 15 min.
# The private webhook link lives in ~/.config/t3-news/hook-url (NOT in this public repo).
DIR=~/.config/t3-news
URL=$(cat $DIR/hook-url 2>/dev/null) || exit 0
[[ -z $URL ]] && exit 0

# The brief that's due = today's if it's past 7pm, otherwise yesterday's.
if (( $(date +%H) >= 19 )); then due=$(date +%F); else due=$(date -v-1d +%F); fi
last=$(cat $DIR/last-day 2>/dev/null)
[[ $last == $due ]] && exit 0

code=$(curl -s -o /dev/null -w '%{http_code}' -m 20 -X POST -H 'Content-Type: application/json' \
  --data "{\"day\":\"$due\"}" "$URL")
if [[ $code == 2* ]]; then
  echo $due > $DIR/last-day
  echo "$(date '+%F %T') sent brief for $due" >> $DIR/log
else
  echo "$(date '+%F %T') send failed ($code), will retry" >> $DIR/log
fi

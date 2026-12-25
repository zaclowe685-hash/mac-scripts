#!/bin/zsh
# disk-tidy: keeps disk space free by itself, once a day (Zac, 25 Dec 2026: "I'm sick of disk filling ... how can it stay up").
# 1. Squashes old big files with macOS's own compression. Nothing is lost: they open, copy and grow as before, and every file is
#    checked against its fingerprint before and after. Files that share blocks with a clone are left alone (squashing those COSTS space).
# 2. Drops T3 Code's hidden undo copies (refs/t3) older than 3 days in the projects where they grow big.
# 3. The caches that rebuild themselves, through disk-guard.sh clean.
# Runs from launchd (com.zac.disk-tidy, 05:45, or when the Mac wakes). By hand: disk-tidy.sh        Log: ~/Library/Logs/disk-tidy.log
# Needs: brew install afsctool. Never add ~/game-plans/creed/world or nature/inlet/whole: the live map, shared with clones.
setopt null_glob
LOG=~/Library/Logs/disk-tidy.log; T=$(mktemp -d); trap 'rm -rf $T' EXIT
OWN=~/Library/Caches/squash_own; [[ $OWN -nt ~/scripts/squash_own.c ]] || cc -O2 -w -o $OWN ~/scripts/squash_own.c || exit 1
free() { df -g /System/Volumes/Data | awk 'NR==2{print $4}'; }
say() { echo "$(date '+%F %T') free=$(free)GB $*" | tee -a $LOG; }
# one at a time (not in a function: there, zsh would run the EXIT trap as the function ends)
LOCK=/tmp/disk-tidy.lock
[[ -n $(find $LOCK -maxdepth 0 -mmin +240 2>/dev/null) ]] && rmdir $LOCK
mkdir $LOCK 2>/dev/null || { say "already running"; exit; }
trap 'rm -rf $T; rmdir $LOCK' EXIT

squash() {   # squash DIR DAYS
  [[ -d $1 ]] || return; $OWN $1 $2 > $T/l; [[ -s $T/l ]] || return
  (( $(free) < 4 )) && { say "too full to squash $1 safely"; return; }
  xargs -0 -n 40 shasum < $T/l | sort > $T/a
  xargs -0 -n 40 /opt/homebrew/bin/afsctool -c -J2 -T LZFSE < $T/l > /dev/null 2>&1
  xargs -0 -n 40 shasum < $T/l | sort > $T/b
  if cmp -s $T/a $T/b; then say "squashed $(wc -l < $T/a | tr -d ' ') files in $1, all identical"
  else cp $T/a ~/Library/Logs/disk-tidy-before.txt; cp $T/b ~/Library/Logs/disk-tidy-after.txt; say "CHECK: some files in $1 changed while squashing, see disk-tidy-before/after.txt"; fi
}
say "start"
squash ~/.claude/projects 2
squash ~/.overnight/jobs 2
squash ~/game-plans/creed/rocks 3
squash ~/game-plans/creed/asset-test 3
for d in ~/game-plans/creed/nature/*(/); do [[ $d == */inlet ]] || squash $d 3; done

cut=$(date -v-3d +%s)
for r in ~/game-plans ~/creed ~/dad-60-film ~/projects/ai-consulting-hq; do
  [[ -d $r/.git ]] || continue
  git -C $r for-each-ref refs/t3 --format='%(creatordate:unix) %(refname)' | awk -v c=$cut '$1<c{print "delete "$2}' > $T/refs
  [[ -s $T/refs ]] && git -C $r update-ref --stdin < $T/refs && git -C $r prune --expire=3.days.ago && say "$(wc -l < $T/refs | tr -d ' ') old T3 undo copies dropped in ${r:t}"
done
(( $(date +%s) - $(cat ~/Library/Application\ Support/disk-guard/last-clean 2>/dev/null || echo 0) > 86400 )) && ~/scripts/disk-guard.sh clean
say "done"

#!/bin/bash
# Snapshot cigar inventory and Home Assistant humidor data to kip-claw JSON.
set -euo pipefail

check=false
case $#:$* in
  0:) ;;
  1:--check) check=true ;;
  *) echo 'Usage: humidor-report-export.sh [--check]' >&2; exit 2 ;;
esac

SECONDS=0
stage=''
notes='failed: initialization'
finish() {
  local rc=$?
  trap - EXIT
  set +e
  exec 9>&-
  if [[ -n $stage ]]; then rm -rf -- "$stage"; fi
  if (( rc )); then printf 'Humidor: %s\n' "$notes" >&2; fi
  if ! $check; then
    printf '[%s] %s\n' "$(date '+%F %T')" "$notes" >> /tmp/kip-humidor.log
    bash {{HOME}}/bin/kip-cron-log.sh kip-humidor "$rc" "$SECONDS" "$notes"
  fi
  exit "$rc"
}
trap finish EXIT

source {{HOME}}/.openclaw/.env
export HOME={{HOME}} XDG_CONFIG_HOME={{HOME}}/.config PATH=/usr/local/bin:/usr/bin:/bin
export GIT_TERMINAL_PROMPT=0
if [[ -n ${GOG_KEYRING_PASSWORD:-} ]]; then export GOG_KEYRING_PASSWORD; fi
notes='failed: missing Sheets configuration'
[[ -n ${GOG_ACCOUNT:-} && -n ${HUMIDOR_CIGAR_LOG_SHEET_ID:-} && -n ${HUMIDOR_SENSOR_SHEET_ID:-} ]] || exit 1
repo={{HOME}}/Code/kip-claw
file=static/data/humidor.json
prettier="$repo/node_modules/.bin/prettier"
notes='failed: checkout or repo Prettier unavailable'
cd "$repo"
[[ -x $prettier ]] || exit 1
notes='failed: temporary staging'
# /tmp is a separate mount. Stage beside the checkout for atomic rename.
stage=$(mktemp -d "${repo%/*}/.kip-humidor.XXXXXXXX")
candidate="$stage/humidor.json"
notes='failed: Sheets export or timeout'
if ! timeout 180s python3 {{HOME}}/bin/humidor-data-export-core.py \
  "$stage/raw.json" "$HUMIDOR_CIGAR_LOG_SHEET_ID" "$HUMIDOR_SENSOR_SHEET_ID" "$GOG_ACCOUNT" \
  </dev/null >"$stage/counts" 2>"$stage/errors"; then
  detail=$(grep -m1 -E '^Humidor export failed: (Cigars|Boveda Changes|Humidor Readings)!' "$stage/errors" || true)
  if [[ -n $detail ]]; then notes=$detail; fi
  exit 1
fi
if $check; then cat "$stage/counts"; fi
notes='failed: Prettier validation'
timeout 30s "$prettier" --stdin-filepath "$file" < "$stage/raw.json" > "$candidate" 2>/dev/null

# Repeated local hours are possible at the end of daylight saving time.
validate() {
  notes='failed: invalid snapshot or missing sensor history'
  python3 - "$file" "$candidate" 2>/dev/null <<'PY'
from collections import Counter
from datetime import datetime
import json, sys

def history(path):
    with open(path, encoding='utf-8') as stream:
        data = json.load(stream)
    for key in ('cigars', 'humidityReadings', 'bovedaChanges'):
        if not isinstance(data[key], list) or not all(isinstance(r, dict) for r in data[key]):
            sys.exit(1)
    return Counter(datetime.strptime(r['date'] + ' ' + r['time'], '%Y-%m-%d %H:%M:%S')
                   for r in data['humidityReadings'])

old, new = map(history, sys.argv[1:])
if not new or old - new:
    sys.exit(1)
print(f'Humidor: {sum(new.values())} readings validated ({sum(old.values())} previously)')
PY
}
if $check; then
  validate
  exit 0
fi

# The installed wrappers only exec this script. Never lock during Sheets I/O.
notes='failed: checkout lock busy'
exec 9>>/tmp/kip-claw-git.lock
flock -w 30 9
notes='failed: main checkout not clean'
[[ $(git symbolic-ref -q HEAD) == refs/heads/main ]]
status=$(git status --porcelain --untracked-files=normal)
[[ -z $status && -f $file && ! -L $file ]] || exit 1
git ls-files --error-unmatch -- "$file" >/dev/null 2>&1
for state in MERGE_HEAD CHERRY_PICK_HEAD REVERT_HEAD rebase-apply rebase-merge sequencer; do
  [[ ! -e $(git rev-parse --git-path "$state") ]] || exit 1
done
notes='failed: fetch origin/main'
timeout 60s git fetch --no-tags origin refs/heads/main >/dev/null 2>&1
remote=$(git rev-parse --verify FETCH_HEAD)
head=$(git rev-parse --verify HEAD)
subject='chore: update humidor data'
marker='Publisher: kip-humidor'
push_snapshot() {
  notes='failed: push; snapshot retained for retry'
  timeout 120s git -c push.followTags=false push origin "$1:refs/heads/main" >/dev/null 2>&1
}
if [[ $head != "$remote" ]]; then
  # Only retry one marked, single-parent snapshot directly atop live main.
  notes='failed: main not synced with origin/main'
  [[ $(git show -s --format=%P "$head") == "$remote" ]]
  [[ $(git show -s --format=%B "$head") == "$subject"$'\n\n'"$marker" ]]
  [[ $(git diff --name-status "$remote" "$head") == $'M\t'"$file" ]]
fi
validate
if [[ $head != "$remote" ]]; then push_snapshot "$head"; fi
if cmp -s "$file" "$candidate"; then
  notes='no changes'
  if [[ $head != "$remote" ]]; then notes='retried push'; fi
  exit 0
fi

# Atomic replace only; never fall back to copying across filesystems.
notes='failed: snapshot replacement'
cp "$candidate" "$stage/published.json"
chmod --reference="$file" "$candidate"
python3 -c 'import os, sys; os.replace(*sys.argv[1:])' "$candidate" "$file" 2>/dev/null
notes='failed: commit; inspect humidor.json'
if ! git commit --only --no-verify -m "$subject" -m "$marker" -- "$file" >/dev/null 2>&1; then
  # Restore only our own unchanged output if Git did not create a commit.
  if [[ $(git rev-parse HEAD) == "$head" ]] && git diff --cached --quiet &&
     cmp -s "$file" "$stage/published.json"; then
    git restore --worktree -- "$file"
    notes='failed: commit; snapshot rolled back'
  fi
  exit 1
fi
notes='failed: unexpected snapshot commit'
commit=$(git rev-parse --verify HEAD)
[[ $(git show -s --format=%P "$commit") == "$head" ]]
[[ $(git diff --name-status "$head" "$commit") == $'M\t'"$file" ]]
push_snapshot "$commit"
notes='updated'

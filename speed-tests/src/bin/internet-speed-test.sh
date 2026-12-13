#!/bin/bash
SCRIPT_START=$(date +%s)
trap 'rc=$?; DURATION=$(( $(date +%s) - SCRIPT_START )); bash {{HOME}}/bin/kip-cron-log.sh "kip-speedtest" "$rc" "$DURATION" ""' EXIT
source {{HOME}}/.openclaw/.env

# Ensure gog uses kip's persisted config/keyring in service/non-login contexts.
export HOME="{{HOME}}"
export XDG_CONFIG_HOME="{{HOME}}/.config"
export GIT_TERMINAL_PROMPT=0

SHEET_ID="1_YH3KLAGSNzATkSUf9UEtFYhgA5s_R7IV-CFC_fye-s"
export GOG_KEYRING_PASSWORD="${GOG_KEYRING_PASSWORD}"
GOG_ACCOUNT="${GOG_ACCOUNT:-kip@palewi.re}"
SHEET_RANGE="Sheet1!A:F"
KIP_CLAW_REPO="{{HOME}}/Code/kip-claw"
KIP_CLAW_JSON="$KIP_CLAW_REPO/static/data/speedTests.json"
PRETTIER="$KIP_CLAW_REPO/node_modules/.bin/prettier"
LOG="/var/log/kip-speedtest.log"
DATE=$(date '+%Y-%m-%d %H:%M:%S')

echo "[$DATE] Running speed test..." >> "$LOG"

OOKLA_BIN="/usr/local/bin/speedtest"
LEGACY_BIN="/usr/bin/speedtest-cli"

run_speedtest() {
  # Primary: official Ookla CLI (JSON). Falls back to the legacy speedtest-cli
  # Python client. The parser handles both JSON schemas.
  if [ -x "$OOKLA_BIN" ]; then
    timeout 150 "$OOKLA_BIN" --accept-license --accept-gdpr --format=json 2>>"$LOG"
  elif [ -x "$LEGACY_BIN" ]; then
    timeout 150 "$LEGACY_BIN" --json --secure 2>>"$LOG"
  fi
}

parse_result() {
  local parsed
  parsed=$(printf '%s' "$1" | python3 {{HOME}}/bin/network-speedtest-parse-core.py 2>>"$LOG") || return 1
  IFS='|' read -r DOWNLOAD UPLOAD PING SERVER SPONSOR <<< "$parsed"
  [[ "$DOWNLOAD" =~ ^[0-9]+([.][0-9]+)?$ && "$UPLOAD" =~ ^[0-9]+([.][0-9]+)?$ && "$PING" =~ ^[0-9]+([.][0-9]+)?$ ]] || return 1
  PARSED="$parsed"
}

PARSED=""
for attempt in 1 2 3; do
  if RESULT=$(run_speedtest) && parse_result "$RESULT"; then break; fi
  echo "[$DATE] Invalid speed test result on attempt $attempt" >> "$LOG"
  sleep $((attempt * 5))
done
if [[ -z "$PARSED" && -x "$OOKLA_BIN" && -x "$LEGACY_BIN" ]]; then
  RESULT=$(timeout 150 "$LEGACY_BIN" --json --secure 2>>"$LOG") && parse_result "$RESULT"
fi
if [[ -z "$PARSED" ]]; then
  echo "[$DATE] Speed test failed after retries" >> "$LOG"
  exit 1
fi

AUTH_LIST=$(gog --no-input auth list --plain 2>>"$LOG")
if [ $? -ne 0 ]; then
  echo "[$DATE] Failed to read gog token store (non-interactive auth failed)" >> "$LOG"
  exit 1
fi

echo "$AUTH_LIST" | awk '{print $1}' | grep -Fxq "$GOG_ACCOUNT"
if [ $? -ne 0 ]; then
  echo "[$DATE] gog account not found in token store: $GOG_ACCOUNT" >> "$LOG"
  exit 1
fi

gog --no-input -a "$GOG_ACCOUNT" sheets append "$SHEET_ID" "$SHEET_RANGE" \
  "$DATE|$PARSED"

if [ $? -eq 0 ]; then
  exec 9>/tmp/kip-claw-git.lock
  flock -w 120 9 || exit 1
  git -C "$KIP_CLAW_REPO" diff --cached --quiet || exit 1
  python3 {{HOME}}/bin/network-speedtest-export-core.py \
    "$KIP_CLAW_JSON" "$DATE" "$DOWNLOAD" "$UPLOAD" "$PING" "$SERVER" "$SPONSOR"

  if [ $? -ne 0 ]; then
    echo "[$DATE] Failed: could not export JSON for kip-claw" >> "$LOG"
    exit 1
  fi

  if [ ! -x "$PRETTIER" ]; then
    echo "[$DATE] Failed: repo-local Prettier is unavailable at $PRETTIER" >> "$LOG"
    exit 1
  fi

  if ! (
    cd "$KIP_CLAW_REPO"
    "$PRETTIER" --write static/data/speedTests.json
  ) >> "$LOG" 2>&1; then
    echo "[$DATE] Failed: prettier formatting for speedTests.json" >> "$LOG"
    exit 1
  fi

  git -C "$KIP_CLAW_REPO" add static/data/speedTests.json

  if ! git -C "$KIP_CLAW_REPO" diff --cached --quiet; then
    if ! git -C "$KIP_CLAW_REPO" commit --no-verify -m "chore: update speed test data" >> "$LOG" 2>&1; then
      echo "[$DATE] Failed: git commit for speedTests.json" >> "$LOG"
      exit 1
    fi

    if ! timeout 120s git -C "$KIP_CLAW_REPO" pull --rebase --autostash origin main >> "$LOG" 2>&1; then
      echo "[$DATE] Failed: git pull --rebase for kip-claw" >> "$LOG"
      exit 1
    fi

    if ! timeout 120s git -C "$KIP_CLAW_REPO" push origin main >> "$LOG" 2>&1; then
      echo "[$DATE] Failed: git push origin main for kip-claw" >> "$LOG"
      exit 1
    fi

    echo "[$DATE] Published speedTests.json to kip-claw/main" >> "$LOG"
  else
    echo "[$DATE] No speedTests.json changes to commit" >> "$LOG"
  fi

  echo "[$DATE] Logged — Down: ${DOWNLOAD} Mbps, Up: ${UPLOAD} Mbps, Ping: ${PING}ms" >> "$LOG"
else
  echo "[$DATE] Failed to write to sheet" >> "$LOG"
  exit 1
fi

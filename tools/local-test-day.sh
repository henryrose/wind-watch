#!/usr/bin/env bash
# Local test day (wind-watch half; text2sail has its own tools/local-test-day.sh). SIGNOFF-2026-12-12 "Local test day".
#
#   tools/local-test-day.sh [--no-check] [--no-sims] [--serve] [--pause] [--port N] [--out DIR]
#
# 1. Every suite: server (pnpm test, typecheck), WindCore (swift test), web (web/tools/local-test-day.sh --no-serve:
#    node --test + fixture and site checks), unless --no-check.
# 2. Builds the iPhone and watch apps for the simulators, boots iPhone 18 Pro + Apple Watch Series 12 (46mm), and
#    opens every screen in sequence with fixture data (WW_FIXTURE, WW_SCREEN, WW_PAGE, WW_SAILS, WW_NEXT_SAIL,
#    WW_STATE, …), one screenshot each into --out (default .local-test-day/<time>/, git-ignored). --pause waits for
#    Enter after each screen so you can poke at it. --no-sims skips this step.
# 3. Prints the checklist: every dossier's "Local test day" section (docs/capabilities/*.md).
# 4. --serve then serves the repo on :8080 (or --port) with the web URLs, until Ctrl-C. Without it the script exits 0.
#
# Exit status: non-zero when a suite, a build or a screen launch fails. Nothing here deploys or talks to text2sail.
set -euo pipefail

CHECK=1
SIMS=1
SERVE=0
PAUSE=0
PORT=8080
OUT=""
while [ $# -gt 0 ]; do
  case "$1" in
    --no-check) CHECK=0 ;;
    --no-sims) SIMS=0 ;;
    --serve) SERVE=1 ;;
    --pause) PAUSE=1 ;;
    --port) PORT="$2"; shift ;;
    --out) OUT="$2"; shift ;;
    -h|--help) sed -n '2,16p' "$0"; exit 0 ;;
    *) echo "unknown option: $1" >&2; exit 2 ;;
  esac
  shift
done

ROOT=$(cd "$(dirname "$0")/.." && pwd)
cd "$ROOT"
NODE24="$HOME/.nvm/versions/node/v24.13.0/bin"
[ -d "$NODE24" ] && export PATH="$NODE24:$PATH"
step() { printf '\n\033[1m== %s\033[0m\n' "$*"; }

# ---------------------------------------------------------------------------------------------------------------
# 1. Suites

if [ "$CHECK" = 1 ]; then
  command -v pnpm >/dev/null || { echo "pnpm not found (Node 24 + pnpm needed)" >&2; exit 1; }
  step "server: pnpm test && pnpm typecheck"
  (cd server && pnpm test && pnpm typecheck)
  step "WindCore: swift test"
  (cd apple/WindCore && swift test)
  step "web: tests, fixtures, site chrome"
  web/tools/local-test-day.sh --no-serve
  step "Text to Sail copy in step with the web page"
  tools/sync-t2s-copy.sh --check
fi

# ---------------------------------------------------------------------------------------------------------------
# 2. Simulators

udid_for() { # first available device with exactly this name
  xcrun simctl list devices available -j | python3 -c '
import json, sys
name = sys.argv[1]
for devs in json.load(sys.stdin)["devices"].values():
    for d in devs:
        if d["name"] == name and d.get("isAvailable", True):
            print(d["udid"]); sys.exit(0)
sys.exit(1)' "$1"
}

boot() { xcrun simctl boot "$1" 2>/dev/null || true; xcrun simctl bootstatus "$1" -b >/dev/null; }

# Launches the app with KEY=VALUE pairs, waits for the first frame (~7 s compiles a gradient), screenshots.
shoot() { # udid bundle name wait KEY=VALUE...
  local udid=$1 bundle=$2 name=$3 wait=$4; shift 4
  local envs=()
  for kv in "$@"; do envs+=("SIMCTL_CHILD_$kv"); done
  xcrun simctl terminate "$udid" "$bundle" 2>/dev/null || true
  env "${envs[@]}" xcrun simctl launch "$udid" "$bundle" >/dev/null
  sleep "$wait"
  xcrun simctl io "$udid" screenshot "$OUT/$name.png" >/dev/null 2>&1
  printf '  %-28s %s\n' "$name" "$*"
  if [ "$PAUSE" = 1 ]; then read -r -p "    Enter for the next screen… " _; fi
}

if [ "$SIMS" = 1 ]; then
  OUT=${OUT:-"$ROOT/.local-test-day/$(date +%Y%m%d-%H%M%S)"}
  mkdir -p "$OUT"
  PHONE=$(udid_for "iPhone 18 Pro") || { echo "no iPhone 18 Pro simulator" >&2; exit 1; }
  WATCH=$(udid_for "Apple Watch Series 12 (46mm)") || { echo "no Apple Watch Series 12 (46mm) simulator" >&2; exit 1; }

  step "build: iPhone + watch (simulator, unsigned)"
  apple/build.sh ios
  apple/build.sh watch
  PRODUCTS="$ROOT/apple/build/DerivedData/Build/Products"
  PHONE_APP="$PRODUCTS/Debug-iphonesimulator/WindWatch.app"
  WATCH_APP="$PRODUCTS/Debug-watchsimulator/WindWatchWatch.app"
  PHONE_ID=$(/usr/libexec/PlistBuddy -c "Print CFBundleIdentifier" "$PHONE_APP/Info.plist")
  WATCH_ID=$(/usr/libexec/PlistBuddy -c "Print CFBundleIdentifier" "$WATCH_APP/Info.plist")

  step "boot + install (iPhone $PHONE, watch $WATCH)"
  boot "$PHONE"; boot "$WATCH"
  xcrun simctl install "$PHONE" "$PHONE_APP"
  xcrun simctl install "$WATCH" "$WATCH_APP"
  open -a Simulator || true

  F=WW_FIXTURE=1
  W=9  # seconds per screen
  step "iPhone screens → $OUT"
  shoot "$PHONE" "$PHONE_ID" phone-main $W $F
  shoot "$PHONE" "$PHONE_ID" phone-main-stale $W $F WW_STATE=stale
  shoot "$PHONE" "$PHONE_ID" phone-main-offline $W $F WW_STATE=offline
  shoot "$PHONE" "$PHONE_ID" phone-main-7d $W $F WW_RANGE=7d
  shoot "$PHONE" "$PHONE_ID" phone-landscape $W $F WW_LANDSCAPE=1
  shoot "$PHONE" "$PHONE_ID" phone-run-label $W $F WW_POPOVER=run
  shoot "$PHONE" "$PHONE_ID" phone-nudge $W $F WW_NUDGE=1
  shoot "$PHONE" "$PHONE_ID" phone-menu $W $F WW_SCREEN=menu WW_SAILS=3 WW_NEXT_SAIL=thu
  shoot "$PHONE" "$PHONE_ID" phone-menu-account $W $F WW_SCREEN=menu WW_SHEET=menu-large WW_SAILS=3 WW_SAILS_ACCOUNT=signedin
  shoot "$PHONE" "$PHONE_ID" phone-locations $W $F WW_SCREEN=location WW_LOCATIONS=4
  shoot "$PHONE" "$PHONE_ID" phone-about $W $F WW_SCREEN=about
  shoot "$PHONE" "$PHONE_ID" phone-text2sail $W $F WW_SCREEN=text2sail WW_NEXT_SAIL=thu
  shoot "$PHONE" "$PHONE_ID" phone-text2sail-none $W $F WW_SCREEN=text2sail WW_NEXT_SAIL=none
  shoot "$PHONE" "$PHONE_ID" phone-replays $W $F WW_SCREEN=replays WW_SAILS=7
  shoot "$PHONE" "$PHONE_ID" phone-replays-empty $W $F WW_SCREEN=replays-empty
  shoot "$PHONE" "$PHONE_ID" phone-replays-sync $W $F WW_SCREEN=replays WW_SAILS=3 WW_SYNC=syncing
  shoot "$PHONE" "$PHONE_ID" phone-replay $W $F WW_SCREEN=replay WW_SAILS=3 WW_SAIL=0
  shoot "$PHONE" "$PHONE_ID" phone-replay-playing $W $F WW_SCREEN=replay WW_SAILS=3 WW_REPLAY=playing
  shoot "$PHONE" "$PHONE_ID" phone-replay-edit $W $F WW_SCREEN=replay WW_SAILS=3 WW_SHEET=edit
  shoot "$PHONE" "$PHONE_ID" phone-import $W $F WW_SCREEN=import
  shoot "$PHONE" "$PHONE_ID" phone-signin $W $F WW_SCREEN=replay WW_SAILS=3 WW_SAILS_ACCOUNT=none WW_SHEET=signin
  shoot "$PHONE" "$PHONE_ID" phone-signin-code $W $F WW_SCREEN=replay WW_SAILS=3 WW_SAILS_ACCOUNT=none WW_SHEET=signin WW_SIGNIN_STEP=code
  shoot "$PHONE" "$PHONE_ID" phone-link-row $W $F WW_SCREEN=replay WW_SAILS=3 WW_SAILS_ACCOUNT=signedin WW_SAILS_LINK=7Q2K
  shoot "$PHONE" "$PHONE_ID" phone-link-replay 11 $F WW_SAILS=3 WW_OPEN_URL=https://wind.watch/r/7Q2K
  shoot "$PHONE" "$PHONE_ID" phone-link-location 12 $F WW_LOCATIONS=1 WW_OPEN_URL=https://wind.watch/l/48.1455,-122.7570
  shoot "$PHONE" "$PHONE_ID" phone-ax3 $W $F WW_TYPE_SIZE=ax3

  step "watch screens → $OUT"
  shoot "$WATCH" "$WATCH_ID" watch-strip $W $F WW_PAGE=strip
  shoot "$WATCH" "$WATCH_ID" watch-now $W $F WW_PAGE=now
  shoot "$WATCH" "$WATCH_ID" watch-settings $W $F WW_PAGE=settings
  shoot "$WATCH" "$WATCH_ID" watch-complications $W $F WW_PAGE=complications
  shoot "$WATCH" "$WATCH_ID" watch-stale $W $F WW_PAGE=strip WW_STATE=stale
  shoot "$WATCH" "$WATCH_ID" watch-record-idle $W $F WW_PAGE=record WW_STATE=idle
  shoot "$WATCH" "$WATCH_ID" watch-record-recording $W $F WW_PAGE=record WW_STATE=recording
  shoot "$WATCH" "$WATCH_ID" watch-record-paused $W $F WW_PAGE=record WW_STATE=paused
  shoot "$WATCH" "$WATCH_ID" watch-record-stopped $W $F WW_PAGE=record WW_STATE=stopped
  shoot "$WATCH" "$WATCH_ID" watch-record-synced $W $F WW_PAGE=record WW_STATE=synced
  xcrun simctl terminate "$PHONE" "$PHONE_ID" 2>/dev/null || true
  xcrun simctl terminate "$WATCH" "$WATCH_ID" 2>/dev/null || true
  echo "  $(ls "$OUT" | wc -l | tr -d ' ') screenshots in $OUT"
fi

# ---------------------------------------------------------------------------------------------------------------
# 3. Checklist

step "Checklist (each dossier's \"Local test day\")"
for f in docs/capabilities/*.md; do
  section=$(awk '/^## Local test day/{p=1; next} /^## /{p=0} p' "$f" | sed '/^[[:space:]]*$/d')
  [ -n "$section" ] || continue
  printf '\n\033[1m%s\033[0m\n%s\n' "$(basename "$f" .md)" "$section"
done
cat <<'MORE'

app-awareness / replays-share (device; no dossier section)
- Messages → tap https://wind.watch/r/7Q2K → the app opens the replay (needs the signed build + deployed AASA).
- Get a link on a sail → SMS code autofills → wind.watch/r/<id> → Unshare… → the page 404s within a minute.
MORE

# ---------------------------------------------------------------------------------------------------------------
# 4. Web

if [ "$SERVE" = 1 ]; then
  exec env PORT="$PORT" web/tools/local-test-day.sh --serve-only
fi
printf '\nDone. Web: tools/local-test-day.sh --no-check --no-sims --serve (or web/tools/local-test-day.sh).\n'

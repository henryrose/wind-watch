#!/bin/sh
# Local test day, web part. The whole day is tools/local-test-day.sh (every suite, the simulators, the checklist);
# it calls this with --no-serve, and with --serve-only for its --serve.
#   web/tools/local-test-day.sh            web tests + fixture check, then serve the repo on :8080 and print the URLs
#   web/tools/local-test-day.sh --no-serve web tests + fixture check only (exit status = theirs)
#   web/tools/local-test-day.sh --serve-only  skip the checks, just serve
#   PORT=9000 web/tools/local-test-day.sh  another port
# Nothing here talks to text2sail or the Worker: the static sails are the fallback the pages show without the API,
# and fixtures/t2s/ holds the API bodies the server and web tests use.
set -eu
ROOT=$(cd "$(dirname "$0")/../.." && pwd)
PORT=${PORT:-8080}
NVM_NODE="$HOME/.nvm/versions/node/v24.13.0/bin"
[ -d "$NVM_NODE" ] && PATH="$NVM_NODE:$PATH"

if [ "${1:-}" != "--serve-only" ]; then
  echo "== web: node --test"
  (cd "$ROOT/web" && node --test)
  echo "== fixtures/t2s up to date"
  node "$ROOT/web/tools/t2s-fixtures.mjs" --check
  echo "== site chrome up to date"
  node "$ROOT/web/tools/build-site.mjs" --check
fi

[ "${1:-}" = "--no-serve" ] && exit 0

cat <<URLS

Serving $ROOT on http://localhost:$PORT (Ctrl-C to stop). Open:
  http://localhost:$PORT/web/?fixture=1&state=fresh     forecast, reference payload
  http://localhost:$PORT/web/replays/?fixture=1         Sail Replays list, static sails (no API)
  http://localhost:$PORT/web/r/7Q2K/                    a share page (static sail)
  http://localhost:$PORT/web/text2sail/                 Text to Sail
  http://localhost:$PORT/web/text2sail/?fixture=1       Text to Sail with the next-sail line (&next=none hides it)
  http://localhost:$PORT/web/?fixture=1&state=fresh&now=2026-10-22T17:30:00Z   a 2 h sailable nudge
API bodies for the text2sail reads: fixtures/t2s/{next-sail,replays-list,replay-7Q2K}.json

URLS
cd "$ROOT" && exec python3 -m http.server "$PORT"

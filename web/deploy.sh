#!/usr/bin/env bash
# Deploy the web page to the Cloudflare Pages project wind-watch-web (https://wind.watch).
# Builds a clean dist dir (the page, 404.html, _headers, the generated .well-known/apple-app-site-association, /compare, Sail Replays (/replays, /r/<id>, sails/), _redirects, the _worker.js/ directory, and the fixture payloads for ?fixture=1)
# and uploads it with the Worker's wrangler. Needs `wrangler login` (see server/README.md).
set -euo pipefail

repo="$(cd "$(dirname "$0")/.." && pwd)"
dist="$(mktemp -d)"
trap 'rm -rf "$dist"' EXIT

cd "$repo/web"
cp -R index.html 404.html app.js compare.html compare-page.js config.js styles.css site.css privacy.html _redirects _headers _worker.js lib icons text2sail \
  replays.css replays.js replay-page.js replays r sails "$dist/"
rm -f "$dist/sails/manifest.json"   # build input, not served
# Universal links (app-awareness): the AASA names this Mac's team id and bundle prefix, so it is generated here, never
# committed. WW_TEAM_ID / WW_BUNDLE_PREFIX from the environment win; otherwise apple/Config/Local.xcconfig. A failure stops the deploy.
if [[ -n "${WW_TEAM_ID:-}" && -n "${WW_BUNDLE_PREFIX:-}" ]]; then
  node "$repo/web/tools/build-aasa.mjs" "$WW_TEAM_ID" "$WW_BUNDLE_PREFIX" "$dist"
else
  node "$repo/web/tools/build-aasa.mjs" --from-xcconfig "$repo/apple/Config/Local.xcconfig" "$dist"
fi
mkdir -p "$dist/fixtures/compare"
cp "$repo/fixtures/payload-reference.json" "$dist/fixtures/"
cp "$repo/fixtures/compare/"payload-*.json "$dist/fixtures/compare/"
# The Pages worker imports lib/ modules; wrangler bundles _worker.js/ on its own, so copy them in (tools/worker-dist.mjs)
node "$repo/web/tools/worker-dist.mjs" "$dist"
# One ?v=<id> on every local .js/.css URL, so new HTML never runs with a cached old script (tools/version-assets.mjs).
# After worker-dist: it also tells the copied worker the id (_worker.js/version.js)
node "$repo/web/tools/version-assets.mjs" "$dist"

cd "$repo/server"
pnpm exec wrangler pages deploy "$dist" --project-name wind-watch-web --branch main --commit-dirty=true "$@"

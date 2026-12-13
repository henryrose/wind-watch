#!/usr/bin/env bash
# Deploy the web page to the Cloudflare Pages project wind-watch-web (https://wind.watch).
# Builds a clean dist dir (the page, /compare, Sail Replays (/replays, /r/<id>, sails/), _redirects, the _worker.js/ directory, and the fixture payloads for ?fixture=1)
# and uploads it with the Worker's wrangler. Needs `wrangler login` (see server/README.md).
set -euo pipefail

repo="$(cd "$(dirname "$0")/.." && pwd)"
dist="$(mktemp -d)"
trap 'rm -rf "$dist"' EXIT

cd "$repo/web"
cp -R index.html app.js compare.html compare-page.js config.js styles.css site.css privacy.html _redirects _worker.js lib icons text2sail \
  replays.css replays.js replay-page.js replays r sails "$dist/"
rm -f "$dist/sails/manifest.json"   # build input, not served
mkdir -p "$dist/fixtures/compare"
cp "$repo/fixtures/payload-reference.json" "$dist/fixtures/"
cp "$repo/fixtures/compare/"payload-*.json "$dist/fixtures/compare/"
# The Pages worker imports lib/ modules; wrangler bundles _worker.js/ on its own, so copy them in (tools/worker-dist.mjs)
node "$repo/web/tools/worker-dist.mjs" "$dist"
# One ?v=<id> on every local .js/.css URL, so new HTML never runs with a cached old script (tools/version-assets.mjs)
node "$repo/web/tools/version-assets.mjs" "$dist"

cd "$repo/server"
pnpm exec wrangler pages deploy "$dist" --project-name wind-watch-web --branch main --commit-dirty=true "$@"

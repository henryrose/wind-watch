#!/usr/bin/env bash
# Deploy the web page to the Cloudflare Pages project wind-watch-web (https://wind.watch).
# Builds a clean dist dir (the page, _redirects, _worker.js, and the reference payload for ?fixture=1)
# and uploads it with the Worker's wrangler. Needs `wrangler login` (see server/README.md).
set -euo pipefail

repo="$(cd "$(dirname "$0")/.." && pwd)"
dist="$(mktemp -d)"
trap 'rm -rf "$dist"' EXIT

cd "$repo/web"
cp -R index.html app.js config.js styles.css privacy.html _redirects _worker.js lib icons "$dist/"
mkdir -p "$dist/fixtures"
cp "$repo/fixtures/payload-reference.json" "$dist/fixtures/"

cd "$repo/server"
pnpm exec wrangler pages deploy "$dist" --project-name wind-watch-web --branch main --commit-dirty=true "$@"

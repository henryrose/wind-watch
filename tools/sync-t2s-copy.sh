#!/bin/sh
# Copy web/text2sail/index.html into the WindCore test resources. TextToSailCopyTests compares the iPhone's
# Text to Sail strings (Copy.TextToSail) with this copy; run this after editing the web page, then fix any
# string the test reports (docs/capabilities/text-to-sail-subscribe.md §4). `--check` exits 1 when stale.
set -e
root=$(cd "$(dirname "$0")/.." && pwd)
src="$root/web/text2sail/index.html"
dst="$root/apple/WindCore/Tests/WindCoreTests/Resources/text2sail-index.html"
if [ "$1" = "--check" ]; then
  cmp -s "$src" "$dst" || { echo "stale: run tools/sync-t2s-copy.sh" >&2; exit 1; }
  echo "text2sail copy up to date"
  exit 0
fi
cp "$src" "$dst"
echo "copied $src -> $dst"

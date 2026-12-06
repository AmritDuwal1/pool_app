#!/usr/bin/env bash
# One command for every App Store / Google Play asset.
#
#   tool/store/make_store_assets.sh            # capture on simulators, then build
#   tool/store/make_store_assets.sh --build    # rebuild from existing captures only
#
# Capturing needs the local server on port 8000 (the app signs in as a fresh
# guest there, not on production). Output goes to store/out/; captions and
# frame choices live in tool/store/shots.json.
set -euo pipefail
cd "$(dirname "$0")/../.."

PHONE="${PHONE:-iPhone 17 Pro Max}"
TABLET="${TABLET:-iPad Pro 13-inch (M5)}"

if [[ "${1:-}" != "--build" ]]; then
  curl -s -o /dev/null --max-time 3 http://127.0.0.1:8000/ || { echo "Start the server on port 8000 first."; exit 1; }
  python3 tool/store/capture.py --device "$PHONE" --out store/raw/phone
  python3 tool/store/capture.py --device "$TABLET" --out store/raw/tablet
fi
python3 tool/store/build.py
echo "Done: $(pwd)/store/out"

#!/usr/bin/env bash
set -uo pipefail

REPO_DIR="${AGENTIC_REPO_DIR:-$HOME/repos/agentic}"
SYNC_SCRIPT="$HOME/.gemini/config/hooks/sync-install.sh"

if [ ! -d "$REPO_DIR/.git" ] || [ ! -x "$SYNC_SCRIPT" ]; then
  printf '{}\n'
  exit 0
fi

out=$(cd "$REPO_DIR" && "$SYNC_SCRIPT" --check --agy 2>&1)
rc=$?
if [ "$rc" -ne 0 ] && [ -n "$out" ]; then
  python3 -c 'import json,sys; print(json.dumps({"injectSteps":[{"systemMessage":{"systemMessage":sys.argv[1]}}]}))' \
    "agentic Antigravity install drift detected:\n$out"
else
  printf '{}\n'
fi

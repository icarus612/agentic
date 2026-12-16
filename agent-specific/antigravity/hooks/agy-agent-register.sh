#!/usr/bin/env bash
set -uo pipefail

RUN_DIR=""; CONV_ID=""; ROLE=""; LANE=""
while [ $# -gt 0 ]; do
  case "$1" in
    --run-dir) RUN_DIR="${2:-}"; shift 2 ;;
    --id) CONV_ID="${2:-}"; shift 2 ;;
    --type) ROLE="${2:-}"; shift 2 ;;
    --lane) LANE="${2:-}"; shift 2 ;;
    *) echo "agy-agent-register: unknown arg: $1" >&2; exit 2 ;;
  esac
done

case "$ROLE" in
  planner|builder|coder|contract-tester|documenter|committee) ;;
  *) echo "agy-agent-register: invalid --type '$ROLE'" >&2; exit 2 ;;
esac

if [ -z "$RUN_DIR" ] || [ -z "$CONV_ID" ]; then
  echo "usage: agy-agent-register.sh --run-dir <abs> --id <conversation-id> --type <role> [--lane l<n>]" >&2
  exit 2
fi

if [[ ! "$CONV_ID" =~ ^[A-Za-z0-9][A-Za-z0-9._-]{0,127}$ ]] || [[ "$CONV_ID" == *..* ]]; then
  echo "agy-agent-register: invalid --id '$CONV_ID'" >&2
  exit 2
fi

python3 - "$RUN_DIR" "$CONV_ID" "$ROLE" "$LANE" <<'PY'
import json, os, sys
run_dir, conv_id, role, lane = sys.argv[1:5]
reg_path = os.path.join(run_dir, "lanes", "agy-agents.json")
os.makedirs(os.path.dirname(reg_path), exist_ok=True)
try:
    with open(reg_path, encoding="utf-8") as fh:
        data = json.load(fh)
    if not isinstance(data, dict):
        data = {}
except (OSError, ValueError):
    data = {}
data[conv_id] = role
tmp = f"{reg_path}.tmp.{os.getpid()}"
with open(tmp, "w", encoding="utf-8") as fh:
    json.dump(data, fh, indent=2)
os.replace(tmp, reg_path)

cache_root = os.environ.get("XDG_CACHE_HOME") or os.path.expanduser("~/.cache")
cache_dir = os.path.join(cache_root, "agy-hooks", "agents")
os.makedirs(cache_dir, exist_ok=True)
cache_path = os.path.join(cache_dir, conv_id + ".json")
tmp = f"{cache_path}.tmp.{os.getpid()}"
with open(tmp, "w", encoding="utf-8") as fh:
    json.dump({"role": role, "runDir": os.path.abspath(run_dir), "lane": lane}, fh)
os.replace(tmp, cache_path)
PY

if [ -n "$LANE" ]; then
  SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
  BIND="$SCRIPT_DIR/lane-bind.sh"
  [ -x "$BIND" ] || BIND="$HOME/.gemini/config/hooks/lane-bind.sh"
  if [ ! -x "$BIND" ]; then
    echo "agy-agent-register: lane-bind.sh not executable at $SCRIPT_DIR/lane-bind.sh or $HOME/.gemini/config/hooks/lane-bind.sh; lane '$LANE' not bound" >&2
    exit 1
  fi
  "$BIND" "$RUN_DIR" "$LANE" "$CONV_ID"
  bind_rc=$?
  if [ "$bind_rc" -ne 0 ]; then
    echo "agy-agent-register: lane-bind.sh failed (exit $bind_rc) for lane '$LANE'" >&2
    exit "$bind_rc"
  fi
fi

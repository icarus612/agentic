#!/usr/bin/env bash
# install-caveman.sh [--dry-run]: install the Caveman CLI via pnpm unwired. Exit 0 ok, 1 failed, 2 usage, 3 preflight skip.
set -uo pipefail

err() { echo "install-caveman: $*" >&2; exit 1; }
skip() { echo "install-caveman: SKIPPED — $*"; exit 3; }

dry=0
while [ $# -gt 0 ]; do
  case "$1" in
    --dry-run) dry=1; shift ;;
    *) echo "install-caveman: unknown argument: $1 (usage: install-caveman.sh [--dry-run])" >&2; exit 2 ;;
  esac
done

command -v node >/dev/null 2>&1 || skip "node not found (install Node.js >= 22.13)"
node_version=$(node -p process.versions.node 2>/dev/null) || skip "cannot read node version (install Node.js >= 22.13)"
node_major=${node_version%%.*}
node_rest=${node_version#*.}
node_minor=${node_rest%%.*}
case "$node_major$node_minor" in
  ''|*[!0-9]*) skip "unparsable node version '$node_version' (install Node.js >= 22.13)" ;;
esac
if [ "$node_major" -lt 22 ] || { [ "$node_major" -eq 22 ] && [ "$node_minor" -lt 13 ]; }; then
  skip "node $node_version is older than 22.13 (upgrade Node.js to >= 22.13)"
fi
command -v pnpm >/dev/null 2>&1 || skip "pnpm not found (install pnpm)"
pnpm_bin=$(pnpm bin -g 2>/dev/null) || skip "pnpm global bin dir is not set up (run: pnpm setup)"

caveman_state_dir="${CAVEMAN_HOME:-$HOME/.caveman}"
settings="$HOME/.claude/settings.json"

caveman_present() {
  command -v caveman >/dev/null 2>&1 && caveman --version >/dev/null 2>&1
}

setup_ran() {
  [ -f "$caveman_state_dir/cloud.json" ] || return 1
  python3 -c '
import json, sys
try:
    data = json.load(open(sys.argv[1]))
except Exception:
    sys.exit(1)
sys.exit(0 if isinstance(data, dict) and isinstance(data.get("modules"), dict) else 1)
' "$caveman_state_dir/cloud.json"
}

if [ "$dry" = 1 ]; then
  caveman_present || echo "would run: pnpm add -g @caveman-ai/cli@latest"
  setup_ran || echo "would run: DO_NOT_TRACK=1 caveman setup --yes --skip routing --agents none"
  echo "would run: DO_NOT_TRACK=1 caveman telemetry off"
  echo "would run: env -u DO_NOT_TRACK -u CAVEMAN_TELEMETRY -u CI caveman telemetry status"
  exit 0
fi

installed=0
if ! caveman_present; then
  pnpm add -g @caveman-ai/cli@latest || err "pnpm add -g @caveman-ai/cli@latest failed"
  installed=1
fi

caveman_bin=$(command -v caveman 2>/dev/null || true)
if [ -z "$caveman_bin" ] && [ -x "$pnpm_bin/caveman" ]; then
  caveman_bin="$pnpm_bin/caveman"
fi
[ -n "$caveman_bin" ] || err "caveman not found on PATH or in $pnpm_bin after install (add the pnpm global bin dir to PATH: pnpm setup)"

setup_state=already
if ! setup_ran; then
  DO_NOT_TRACK=1 "$caveman_bin" setup --yes --skip routing --agents none || err "caveman setup failed"
  setup_state=ran
fi

DO_NOT_TRACK=1 "$caveman_bin" telemetry off || err "caveman telemetry off failed"
status_json=$(env -u DO_NOT_TRACK -u CAVEMAN_TELEMETRY -u CI "$caveman_bin" telemetry status) \
  || err "caveman telemetry status failed"
if ! observed=$(printf '%s' "$status_json" | python3 -c '
import json, sys
try:
    data = json.load(sys.stdin)
except Exception:
    print("unparsable/unparsable")
    sys.exit(1)
state, source = data.get("state"), data.get("source")
print("%s/%s" % (state, source))
sys.exit(0 if state == "off" and source == "config" else 1)
'); then
  echo "install-caveman: telemetry not off via config (observed state/source: $observed)" >&2
  exit 1
fi

if [ -f "$settings" ]; then
  found=$(python3 -c '
import json, sys
try:
    data = json.load(open(sys.argv[1]))
except Exception:
    print("UNPARSABLE")
    sys.exit(0)
if not isinstance(data, dict):
    sys.exit(0)
env = data.get("env")
env = env if isinstance(env, dict) else {}
for key in ("ANTHROPIC_BASE_URL", "_CLAUDE_CODE_ASSUME_FIRST_PARTY_BASE_URL", "ENABLE_TOOL_SEARCH"):
    if key in env:
        print("env." + key)
def walk(node):
    if isinstance(node, dict):
        for k, v in node.items():
            if k == "command" and isinstance(v, str) and "caveman" in v.lower():
                yield v
            else:
                yield from walk(v)
    elif isinstance(node, list):
        for item in node:
            yield from walk(item)
for cmd in walk(data.get("hooks")):
    print("hooks command: " + cmd)
' "$settings") || err "could not inspect $settings"
  if [ "$found" = "UNPARSABLE" ]; then
    echo "install-caveman: note: $settings is not valid JSON; skipping the no-wiring check"
  elif [ -n "$found" ]; then
    {
      echo "install-caveman: found Claude wiring in $settings:"
      printf '%s\n' "$found" | sed 's/^/  - /'
      echo "install-caveman: fix: run 'caveman disable claude'"
    } >&2
    exit 1
  fi
fi

if [ "$installed" = 1 ]; then install_state=installed; else install_state=present; fi
echo "CAVEMAN: $install_state · setup $setup_state · telemetry off (config) · agents unwired"

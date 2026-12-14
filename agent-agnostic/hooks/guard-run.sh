#!/usr/bin/env bash
# guard-run.sh <guard> [args...] — run a hook guard and record begin/end so guard-audit.sh can detect a guard killed by timeout.
guard="${1:?usage: guard-run.sh <guard> [args...]}"
shift

payload=$(cat)

json_field() {
  local key="$1"
  if command -v jq >/dev/null 2>&1; then
    jq -r --arg k "$key" '.[$k] // empty' <<<"$payload" 2>/dev/null
    return 0
  fi
  local re="\"$key\"[[:space:]]*:[[:space:]]*\"([^\"]*)\""
  [[ $payload =~ $re ]] && printf '%s' "${BASH_REMATCH[1]}"
  return 0
}

command_summary() {
  local summary=""
  if command -v jq >/dev/null 2>&1; then
    summary=$(jq -r '.tool_input.command // .tool_input.file_path // empty' <<<"$payload" 2>/dev/null)
  else
    local re='"(command|file_path)"[[:space:]]*:[[:space:]]*"([^"]*)"'
    [[ $payload =~ $re ]] && summary="${BASH_REMATCH[2]}"
  fi
  summary=${summary//$'\n'/ }
  summary=${summary//$'\t'/ }
  printf '%s' "${summary:0:200}"
}

run_guard() {
  if [[ -x $guard ]]; then
    "$guard" "$@"
  else
    bash "$guard" "$@"
  fi
}

tool_use_id=$(json_field tool_use_id)
if [[ -z $tool_use_id ]]; then
  run_guard "$@" <<<"$payload"
  exit $?
fi

session_id=$(json_field session_id)
root="${XDG_RUNTIME_DIR:-/tmp}/claude-guard-audit"
dir="$root/${session_id:-nosession}"
mkdir -p "$dir"
entry="$dir/$tool_use_id"
name=$(basename "$guard")

printf 'begin %s\t%s\n' "$name" "$(command_summary)" >>"$entry"
find "$root" -type f -mtime +0 -delete 2>/dev/null || true

out=$(mktemp)
err=$(mktemp)
child=""
cleanup() { rm -f "$out" "$err"; }
trap cleanup EXIT
trap '[[ -n $child ]] && kill "$child" 2>/dev/null; exit 143' TERM INT

run_guard "$@" <<<"$payload" >"$out" 2>"$err" &
child=$!
wait "$child"
code=$?

cat "$out"
cat "$err" >&2
printf 'end %s %s\n' "$name" "$code" >>"$entry"
exit "$code"

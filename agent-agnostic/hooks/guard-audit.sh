#!/usr/bin/env bash
# guard-audit.sh — report guards that began but never ended (killed by hook timeout, i.e. failed open).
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

tool_use_id=$(json_field tool_use_id)
session_id=$(json_field session_id)
dir="${XDG_RUNTIME_DIR:-/tmp}/claude-guard-audit/${session_id:-nosession}"
[[ -d $dir ]] || exit 0

if [[ -n $tool_use_id ]]; then
  files=("$dir/$tool_use_id")
else
  files=("$dir"/*)
fi

reported=0
for file in "${files[@]}"; do
  [[ -f $file && ${file##*/} != timeouts.log ]] || continue
  # A sweep without tool_use_id must not report guards still running in another agent of the session.
  [[ -z $tool_use_id && -n $(find "$file" -newermt "-${GUARD_AUDIT_GRACE_SECONDS:-120} seconds" 2>/dev/null) ]] && continue
  lines=()
  ended=" "
  while IFS= read -r line; do
    lines+=("$line")
    [[ $line == "end "* ]] || continue
    rest=${line#end }
    ended+="${rest%% *} "
  done <"$file"

  changed=0
  for i in "${!lines[@]}"; do
    line=${lines[i]}
    [[ $line == "begin "* ]] || continue
    rest=${line#begin }
    guard=${rest%%$'\t'*}
    command=""
    [[ $rest == *$'\t'* ]] && command=${rest#*$'\t'}
    [[ $ended == *" $guard "* ]] && continue

    msg="GUARD TIMED OUT: $guard did not finish for command: $command (guard failed open)"
    printf '{"systemMessage": "%s"}\n' "${msg//\"/\\\"}"
    printf '%s\n' "$msg" >&2
    printf '%s\t%s\t%s\n' "$(date -u +%Y-%m-%dT%H:%M:%SZ)" "$guard" "$command" >>"$dir/timeouts.log"
    lines[i]="reported $rest"
    changed=1
    reported=1
  done

  if ((changed)); then
    printf '%s\n' "${lines[@]}" >"$file"
  fi
done

((reported)) && exit 2
exit 0

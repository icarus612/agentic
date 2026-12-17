#!/usr/bin/env bash
set -uo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
SCRIPT="$REPO_ROOT/agent-agnostic/hooks/statusline.py"
SETTINGS="$REPO_ROOT/agent-specific/claude/settings.json"

PASS=0; FAIL=0
ok()   { PASS=$((PASS+1)); printf '  PASS  %s\n' "$1"; }
bad()  { FAIL=$((FAIL+1)); printf '  FAIL  %s\n       %s\n' "$1" "${2:-}"; }
check_eq() { [ "$2" = "$3" ] && ok "$1" || bad "$1" "expected '$3', got '$2'"; }
check_has() { [[ "$2" == *"$3"* ]] && ok "$1" || bad "$1" "expected substring '$3' in '$2'"; }

TMP=$(mktemp -d)
trap 'rm -rf "$TMP"' EXIT

NOW=1797200000

echo "statusline contract"

[ -x "$SCRIPT" ] && ok "statusline.py is executable" || bad "statusline.py is executable" "missing +x on $SCRIPT"

out=$(NO_COLOR=1 STATUSLINE_NOW="$NOW" python3 "$SCRIPT" <<EOF
{
  "model": {"display_name": "Opus 4.7"},
  "workspace": {"current_dir": "$TMP"},
  "context_window": {"used_percentage": 24.4},
  "rate_limits": {
    "five_hour": {"used_percentage": 45.2, "resets_at": $((NOW + 8100))},
    "seven_day": {"used_percentage": 14.0, "resets_at": $((NOW + 442800))}
  }
}
EOF
)
check_has "claude model" "$out" "Opus 4.7"
check_has "claude ctx" "$out" "ctx 24%"
check_has "claude 5h used + reset" "$out" "5h 45% (2h15m)"
check_has "claude 1w used + reset" "$out" "1w 14% (5d3h)"

out_rem=$(NO_COLOR=1 STATUSLINE_NOW="$NOW" STATUSLINE_QUOTA_MODE=remaining python3 "$SCRIPT" <<EOF
{
  "model": {"display_name": "Opus 4.7"},
  "rate_limits": {
    "five_hour": {"used_percentage": 45.0, "resets_at": $((NOW + 3600))},
    "seven_day": {"used_percentage": 14.0, "resets_at": $((NOW + 86400))}
  }
}
EOF
)
check_has "claude remaining mode 5h" "$out_rem" "5h 55% left (1h0m)"
check_has "claude remaining mode 1w" "$out_rem" "1w 86% left (1d0h)"

out_no_limits=$(NO_COLOR=1 STATUSLINE_NOW="$NOW" python3 "$SCRIPT" <<EOF
{
  "model": {"display_name": "Sonnet 4.6"},
  "context_window": {"used_percentage": 12}
}
EOF
)
check_eq "claude without rate_limits stacks usage row first, model second" "$out_no_limits" $'ctx 12%\nSonnet 4.6'

out_with_limits=$(NO_COLOR=1 STATUSLINE_NOW="$NOW" python3 "$SCRIPT" <<EOF
{
  "model": {"display_name": "Opus 4.7"},
  "workspace": {"current_dir": "$TMP"},
  "context_window": {"used_percentage": 24.4},
  "rate_limits": {
    "five_hour": {"used_percentage": 45.2, "resets_at": $((NOW + 8100))},
    "seven_day": {"used_percentage": 14.0, "resets_at": $((NOW + 442800))}
  }
}
EOF
)
first_line="${out_with_limits%%$'\n'*}"
[[ "$first_line" == ctx* ]] && ok "claude with rate_limits puts usage row (ctx) first" || bad "claude with rate_limits puts usage row (ctx) first" "first line: '$first_line'"

FAKE_AGY="$TMP/fake-agy"
cat > "$FAKE_AGY" <<'SH'
#!/usr/bin/env bash
cat <<'JSON'
{
  "status": "SUCCESS",
  "command": {
    "name": "usage",
    "data": {
      "groups": [
        {
          "name": "Gemini Models",
          "buckets": [
            {"id": "gemini-weekly", "window": "weekly", "remaining_fraction": 0.96, "reset_time": "2026-12-20T21:27:00Z"},
            {"id": "gemini-5h", "window": "5h", "remaining_fraction": 0.86, "reset_time": "2026-12-14T02:27:00Z"}
          ]
        },
        {
          "name": "Claude and GPT models",
          "buckets": [
            {"id": "3p-weekly", "window": "weekly", "remaining_fraction": 0.61, "reset_time": "2026-12-20T23:11:56Z"},
            {"id": "3p-5h", "window": "5h", "remaining_fraction": 0.23, "reset_time": "2026-12-14T04:11:56Z"}
          ]
        }
      ]
    }
  }
}
JSON
SH
chmod +x "$FAKE_AGY"

CACHE="$TMP/agy-usage.json"
AGY_NOW=1797209220

out_agy_gem=$(NO_COLOR=1 STATUSLINE_NOW="$AGY_NOW" STATUSLINE_AGY_CACHE="$CACHE" STATUSLINE_AGY_BIN="$FAKE_AGY" STATUSLINE_AGY_SYNC=1 python3 "$SCRIPT" <<'EOF'
{
  "product": "antigravity",
  "model": {"id": "gemini-4-neon", "display_name": "Gemini 4 Neon (High)"},
  "context_window": {"used_percentage": 31.2},
  "vcs": {"branch": "main", "dirty": true},
  "terminal_width": 120
}
EOF
)
[ -f "$CACHE" ] && ok "agy sync refresh populates cache" || bad "agy sync refresh populates cache" "cache missing"
check_has "agy gemini model" "$out_agy_gem" "Gemini 4 Neon (High)"
check_has "agy dirty branch" "$out_agy_gem" "main*"
check_has "agy ctx" "$out_agy_gem" "ctx 31%"
check_has "agy gemini 5h used" "$out_agy_gem" "5h 14% (1h40m)"
check_has "agy gemini 1w used" "$out_agy_gem" "1w 4% (6d20h)"
check_eq "agy stacks usage row first (ctx+5h+1w), model+branch second" "$out_agy_gem" $'ctx 31% │ 5h 14% (1h40m) │ 1w 4% (6d20h)\nGemini 4 Neon (High) │ main*'

out_agy_3p=$(NO_COLOR=1 STATUSLINE_NOW="$AGY_NOW" STATUSLINE_AGY_CACHE="$CACHE" STATUSLINE_AGY_TTL=9999 python3 "$SCRIPT" <<'EOF'
{
  "product": "antigravity",
  "model": {"id": "claude-opus-5.5", "display_name": "Claude Opus 5.5 (Low)"},
  "vcs": {"branch": "dev", "dirty": false},
  "terminal_width": 120
}
EOF
)
check_has "agy claude model selects 3p 5h" "$out_agy_3p" "5h 77%"
check_has "agy claude model selects 3p 1w" "$out_agy_3p" "1w 39%"

out_agy_all=$(NO_COLOR=1 STATUSLINE_NOW="$AGY_NOW" STATUSLINE_AGY_CACHE="$CACHE" STATUSLINE_AGY_TTL=9999 STATUSLINE_AGY_ALL_GROUPS=1 python3 "$SCRIPT" <<'EOF'
{
  "product": "antigravity",
  "model": {"display_name": "Gemini 4 Neon"},
  "terminal_width": 120
}
EOF
)
check_has "agy all groups shows G:5h" "$out_agy_all" "G:5h 14%"
check_has "agy all groups shows 3p:5h" "$out_agy_all" "3p:5h 77%"

out_compact=$(NO_COLOR=1 STATUSLINE_NOW="$AGY_NOW" STATUSLINE_AGY_CACHE="$CACHE" STATUSLINE_AGY_TTL=9999 python3 "$SCRIPT" <<'EOF'
{
  "product": "antigravity",
  "model": {"display_name": "Gemini 4 Neon"},
  "terminal_width": 70
}
EOF
)
check_eq "narrow terminal omits reset deltas on usage row (first), model second" "$out_compact" $'5h 14% │ 1w 4%\nGemini 4 Neon'

out_color=$(STATUSLINE_NOW="$NOW" python3 "$SCRIPT" <<EOF
{
  "rate_limits": {
    "five_hour": {"used_percentage": 85},
    "seven_day": {"used_percentage": 65}
  }
}
EOF
)
check_has "high usage colored red" "$out_color" $'\033[31m85%'
check_has "mid usage colored yellow" "$out_color" $'\033[33m65%'

out_bad=$(printf 'not-json' | NO_COLOR=1 python3 "$SCRIPT")
check_eq "malformed stdin exits cleanly with empty output" "$out_bad" ""

cmd=$(jq -r '.statusLine.command // ""' "$SETTINGS")
check_eq "claude settings.json wires statusLine.command" "$cmd" "~/.claude/hooks/statusline.py"

echo
echo "$PASS passed, $FAIL failed"
[ "$FAIL" -eq 0 ]

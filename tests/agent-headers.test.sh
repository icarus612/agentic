#!/usr/bin/env bash
# Contract test: rule triggers, skill headers and size limits that Antigravity enforces.

set -uo pipefail

REPO_ROOT="${AGENT_HEADERS_ROOT:-$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)}"
RULE_MAX=24000
ALWAYS_MAX=66000
SHARED_RULES=18

PASS=0; FAIL=0
ok()  { PASS=$((PASS+1)); printf '  PASS  %s\n' "$1"; }
bad() { FAIL=$((FAIL+1)); printf '  FAIL  %s\n       %s\n' "$1" "${2:-}"; }

echo "agent headers contract"

out=$(python3 -I - "$REPO_ROOT" <<'PY'
import glob, os, sys
import yaml

root = sys.argv[1]
TRIGGERS = {"always_on", "glob", "model_decision", "manual"}
rule_files = sorted(glob.glob(root + "/agent-agnostic/rules/*.md")
                    + glob.glob(root + "/agent-specific/antigravity/rules/*.md")
                    + glob.glob(root + "/agent-specific/claude/rules/*.md"))
skill_files = sorted(glob.glob(root + "/agent-specific/antigravity/skills/*/SKILL.md"))

def header(path):
    text = open(path, encoding="utf-8").read()
    if not text.startswith("---\n"):
        return None, None
    end = text.find("\n---\n", 3)
    if end < 0:
        return None, None
    raw = text[4:end]
    try:
        return yaml.safe_load(raw), raw
    except yaml.YAMLError as e:
        return "ERR:" + str(e).replace("\n", " "), raw

def emit(kind, name, detail=""):
    print("%s\t%s\t%s" % (kind, name, detail))

shared = [f for f in rule_files if "/agent-agnostic/" in f]
emit("COUNT", "shared", str(len(shared)))
always_total = 0
for f in rule_files:
    n = os.path.relpath(f, root)
    hdr, raw = header(f)
    if hdr is None:
        emit("TRIGGER", n, "no header")
        continue
    if isinstance(hdr, str):
        emit("TRIGGER", n, hdr)
        continue
    trig = hdr.get("trigger")
    if trig not in TRIGGERS:
        emit("TRIGGER", n, "invalid trigger %r" % (trig,))
    elif trig == "glob" and not isinstance(hdr.get("globs"), str):
        emit("TRIGGER", n, "glob trigger needs globs as one string")
    else:
        emit("TRIGGER", n, "ok")
    size = os.path.getsize(f)
    emit("SIZE", n, "ok" if size <= 24000 else "%d bytes" % size)
    if trig == "always_on":
        always_total += size
    for line in raw.split("\n"):
        if line.startswith("description:"):
            val = line[len("description:"):].strip()
            if ": " in val and val[:1] not in "\"'":
                emit("QUOTE", n, "unquoted colon-space in description")
    if "description" in hdr and not isinstance(hdr["description"], str):
        emit("QUOTE", n, "description is not a string")
emit("ALWAYS", "total", str(always_total))

for f in skill_files:
    n = os.path.relpath(f, root)
    hdr, raw = header(f)
    if not isinstance(hdr, dict):
        emit("SKILL", n, "no valid header")
        continue
    missing = [k for k in ("name", "description") if not (isinstance(hdr.get(k), str) and hdr[k].strip())]
    dirname = os.path.basename(os.path.dirname(f))
    if missing:
        emit("SKILL", n, "missing " + ",".join(missing))
    elif hdr["name"] != dirname:
        emit("SKILL", n, "name %r differs from folder" % hdr["name"])
    else:
        emit("SKILL", n, "ok")
PY
)
rc=$?
[ "$rc" -eq 0 ] && ok "header parser ran with a real YAML parser" || bad "header parser ran with a real YAML parser" "rc=$rc"

n_shared=$(printf '%s\n' "$out" | awk -F'\t' '$1=="COUNT"{print $3}')
[ "$n_shared" = "$SHARED_RULES" ] && ok "shared rule count is $SHARED_RULES" || bad "shared rule count is $SHARED_RULES" "found $n_shared"

check_kind() {
  local kind="$1" label="$2" total good
  total=$(printf '%s\n' "$out" | awk -F'\t' -v k="$kind" '$1==k' | wc -l)
  [ "$total" -gt 0 ] || { bad "$label: at least one file checked" "none found"; return; }
  while IFS=$'\t' read -r _ name detail; do
    if [ "$detail" = "ok" ]; then ok "$label: $name"; else bad "$label: $name" "$detail"; fi
  done < <(printf '%s\n' "$out" | awk -F'\t' -v k="$kind" '$1==k')
}

check_kind TRIGGER "valid rule trigger"
check_kind SIZE "rule size at most $RULE_MAX bytes"
check_kind SKILL "skill name and description"

quote_hits=$(printf '%s\n' "$out" | awk -F'\t' '$1=="QUOTE"{print $2": "$3}')
[ -z "$quote_hits" ] && ok "no unquoted description holds a colon and space" || bad "no unquoted description holds a colon and space" "$quote_hits"

always=$(printf '%s\n' "$out" | awk -F'\t' '$1=="ALWAYS"{print $3}')
[ -n "$always" ] && [ "$always" -le "$ALWAYS_MAX" ] && ok "always_on rules total $always bytes, at most $ALWAYS_MAX" \
  || bad "always_on rules total at most $ALWAYS_MAX bytes" "total=$always"

echo
echo "passed: $PASS  failed: $FAIL"
[ "$FAIL" -eq 0 ]

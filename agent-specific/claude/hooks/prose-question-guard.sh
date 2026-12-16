#!/usr/bin/env bash
# prose-question-guard.sh - Stop hook: blocks a turn ending on a prose question (backs ask-via-wizard).
set -uo pipefail

payload=$(cat 2>/dev/null || true)
[ -n "$payload" ] || exit 0
command -v python3 >/dev/null 2>&1 || exit 0

printf '%s' "$payload" | python3 -c '
import json, re, sys

def main():
    try:
        d = json.load(sys.stdin)
    except Exception:
        return
    if not isinstance(d, dict) or d.get("stop_hook_active") is True:
        return
    msg = d.get("last_assistant_message")
    if not isinstance(msg, str) or not msg.strip():
        return

    kept = []
    fence = None
    for line in msg.split("\n"):
        if fence is None:
            m = re.match(r"^\s*(`{3,}|~{3,})", line)
            if m:
                fence = m.group(1)
                continue
            kept.append(line)
        else:
            m = re.match(r"^\s*(`+|~+)\s*$", line)
            if m and m.group(1)[0] == fence[0] and len(m.group(1)) >= len(fence):
                fence = None
    text = "\n".join(l for l in kept if not re.match(r"^\s*>", l))
    text = re.sub(r"(`+)(.+?)\1", " ", text, flags=re.S)
    text = re.sub(r"\"[^\"]*\"", " ", text, flags=re.S)
    text = re.sub("“[^”]*”", " ", text, flags=re.S)
    text = re.sub(r"https?://\S+", " ", text)

    blocks = []
    for raw in re.split(r"\n\s*\n", text):
        lines = []
        for l in raw.split("\n"):
            if not l.strip() or re.match(r"^\s*#", l) or re.match(r"^\s*\|", l):
                continue
            if re.match(r"^\s*([-*_])(\s*\1){2,}\s*$", l):
                continue
            lines.append(l.strip())
        if lines:
            blocks.append(lines)
    if not blocks:
        return

    def is_list(lines):
        return re.match(r"^([-*+]|\d+[.)])\s", lines[0]) is not None

    zone = blocks[-1]
    if is_list(zone):
        if len(blocks) < 2:
            return
        zone = blocks[-2]
    flat = " ".join(zone).strip()
    if not flat.rstrip(")*_ \t").endswith("?"):
        return
    sentence = re.split(r"(?<=[.!?])\s+", flat.rstrip(")*_ \t"))[-1]

    exempt = False
    path = d.get("transcript_path")
    if isinstance(path, str) and path:
        try:
            with open(path, "r", encoding="utf-8", errors="replace") as fh:
                for raw in fh:
                    try:
                        e = json.loads(raw)
                    except Exception:
                        continue
                    if not isinstance(e, dict):
                        continue
                    m = e.get("message")
                    content = m.get("content") if isinstance(m, dict) else None
                    kind = e.get("type")
                    if kind == "user":
                        if isinstance(content, str):
                            real = True
                        elif isinstance(content, list):
                            real = any(isinstance(b, dict) and b.get("type") != "tool_result"
                                       for b in content)
                        else:
                            real = False
                        if real:
                            exempt = False
                    elif kind == "assistant" and isinstance(content, list):
                        for b in content:
                            if (isinstance(b, dict) and b.get("type") == "tool_use"
                                    and b.get("name") == "AskUserQuestion"):
                                exempt = True
        except Exception:
            exempt = False
    if exempt:
        return

    quoted = sentence if len(sentence) <= 200 else sentence[:197] + "..."
    sys.stderr.write(
        "prose-question-guard: your last message ends with a question asked in prose:\n\n"
        "  " + quoted + "\n\n"
        "Rule `ask-via-wizard`: put questions to the user through the AskUserQuestion tool.\n"
        "Re-ask now with AskUserQuestion, using the choices as its options. Do not restate\n"
        "the question in prose.\n")
    sys.exit(2)

try:
    main()
except Exception:
    sys.exit(0)
'
rc=$?
[ "$rc" = 2 ] && exit 2
exit 0

#!/usr/bin/env bash
# Denies a while/until loop whose condition or body runs pgrep with -f/--full: the pattern matches the loop's own shell command line, so the loop never ends. Quoted text and heredoc bodies are ignored.
set -uo pipefail

payload=$(cat 2>/dev/null || true)
[ -n "$payload" ] || exit 0

printf '%s' "$payload" | python3 -c '
import json, sys

try:
    d = json.load(sys.stdin)
except Exception:
    sys.exit(0)
if not isinstance(d, dict):
    sys.exit(0)
ti = d.get("tool_input")
cmd = ti.get("command") if isinstance(ti, dict) else ""
if not cmd or not isinstance(cmd, str):
    sys.exit(0)

OPS = ("&&", "||", "|&", ";;", "&", "|", ";", "(", ")")
QUOTED = "\0q"

def tokenize(text):
    toks, word, has = [], [], False
    pending = []
    i, n = 0, len(text)

    def flush():
        nonlocal word, has
        if has:
            toks.append("".join(word))
        word, has = [], False

    while i < n:
        c = text[i]
        if c == "\\" and i + 1 < n:
            word.append(text[i + 1]); has = True; i += 2
        elif c == "\x27":
            j = text.find("\x27", i + 1)
            i = n if j < 0 else j + 1
            word.append(QUOTED); has = True
        elif c == "\"":
            j = i + 1
            while j < n and text[j] != "\"":
                j += 2 if text[j] == "\\" else 1
            i = min(j + 1, n)
            word.append(QUOTED); has = True
        elif c == "#" and not has:
            while i < n and text[i] != "\n":
                i += 1
        elif c == "\n":
            flush(); toks.append(";"); i += 1
            while pending:
                delim, strip = pending.pop(0)
                while i < n:
                    j = text.find("\n", i)
                    line = text[i:] if j < 0 else text[i:j]
                    i = n if j < 0 else j + 1
                    if (line.lstrip("\t") if strip else line) == delim:
                        break
        elif c in " \t":
            flush(); i += 1
        elif text.startswith("<<", i) and not text.startswith("<<<", i):
            flush()
            i += 2
            strip = i < n and text[i] == "-"
            if strip:
                i += 1
            while i < n and text[i] in " \t":
                i += 1
            delim = []
            while i < n and text[i] not in " \t\n;&|()<>":
                if text[i] in "\x27\"\\":
                    i += 1
                    continue
                delim.append(text[i]); i += 1
            pending.append(("".join(delim), strip))
        else:
            for op in OPS:
                if text.startswith(op, i):
                    flush(); toks.append(op); i += len(op)
                    break
            else:
                word.append(c); has = True; i += 1
    flush()
    return toks

def full_flag(args):
    for a in args:
        if a in OPS or a == ";":
            return False
        if a == "--":
            return False
        if a == "--full":
            return True
        if a.startswith("-") and not a.startswith("--") and "f" in a[1:] and QUOTED not in a:
            return True
    return False

toks = tokenize(cmd)
loops = []
cmdpos = True
i = 0
while i < len(toks):
    t = toks[i]
    if t in OPS or t == ";":
        cmdpos = True
    elif cmdpos:
        if t in ("while", "until"):
            loops.append(True)
        elif t in ("for", "select"):
            loops.append(False)
            cmdpos = False
        elif t == "done":
            if loops:
                loops.pop()
            cmdpos = False
        elif t in ("do", "then", "else", "elif", "!", "{", "if", "time"):
            pass
        elif "=" in t and t.split("=", 1)[0].replace("_", "a").isalnum():
            pass
        else:
            cmdpos = False
            if t.rsplit("/", 1)[-1] == "pgrep" and any(loops):
                args = []
                j = i + 1
                while j < len(toks) and toks[j] not in OPS and toks[j] != ";":
                    args.append(toks[j]); j += 1
                if full_flag(args):
                    sys.stderr.write(
                        "BLOCKED: pgrep -f/--full inside a while/until loop never ends: the pattern also matches "
                        "the loop\x27s own shell command line, so pgrep always finds itself. Wait on a PID "
                        "(kill -0 <pid>), on a file the process writes, or use pgrep -x <name> (exact process name).\n"
                    )
                    sys.exit(2)
    i += 1
sys.exit(0)
'
exit $?

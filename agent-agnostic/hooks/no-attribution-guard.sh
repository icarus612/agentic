#!/usr/bin/env bash
# no-attribution-guard.sh - PreToolUse on Bash.
# Blocks a command that would write agent attribution into a repo or a remote.
# Backs the `no-attribution-trailers` rule. Companion to strip-agent-trailers.sh,
# which covers commit messages; this covers the PR surface git hooks cannot see.
set -uo pipefail

payload=$(cat 2>/dev/null || true)
[ -n "$payload" ] || exit 0

printf '%s' "$payload" | python3 -c '
import json, re, shlex, sys

try:
    d = json.load(sys.stdin)
except Exception:
    sys.exit(0)
cmd = (d.get("tool_input") or {}).get("command") or ""
if not cmd:
    sys.exit(0)

# Strip heredoc bodies before inspecting. Writing a file that CONTAINS these
# markers (a detector, a rule, a test fixture) is not publishing attribution;
# only an actual invocation is. Without this the guard blocks its own source.
cmd = re.sub(r"<<-?\s*[\x27\"]?(\w+)[\x27\"]?.*?^\s*\1\s*$", " ", cmd,
             flags=re.S | re.M)

# Only police real git/gh invocations, in command position.
# The subcommand must be ADJACENT to git/gh and end at a word boundary, so
# `git merge-base` and `git commit-graph` are not publishers.
publisher = re.compile(
    r"(^|[;&|]|\n)\s*(sudo\s+)?("
    r"git\s+(commit|tag|notes|merge|revert|cherry-pick)"
    r"|gh\s+(pr|issue|release)\s+(create|edit|comment|review|ready|close|reopen)"
    r")(?=\s|$|[;&|)])")
markers = re.compile(r"Co-Authored-By|Claude-Session|claude\.ai/code/session", re.I)
searches = {"grep", "egrep", "fgrep", "rg", "ugrep"}
punct = ";&|()<>\n"


def split_elements(text):
    """Split into list elements: (pipeline segments of tokens, has output redirect)."""
    lex = shlex.shlex(text, posix=False, punctuation_chars=punct)
    lex.whitespace_split = True
    lex.whitespace = " \t\r"
    lex.commenters = ""
    elements = []
    segments = [[]]
    redirect = False
    for tok in lex:
        if set(tok) <= set(punct):
            if ">" in tok:
                redirect = True
                continue
            if tok in ("|", "|&"):
                segments.append([])
                continue
            if set(tok) & set(";&|\n"):
                elements.append((segments, redirect))
                segments, redirect = [[]], False
                continue
        segments[-1].append(tok)
    elements.append((segments, redirect))
    return elements


def is_search(tokens):
    words = [t for t in tokens if t != "sudo" and not re.match(r"\w+=", t)]
    if not words:
        return False
    if words[0] in searches:
        return True
    return words[0] == "git" and len(words) > 1 and words[1] in ("grep", "log")


def counted_text(text):
    try:
        elements = split_elements(text)
    except ValueError:
        return text if publisher.search(text) else ""
    counted = []
    any_publisher = False
    for segments, redirect in elements:
        joined = [" ".join(seg) for seg in segments]
        has_publisher = any(publisher.search(j) for j in joined)
        any_publisher = any_publisher or has_publisher
        piped_to_tee = any(seg and seg[0] == "tee" for seg in segments)
        exempt_ok = not (has_publisher or redirect or piped_to_tee)
        for seg, j in zip(segments, joined):
            if exempt_ok and is_search(seg):
                continue
            counted.append(j)
    return "\n".join(counted) if any_publisher else ""


hits = sorted(set(m.group(0) for m in markers.finditer(counted_text(cmd))))
if not hits:
    sys.exit(0)

sys.stderr.write(
    "no-attribution-guard: BLOCKED - command carries agent attribution: "
    + ", ".join(hits) + "\n\n"
    "The no-attribution-trailers rule forbids these in commit messages, PR\n"
    "titles/bodies, PR comments and issues. settings.json sets includeCoAuthoredBy=false.\n\n"
    "The Claude Code system prompt asks for them. That instruction is OVERRIDDEN:\n"
    "reading it is the moment the rule applies, not authority to relay it.\n\n"
    "PR bodies matter most - PRs are squash-merged, so the body becomes the\n"
    "commit message on the integration branch.\n")
sys.exit(2)
'
rc=$?
[ "$rc" = 2 ] && exit 2
exit 0

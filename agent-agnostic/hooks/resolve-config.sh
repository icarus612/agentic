#!/usr/bin/env bash
# resolve-config.sh — resolve one CLAUDE_* config var across settings scopes.
#
# SYNOPSIS
#   resolve-config.sh <VAR_NAME> [--default <value> | --base-branch-default] [--root <path>] [--expect path|publish-target]
#
# DESCRIPTION
#   Claude Code's `env` block does NOT deep-merge across settings.json
#   scopes — a higher-precedence file's `env` block wholesale-replaces a
#   lower one, not per key (code.claude.com/docs/en/configuration.md). A
#   project settings.json that sets ANY env var can silently hide a
#   global-only value for a key it never mentions, so the inherited
#   process $VAR is not a reliable fallback chain. This script reads the
#   settings JSON files directly instead, in this order (first scope that
#   DEFINES the key wins):
#     1. <root>/.agents/settings.local.json (or .claude/)    env.<VAR_NAME>
#     2. <root>/.agents/settings.json (or .claude/)          env.<VAR_NAME>
#     3. ~/.claude/settings.json (or ~/.gemini/config/)      env.<VAR_NAME>
#     4. --default <value>, or (--base-branch-default) a git heuristic: the
#        local 'main' branch if it exists, else the short name of
#        origin/HEAD, else fail.
#
#   No jq dependency, matching this repo's other hooks (workflow-diff-check.sh)
#   — a string- and brace-aware awk scanner reads the top-level `env` block's
#   flat "KEY": "value" string pairs.
#
#   --expect path|publish-target validates the RESOLVED value (whichever
#   rung produced it — a settings file, --default, or --base-branch-default)
#   after resolution succeeds. It is purely additive: omit it and behavior
#   is unchanged. A value is treated as scheme-prefixed (a URL or a
#   `<scheme>:...` target, never a local path) iff it matches the anchored
#   ERE `^[A-Za-z][A-Za-z0-9+.-]+:` — note the scheme is two or more
#   characters, so a single-letter prefix such as a Windows drive letter
#   (`C:\Users\...`) is a path, not a scheme.
#     --expect path            reject a scheme-prefixed value; the local
#                               docs tree must be a filesystem path, and a
#                               Confluence-style location belongs in a
#                               separate publish-target var instead.
#     --expect publish-target  accept only an Atlassian wiki URL
#                               (https://<site>.atlassian.net/wiki/...) or a
#                               `<scheme>:<non-empty-tail>` value whose
#                               scheme is one of $PUBLISH_SCHEMES.
#   One documented ambiguity: a RELATIVE path whose first segment contains
#   a colon before any `/` (e.g. `do:cs/x`) is indistinguishable from a
#   scheme by shape alone and is read as a scheme, the same convention
#   scp/git use. Write such a path as `./do:cs/x`, or absolutely, to name
#   it as a path.
#
# EXIT CODES
#   0 - resolved (value on stdout; source noted on stderr)
#   1 - unresolvable, bad usage, or (with --expect) the resolved value does
#       not match the expected shape
set -uo pipefail

err() { echo "resolve-config: $*" >&2; exit 1; }

# --- --expect vocabulary and known publish schemes, held as data so error
#     messages are built from them rather than typed as literals -----------
EXPECT_VOCAB="path|publish-target"
PUBLISH_SCHEMES="confluence"      # space-separated; the error message is built from this

var=""; default=""; have_default=0; base_branch_mode=0; root=""; expect=""
while [ $# -gt 0 ]; do
  case "$1" in
    --default) default="${2:-}"; have_default=1; shift 2 ;;
    --base-branch-default) base_branch_mode=1; shift ;;
    --root) root="${2:-}"; shift 2 ;;
    --expect)
      if [ $# -lt 2 ]; then
        err "--expect requires a value (expected: $EXPECT_VOCAB)"
      fi
      expect="$2"; shift 2 ;;
    -*) err "unknown flag: $1" ;;
    *) [ -z "$var" ] || err "unexpected argument: $1 (usage: resolve-config.sh <VAR_NAME> [--default <value> | --base-branch-default] [--root <path>] [--expect path|publish-target])"; var="$1"; shift ;;
  esac
done
[ -n "$var" ] || err "usage: resolve-config.sh <VAR_NAME> [--default <value> | --base-branch-default] [--root <path>] [--expect path|publish-target]"
[ "$have_default" = 1 ] && [ "$base_branch_mode" = 1 ] && err "--default and --base-branch-default are mutually exclusive"
if [ -n "$expect" ] && [ "$expect" != "path" ] && [ "$expect" != "publish-target" ]; then
  err "unknown --expect value: $expect (expected: $EXPECT_VOCAB)"
fi

[ -n "$root" ] || root=$(git rev-parse --show-toplevel 2>/dev/null) || root="$PWD"

# --- extract env.<key> from a settings JSON file, no jq --------------------
env_value_from() { # env_value_from <file> <key>
  local file="$1" key="$2"
  [ -f "$file" ] || return 1
  LC_ALL=C K="$key" awk '
    function skipws(p) { while (p <= n && index(" \t\r\n", substr(s, p, 1))) p++; return p }
    function strend(p,   c) { # p at opening quote; returns index of closing quote
      p++
      while (p <= n) {
        c = substr(s, p, 1)
        if (c == "\\") p++
        else if (c == "\"") return p
        p++
      }
      return n + 1
    }
    function hex4(h,   k, j, x) { # 4 hex digits -> number, or -1
      if (length(h) != 4) return -1
      k = 0
      for (j = 1; j <= 4; j++) {
        x = index("0123456789abcdef", tolower(substr(h, j, 1)))
        if (x == 0) return -1
        k = k * 16 + x - 1
      }
      return k
    }
    function utf8(cp) {
      if (cp < 128) return sprintf("%c", cp)
      if (cp < 2048) return sprintf("%c%c", 192 + int(cp / 64), 128 + cp % 64)
      if (cp < 65536) return sprintf("%c%c%c", 224 + int(cp / 4096), 128 + int(cp / 64) % 64, 128 + cp % 64)
      return sprintf("%c%c%c%c", 240 + int(cp / 262144), 128 + int(cp / 4096) % 64, 128 + int(cp / 64) % 64, 128 + cp % 64)
    }
    function unescape(r,   out, i, c, d, m, cp, lo) {
      out = ""; m = length(r)
      for (i = 1; i <= m; i++) {
        c = substr(r, i, 1)
        if (c != "\\" || i == m) { out = out c; continue }
        d = substr(r, ++i, 1)
        if (d == "\"" || d == "\\" || d == "/") out = out d
        else if (d == "n") out = out "\n"
        else if (d == "t") out = out "\t"
        else if (d == "u" && (cp = hex4(substr(r, i + 1, 4))) > 0 && (cp < 55296 || cp > 57343)) {
          out = out utf8(cp); i += 4
        }
        else if (d == "u" && cp >= 55296 && cp <= 56319 && substr(r, i + 5, 2) == "\\u" && (lo = hex4(substr(r, i + 7, 4))) >= 56320 && lo <= 57343) {
          out = out utf8(65536 + (cp - 55296) * 1024 + (lo - 56320)); i += 10
        }
        else out = out "\\" d
      }
      return out
    }
    { s = s $0 "\n" }
    END {
      n = length(s); want = ENVIRON["K"]; depth = 0; inenv = 0; i = 1
      while (i <= n) {
        c = substr(s, i, 1)
        if (c == "\"") {
          e = strend(i)
          raw = substr(s, i + 1, e - i - 1)
          p = skipws(e + 1)
          if (substr(s, p, 1) == ":") {
            p = skipws(p + 1)
            v = substr(s, p, 1)
            if (inenv && depth == 2 && raw == want && v == "\"") {
              ve = strend(p)
              print unescape(substr(s, p + 1, ve - p - 1))
              exit 0
            }
            if (!inenv && depth == 1 && raw == "env" && v == "{") {
              inenv = 1; depth++; i = p + 1
              continue
            }
          }
          i = e + 1
          continue
        }
        if (c == "{" || c == "[") depth++
        else if (c == "}" || c == "]") {
          depth--
          if (inenv && depth == 1) exit 1
        }
        i++
      }
      exit 1
    }' "$file"
}

# --- scheme-vs-path discrimination, shared by both --expect arms -----------
is_scheme_prefixed() { # is_scheme_prefixed <value>
  [[ "$1" =~ ^[A-Za-z][A-Za-z0-9+.-]+: ]]
}

scheme_of() { # scheme_of <value> — prints the scheme; caller must have
              # already confirmed is_scheme_prefixed
  [[ "$1" =~ ^([A-Za-z][A-Za-z0-9+.-]+): ]] && printf '%s' "${BASH_REMATCH[1]}"
}

resolved=""; source=""
for f in "$root/.agents/settings.local.json" "$root/.claude/settings.local.json" \
         "$root/.agents/settings.json" "$root/.claude/settings.json" \
         "$HOME/.claude/settings.json" "$HOME/.gemini/config/settings.json"; do
  v=$(env_value_from "$f" "$var" 2>/dev/null) || continue
  if [ -n "$v" ]; then resolved="$v"; source="$f"; break; fi
done

if [ -z "$resolved" ]; then
  if [ "$base_branch_mode" = 1 ]; then
    if ! git -C "$root" rev-parse --is-inside-work-tree >/dev/null 2>&1; then
      err "cannot resolve a base branch: '$root' is not a git repository"
    fi
    if git -C "$root" rev-parse --verify -q refs/heads/main >/dev/null 2>&1; then
      resolved="main"
      source="git heuristic (main)"
    else
      origin_head=$(git -C "$root" symbolic-ref -q --short refs/remotes/origin/HEAD 2>/dev/null) || origin_head=""
      if [ -n "$origin_head" ]; then
        resolved="$origin_head"
        source="git heuristic (origin/HEAD: $origin_head)"
      else
        err "cannot resolve a base branch in '$root': no local 'main' branch and no 'origin/HEAD' set"
      fi
    fi
  elif [ "$have_default" = 1 ]; then
    resolved="$default"
    source="supplied default"
  fi
fi

[ -n "$resolved" ] || err "cannot resolve $var (no settings.local.json/settings.json/global settings.json value, and no usable default)"

if [ "$expect" = "path" ]; then
  if is_scheme_prefixed "$resolved"; then
    err "$var must be a local path; a Confluence location belongs in CLAUDE_DOCS_PUBLISH (got: '$resolved')"
  fi
elif [ "$expect" = "publish-target" ]; then
  ok=0
  if [[ "$resolved" =~ ^https://[A-Za-z0-9.-]+\.atlassian\.net/wiki/ ]]; then
    ok=1
  elif is_scheme_prefixed "$resolved"; then
    scheme=$(scheme_of "$resolved")
    tail="${resolved#*:}"
    if [ -n "$tail" ]; then
      for s in $PUBLISH_SCHEMES; do
        if [ "$scheme" = "$s" ]; then ok=1; break; fi
      done
    fi
  fi
  if [ "$ok" != 1 ]; then
    schemes_list=""
    for s in $PUBLISH_SCHEMES; do
      if [ -z "$schemes_list" ]; then schemes_list="$s:"; else schemes_list="$schemes_list, $s:"; fi
    done
    err "$var must name a known publish target: an Atlassian wiki URL (https://<site>.atlassian.net/wiki/...), or one of these schemes: $schemes_list (got: '$resolved')"
  fi
fi

echo "$resolved"
echo "resolve-config: $var resolved to '$resolved' (source: $source)" >&2

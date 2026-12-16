#!/usr/bin/env bash
# Sourced helper: flat_hooks <claude|agy> prints a new mktemp dir laid out like one tool's installed hooks/ folder.
# The caller removes the dir.

flat_hooks() {
  local tool="$1" repo specific dir
  repo="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
  case "$tool" in
    claude) specific="$repo/agent-specific/claude/hooks" ;;
    agy) specific="$repo/agent-specific/antigravity/hooks" ;;
    *) echo "flat_hooks: unknown tool '$tool'" >&2; return 1 ;;
  esac
  dir=$(mktemp -d) || return 1
  cp -R "$repo/agent-agnostic/hooks/." "$dir/" || return 1
  cp -R "$specific/." "$dir/" || return 1
  printf '%s\n' "$dir"
}

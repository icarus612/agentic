#!/usr/bin/env bash
set -uo pipefail

if ! command -v jq >/dev/null 2>&1; then
  echo '{"decision": "ask", "reason": "jq not installed"}'
  exit 0
fi

input=$(cat)

tool=$(printf '%s' "$input" | jq -r '.toolCall.name // .tool_name // empty')
cmd=$(printf '%s' "$input" | jq -r '.toolCall.args.CommandLine // .toolCall.arguments.CommandLine // .tool_arguments.CommandLine // empty')
cwd=$(printf '%s' "$input" | jq -r '.cwd // .toolCall.args.Cwd // .toolCall.arguments.Cwd // .tool_arguments.Cwd // empty')

case "$tool" in
  run_command|default_api:run_command) ;;
  *)
    echo '{"decision": "allow"}'
    exit 0
    ;;
esac

if [[ "$cmd" == "git clean -f"* ]] || \
   [[ "$cmd" == "git clean -fd"* ]] || \
   [[ "$cmd" == "git push --force"* ]] || \
   [[ "$cmd" == "git push --force-with-lease"* ]] || \
   [[ "$cmd" == "git push -f"* ]] || \
   [[ "$cmd" == "git branch --delete --force"* ]] || \
   [[ "$cmd" == "git config"* ]] || \
   [[ "$cmd" == "git remote"* ]] || \
   [[ "$cmd" == "git tag -d"* ]] || \
   [[ "$cmd" == "git tag --delete"* ]] || \
   [[ "$cmd" == "git rebase --abort"* ]] || \
   [[ "$cmd" == "git reflog expire"* ]] || \
   [[ "$cmd" == "git gc --prune"* ]] || \
   [[ "$cmd" == "git filter-branch"* ]] || \
   [[ "$cmd" == "git reset --mixed HEAD~"* ]] || \
   [[ "$cmd" == "git reset --soft HEAD~"* ]] || \
   [[ "$cmd" == "git submodule deinit"* ]] || \
   [[ "$cmd" == "git rm --cached"* ]] || \
   [[ "$cmd" == "git update-ref -d"* ]]; then
  echo '{"decision": "deny", "reason": "Command blocked by agy-permissions deny list"}'
  exit 0
fi

if [[ "$cmd" == "rm "* ]] || [[ "$cmd" == "rm" ]] || \
   [[ "$cmd" == "mv "* ]] || [[ "$cmd" == "mv" ]] || \
   [[ "$cmd" == "cp "* ]] || [[ "$cmd" == "cp" ]] || \
   [[ "$cmd" == "mkdir "* ]] || [[ "$cmd" == "mkdir" ]] || \
   [[ "$cmd" == "touch "* ]] || [[ "$cmd" == "touch" ]]; then
  if [[ "$cwd" == "$HOME/repos/"*/.worktrees/* ]] || [[ "$cwd" == "$HOME/repos/"*/.workflows/* ]]; then
    if [[ "$cmd" != *" /"* ]] && [[ "$cmd" != *"~/"* ]] && [[ "$cmd" != *"../"* ]]; then
      echo '{"decision": "allow"}'
      exit 0
    fi
  fi
fi

if [[ "$cmd" == "git push"* ]] || \
   [[ "$cmd" == "sed -i"* ]] || \
   [[ "$cmd" == "sed --in-place"* ]] || \
   [[ "$cmd" == "awk -i"* ]] || \
   [[ "$cmd" == "awk --in-place"* ]] || \
   [[ "$cmd" == "git worktree remove"* ]] || \
   [[ "$cmd" == "git branch -D"* ]] || \
   [[ "$cmd" == "git push origin --delete"* ]] || \
   [[ "$cmd" == "git push origin -d"* ]] || \
   [[ "$cmd" == "git push --delete"* ]] || \
   [[ "$cmd" == "git push -d"* ]]; then
  echo '{"decision": "ask"}'
  exit 0
fi

if [[ "$cmd" == "$HOME/.gemini/config/hooks/"* ]] || \
   [[ "$cmd" == "~/.gemini/config/hooks/"* ]] || \
   [[ "$cmd" == "$HOME/.claude/hooks/"* ]] || \
   [[ "$cmd" == "~/.claude/hooks/"* ]] || \
   [[ "$cmd" == "locate "* ]] || [[ "$cmd" == "locate" ]] || \
   [[ "$cmd" == "fd "* ]] || [[ "$cmd" == "fd" ]] || \
   [[ "$cmd" == "xargs "* ]] || [[ "$cmd" == "xargs" ]] || \
   [[ "$cmd" == "less "* ]] || [[ "$cmd" == "less" ]] || \
   [[ "$cmd" == "more "* ]] || [[ "$cmd" == "more" ]] || \
   [[ "$cmd" == "bat "* ]] || [[ "$cmd" == "bat" ]] || \
   [[ "$cmd" == "pnpm "* ]] || [[ "$cmd" == "pnpm" ]] || \
   [[ "$cmd" == "grep "* ]] || [[ "$cmd" == "grep" ]] || \
   [[ "$cmd" == "git "* ]] || [[ "$cmd" == "git" ]] || \
   [[ "$cmd" == "ls "* ]] || [[ "$cmd" == "ls" ]] || \
   [[ "$cmd" == "cat "* ]] || [[ "$cmd" == "cat" ]] || \
   [[ "$cmd" == "find "* ]] || [[ "$cmd" == "find" ]] || \
   [[ "$cmd" == "echo "* ]] || [[ "$cmd" == "echo" ]] || \
   [[ "$cmd" == "head "* ]] || [[ "$cmd" == "head" ]] || \
   [[ "$cmd" == "tail "* ]] || [[ "$cmd" == "tail" ]] || \
   [[ "$cmd" == "wc "* ]] || [[ "$cmd" == "wc" ]] || \
   [[ "$cmd" == "pwd"* ]] || \
   [[ "$cmd" == "which "* ]] || [[ "$cmd" == "which" ]] || \
   [[ "$cmd" == "file "* ]] || [[ "$cmd" == "file" ]] || \
   [[ "$cmd" == "stat "* ]] || [[ "$cmd" == "stat" ]] || \
   [[ "$cmd" == "tree "* ]] || [[ "$cmd" == "tree" ]] || \
   [[ "$cmd" == "du "* ]] || [[ "$cmd" == "du" ]] || \
   [[ "$cmd" == "df "* ]] || [[ "$cmd" == "df" ]] || \
   [[ "$cmd" == "sort "* ]] || [[ "$cmd" == "sort" ]] || \
   [[ "$cmd" == "uniq "* ]] || [[ "$cmd" == "uniq" ]] || \
   [[ "$cmd" == "cut "* ]] || [[ "$cmd" == "cut" ]] || \
   [[ "$cmd" == "diff "* ]] || [[ "$cmd" == "diff" ]] || \
   [[ "$cmd" == "realpath "* ]] || [[ "$cmd" == "realpath" ]] || \
   [[ "$cmd" == "dirname "* ]] || [[ "$cmd" == "dirname" ]] || \
   [[ "$cmd" == "basename "* ]] || [[ "$cmd" == "basename" ]] || \
   [[ "$cmd" == "printenv "* ]] || [[ "$cmd" == "printenv" ]] || \
   [[ "$cmd" == "rg "* ]] || [[ "$cmd" == "rg" ]] || \
   [[ "$cmd" == "sed "* ]] || [[ "$cmd" == "sed" ]] || \
   [[ "$cmd" == "awk "* ]] || [[ "$cmd" == "awk" ]] || \
   [[ "$cmd" == "docker ps"* ]] || \
   [[ "$cmd" == "kubectl get"* ]] || \
   [[ "$cmd" == "go test"* ]] || \
   [[ "$cmd" == "godot4 --headless"* ]] || \
   [[ "$cmd" == "godot4 --version" ]] || \
   [[ "$cmd" == "GODOT_BIN=godot4 libs/scripts/run_tests.sh"* ]] || \
   [[ "$cmd" == "python3 -m pytest"* ]] || \
   [[ "$cmd" == "cd "* ]] || [[ "$cmd" == "cd" ]] || \
   [[ "$cmd" == "pushd "* ]] || [[ "$cmd" == "pushd" ]] || \
   [[ "$cmd" == "popd "* ]] || [[ "$cmd" == "popd" ]] || \
   [[ "$cmd" == "jq "* ]] || [[ "$cmd" == "jq" ]] || \
   [[ "$cmd" == "node_modules/.bin/"* ]] || \
   [[ "$cmd" == "gh pr view"* ]] || \
   [[ "$cmd" == "gh pr diff"* ]] || \
   [[ "$cmd" == "gh pr list"* ]] || \
   [[ "$cmd" == "gh pr checks"* ]] || \
   [[ "$cmd" == "gh pr status"* ]] || \
   [[ "$cmd" == "gh issue view"* ]] || \
   [[ "$cmd" == "gh issue list"* ]] || \
   [[ "$cmd" == "gh run view"* ]] || \
   [[ "$cmd" == "gh run list"* ]] || \
   [[ "$cmd" == "gh repo view"* ]] || \
   [[ "$cmd" == "gh search"* ]] || \
   [[ "$cmd" == "gh auth status"* ]]; then
  echo '{"decision": "allow"}'
  exit 0
fi

echo '{"decision": "ask"}'

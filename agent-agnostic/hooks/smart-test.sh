#!/usr/bin/env bash
# smart-test.sh - Automatically run tests for files edited by Claude Code
#
# SYNOPSIS
#   PostToolUse hook that runs relevant tests when files are edited
#
# DESCRIPTION
#   When Claude edits a file, this hook intelligently runs associated tests:
#   - Focused tests for the specific file
#   - Package-level tests (with optional race detection)
#   - Full project tests (optional)
#   - Integration tests (if available)
#   - Configurable per-project via .claude-hooks-config.sh
#
# CONFIGURATION
#   CLAUDE_HOOKS_TEST_ON_EDIT - Enable/disable (default: true)
#   CLAUDE_HOOKS_TEST_MODES - Comma-separated: focused,package,all,integration
#   CLAUDE_HOOKS_ENABLE_RACE - Enable race detection (default: true)
#   CLAUDE_HOOKS_TEST_TIMEOUT - Per-run seconds before TERM then KILL (default: 300, 0 disables)
#   CLAUDE_HOOKS_TEST_KILL_GRACE - Seconds between TERM and KILL (default: 3)

set -euo pipefail

# Debug trap (disabled)
# trap 'echo "DEBUG: Error on line $LINENO" >&2' ERR

# Source common helpers
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "${SCRIPT_DIR}/common-helpers.sh"

# ============================================================================
# SETUP FUNCTIONS
# ============================================================================

# Some environments put a `go` on PATH that silently no-ops or segfaults
# instead of running the real toolchain (e.g. a broken snap wrapper). Detect
# that and, if broken, prepend a working install's bin dir onto PATH so both
# bare `go` and gotestsum (which execs `go` via PATH internally) pick it up.
# Probe stdout goes to a file, as run_contained's does: some wrappers go silent on file stdout.
probe_go_version() {
    local tmp rc=0 out
    tmp=$(mktemp) || return 1
    "$1" version >"$tmp" 2>/dev/null </dev/null || rc=$?
    out=$(cat "$tmp")
    rm -f "$tmp"
    [[ "$rc" -eq 0 ]] && [[ "$out" == go\ version* ]]
}

ensure_working_go_on_path() {
    if command -v go >/dev/null 2>&1; then
        if probe_go_version go; then
            return 0
        fi
    fi

    if [[ "${CLAUDE_HOOKS_DEBUG:-0}" == "1" ]]; then
        echo "DEBUG: 'go' on PATH is missing or broken (no 'go version' output); searching known install locations" >&2
    fi

    local candidate
    for candidate in /snap/go/current/bin/go /usr/local/go/bin/go /usr/lib/go/bin/go "$HOME/go/bin/go" "$HOME/.local/go/bin/go"; do
        if [[ -x "$candidate" ]]; then
            if probe_go_version "$candidate"; then
                export PATH="$(dirname "$candidate"):$PATH"
                if [[ "${CLAUDE_HOOKS_DEBUG:-0}" == "1" ]]; then
                    echo "DEBUG: Using working go binary: $candidate" >&2
                fi
                return 0
            fi
        fi
    done

    echo -e "${YELLOW}⚠️  No working 'go' binary found (PATH's go is broken and no fallback worked)${NC}" >&2
    return 1
}

# Set up the Go test command based on available tools
setup_go_test_command() {
    local base_cmd=""
    local race_flag=""

    ensure_working_go_on_path

    # Set up base command
    if command -v gotestsum >/dev/null 2>&1; then
        # Use gotestsum with dots format for clean output
        base_cmd="gotestsum --format dots --"
        if [[ "${CLAUDE_HOOKS_DEBUG:-0}" == "1" ]]; then
            echo "DEBUG: Found gotestsum at $(command -v gotestsum)" >&2
        fi
    else
        # Fall back to standard go test
        base_cmd="go test -v"
        if [[ "${CLAUDE_HOOKS_DEBUG:-0}" == "1" ]]; then
            echo "DEBUG: gotestsum not found, using go test" >&2
        fi
    fi
    
    # Add race detection if enabled
    if [[ "${CLAUDE_HOOKS_DEBUG:-0}" == "1" ]]; then
        echo "DEBUG: CLAUDE_HOOKS_ENABLE_RACE='${CLAUDE_HOOKS_ENABLE_RACE}'" >&2
    fi
    
    if [[ "${CLAUDE_HOOKS_ENABLE_RACE}" == "true" ]]; then
        race_flag=" -race"
        GO_TEST_CMD="$base_cmd$race_flag"
    else
        GO_TEST_CMD="$base_cmd"
    fi
    
    if [[ "${CLAUDE_HOOKS_DEBUG:-0}" == "1" ]]; then
        echo "DEBUG: GO_TEST_CMD='$GO_TEST_CMD'" >&2
    fi
}

# ============================================================================
# CONFIGURATION LOADING
# ============================================================================

load_config() {
    # Global defaults
    export CLAUDE_HOOKS_TEST_ON_EDIT="${CLAUDE_HOOKS_TEST_ON_EDIT:-true}"
    export CLAUDE_HOOKS_TEST_MODES="${CLAUDE_HOOKS_TEST_MODES:-focused}"
    export CLAUDE_HOOKS_ENABLE_RACE="${CLAUDE_HOOKS_ENABLE_RACE:-true}"
    export CLAUDE_HOOKS_TEST_VERBOSE="${CLAUDE_HOOKS_TEST_VERBOSE:-false}"
    export CLAUDE_HOOKS_TEST_TIMEOUT="${CLAUDE_HOOKS_TEST_TIMEOUT:-300}"
    export CLAUDE_HOOKS_TEST_KILL_GRACE="${CLAUDE_HOOKS_TEST_KILL_GRACE:-3}"
    if [[ ! "$CLAUDE_HOOKS_TEST_TIMEOUT" =~ ^[0-9]+$ ]]; then
        echo "smart-test: invalid CLAUDE_HOOKS_TEST_TIMEOUT '$CLAUDE_HOOKS_TEST_TIMEOUT', using 300" >&2
        export CLAUDE_HOOKS_TEST_TIMEOUT=300
    fi
    if [[ ! "$CLAUDE_HOOKS_TEST_KILL_GRACE" =~ ^[0-9]+$ ]]; then
        echo "smart-test: invalid CLAUDE_HOOKS_TEST_KILL_GRACE '$CLAUDE_HOOKS_TEST_KILL_GRACE', using 3" >&2
        export CLAUDE_HOOKS_TEST_KILL_GRACE=3
    fi

    # Load project config
    load_project_config
    
    # Quick exit if disabled
    if [[ "$CLAUDE_HOOKS_TEST_ON_EDIT" != "true" ]]; then
        echo "DEBUG: Test on edit disabled, exiting" >&2
        exit 0
    fi
}

# ============================================================================
# HOOK INPUT PARSING
# ============================================================================

# Check if we have input (hook mode) or running standalone (CLI mode)
CWD_FROM_PAYLOAD="$PWD"
if [ -t 0 ]; then
    # No input on stdin - CLI mode
    FILE_PATH="./..."
else
    # Read JSON input from stdin
    INPUT=$(cat)

    case "$INPUT" in
        \{*)
            # Extract relevant fields using flat regex to avoid jq dependency and handle AGY format
            _extract_field() {
                printf '%s' "$INPUT" | grep -oE "\"$1\"[[:space:]]*:[[:space:]]*\"([^\"\\\\]|\\\\.)*\"" \
                  | head -1 | sed -E "s/^\"$1\"[[:space:]]*:[[:space:]]*\"//; s/\"$//" \
                  | sed -E 's/\\(["\\/])/\1/g' || true
            }

            CWD_FROM_PAYLOAD=$(_extract_field cwd)
            [[ -n "$CWD_FROM_PAYLOAD" ]] || CWD_FROM_PAYLOAD="$PWD"

            TOOL_NAME=$(_extract_field tool_name)
            [ -n "$TOOL_NAME" ] || TOOL_NAME=$(_extract_field name)

            # Only process edit-related tools
            case "$TOOL_NAME" in
                Edit | Write | MultiEdit | write_to_file | *:write_to_file | replace_file_content | *:replace_file_content | multi_replace_file_content | *:multi_replace_file_content)
                    ;;
                *)
                    exit 0
                    ;;
            esac

            # Extract file path
            FILE_PATH=$(_extract_field file_path)
            [[ -n "$FILE_PATH" ]] || FILE_PATH=$(_extract_field TargetFile)
            [[ -n "$FILE_PATH" ]] || FILE_PATH=$(_extract_field target_file)
            [[ -n "$FILE_PATH" ]] || FILE_PATH=$(_extract_field notebook_path)
            [[ -n "$FILE_PATH" ]] || FILE_PATH=$(_extract_field path)

            # Skip if no file path
            [[ -z "$FILE_PATH" ]] && exit 0

            # Skip tests for hook files themselves
            if [[ "$FILE_PATH" =~ /.claude/hooks/.*\.sh$ ]] || [[ "$FILE_PATH" =~ /claude-code/hooks/.*\.sh$ ]] || [[ "$FILE_PATH" =~ /.gemini/config/hooks/.*\.sh$ ]]; then
                echo -e "${BLUE}[INFO]${NC} Skipping tests for hook file: $FILE_PATH" >&2
                exit 0
            fi
            ;;
        *)
            # Not JSON-shaped — treat as CLI mode (restores baseline fallback).
            FILE_PATH="./..."
            ;;
    esac

fi

# --- blind-role short-circuit -----------------------------------------------
# coder and contract-tester must never see this hook's suite output (the
# isolation breach this subphase exists to close) -- exit 0 before running
# anything. Absent/garbage marker or role -> today's behavior, unchanged
# (fail open): this is a courtesy skip, not a security boundary, so any
# resolution problem must fall through to running tests normally, never to
# a silent skip that looks like a pass.
smart_test_role() {
    local dir role
    dir=$(realpath -m -- "${1:-$PWD}" 2>/dev/null) || dir="${1:-$PWD}"
    while [ -n "$dir" ]; do
        if [ -f "$dir/.artifacts/dae-role" ]; then
            role=$(cat "$dir/.artifacts/dae-role" 2>/dev/null | tr -d '[:space:]') || role=""
            printf '%s\n' "$role"
            return 0
        fi
        [ "$dir" = "/" ] && break
        dir=$(dirname -- "$dir")
    done
    printf '\n'
    return 0
}

ROLE=$(smart_test_role "${CWD_FROM_PAYLOAD:-$PWD}")
case "$ROLE" in
    coder|contract-tester)
        echo "smart-test: role '$ROLE' is blind by design -- skipping (the builder runs the suite at its own join/e2e phases)." >&2
        exit 0
        ;;
esac

# Load configuration
load_config

# Initialize the test command after config is loaded
setup_go_test_command

# ============================================================================
# TEST EXCLUSION PATTERNS
# ============================================================================

should_skip_test_requirement() {
    local file="$1"
    local base=$(basename "$file")
    local dir=$(dirname "$file")
    
    # Files that typically don't have tests
    local skip_patterns=(
        "main.go"           # Entry points
        "doc.go"            # Package documentation
        "*_generated.go"    # Generated code
        "*_string.go"       # Stringer generated
        "*.pb.go"           # Protocol buffer generated
        "*.pb.gw.go"        # gRPC gateway generated
        "bindata.go"        # Embedded assets
        "migrations/*.go"   # Database migrations
    )
    
    # Check patterns
    for pattern in "${skip_patterns[@]}"; do
        if [[ "$base" == $pattern ]]; then
            return 0
        fi
    done
    
    # Skip if in specific directories
    if [[ "$dir" =~ /(vendor|testdata|examples|cmd/[^/]+|gen|generated|.gen)(/|$) ]]; then
        return 0
    fi
    
    # Skip if it's a test file itself (will be handled differently)
    if [[ "$file" =~ _test\.(go|py|js|ts)$ ]]; then
        return 0
    fi
    
    return 1
}

# ============================================================================
# TEST OUTPUT FORMATTING
# ============================================================================

format_test_output() {
    local output="$1"
    local test_type="$2"
    
    # If output is empty, say so
    if [[ -z "$output" ]]; then
        echo "(no output captured)"
        return
    fi
    
    # Show the full output - no truncation when tests fail
    echo "$output"
}

RUN_CONTAINED_PID=""
WATCHDOG_PID=""
RUN_CONTAINED_TMP=""

# kill_group_escalating <pgid>: TERM, wait up to the grace for the group to
# vanish, then KILL.
kill_group_escalating() {
    local pgid="$1" grace="${CLAUDE_HOOKS_TEST_KILL_GRACE:-3}" waited=0
    kill -TERM -- -"$pgid" 2>/dev/null || return 0
    while kill -0 -- -"$pgid" 2>/dev/null; do
        if [[ "$waited" -ge $((grace * 10)) ]]; then
            kill -KILL -- -"$pgid" 2>/dev/null || true
            return 0
        fi
        sleep 0.1
        waited=$((waited + 1))
    done
}

kill_contained_group() {
    local pid
    if [[ -n "$WATCHDOG_PID" ]]; then
        pid="$WATCHDOG_PID"
        WATCHDOG_PID=""
        kill -KILL -- -"$pid" 2>/dev/null || true
    fi
    if [[ -n "$RUN_CONTAINED_PID" ]]; then
        pid="$RUN_CONTAINED_PID"
        RUN_CONTAINED_PID=""
        kill_group_escalating "$pid"
    fi
    if [[ -n "$RUN_CONTAINED_TMP" ]]; then
        rm -f $RUN_CONTAINED_TMP
        RUN_CONTAINED_TMP=""
    fi
}

trap kill_contained_group EXIT
trap 'kill_contained_group; exit 143' TERM
trap 'kill_contained_group; exit 130' INT
trap 'kill_contained_group; exit 129' HUP

# run_contained <outvar> <dir> <cmd...>: run in its own process group, reap
# leftovers, store combined output in outvar, return the command's exit code.
# A watchdog (own process group) escalates TERM->KILL on timeout.
run_contained() {
    local outvar="$1" dir="$2" outfile flagfile rc=0 timeout out
    timeout="${CLAUDE_HOOKS_TEST_TIMEOUT:-300}"
    shift 2
    outfile=$(mktemp)
    flagfile=$(mktemp)
    rm -f "$flagfile"
    RUN_CONTAINED_TMP="$outfile $flagfile"
    set -m
    ( cd "$dir" && exec "$@" ) </dev/null >"$outfile" 2>&1 &
    RUN_CONTAINED_PID=$!
    if [[ "$timeout" -gt 0 ]]; then
        (
            sleep "$timeout"
            : >"$flagfile"
            kill_group_escalating "$RUN_CONTAINED_PID"
        ) </dev/null >/dev/null 2>&1 &
        WATCHDOG_PID=$!
    fi
    set +m
    wait "$RUN_CONTAINED_PID" || rc=$?
    if [[ -n "$WATCHDOG_PID" ]]; then
        kill -KILL -- -"$WATCHDOG_PID" 2>/dev/null || true
        WATCHDOG_PID=""
    fi
    kill_group_escalating "$RUN_CONTAINED_PID"
    RUN_CONTAINED_PID=""
    out="$(cat "$outfile")"
    if [[ -e "$flagfile" ]]; then
        out="smart-test: timed out after ${timeout}s (process group TERM→KILL)"$'\n'"$out"
        [[ "$rc" -ne 0 ]] || rc=124
    fi
    printf -v "$outvar" '%s' "$out"
    rm -f "$outfile" "$flagfile"
    RUN_CONTAINED_TMP=""
    return "$rc"
}

# ============================================================================
# TEST RUNNERS BY LANGUAGE
# ============================================================================

run_go_tests() {
    local target="$1"
    
    # Determine if target is a package path or a file
    local is_package_path=false
    local dir=""
    local base=""
    local test_file=""
    
    if [[ "$target" == "./..." ]] || [[ "$target" =~ ^\.(/|$) ]] || [[ ! "$target" =~ \.go$ ]]; then
        # It's a package path (like ./..., ., ./pkg, etc.)
        is_package_path=true
        dir="$target"
    else
        # It's a Go file
        dir=$(dirname "$target")
        base=$(basename "$target" .go)
        test_file="${dir}/${base}_test.go"
        
        # If this IS a test file, run it directly
        if [[ "$target" =~ _test\.go$ ]]; then
            echo -e "${BLUE}🧪 Running test file directly: $target${NC}" >&2
            local test_output run_dir="." run_arg="$target"
            local abs_dir mod_dir
            if [[ "$target" == /* ]]; then
                abs_dir=$(dirname "$target")
            else
                abs_dir="$CWD_FROM_PAYLOAD/$(dirname "$target")"
            fi
            local repo_top
            repo_top=$(git -C "$abs_dir" rev-parse --show-toplevel 2>/dev/null || true)
            mod_dir="$abs_dir"
            while [[ -n "$mod_dir" && ! -f "$mod_dir/go.mod" ]]; do
                [[ "$mod_dir" == "/" || "$mod_dir" == "." || "$mod_dir" == "$repo_top" ]] && { mod_dir=""; break; }
                mod_dir=$(dirname "$mod_dir")
            done
            if [[ -n "$mod_dir" ]]; then
                run_dir="$mod_dir"
                if [[ "$abs_dir" == "$mod_dir" ]]; then
                    run_arg="."
                else
                    run_arg="./${abs_dir#"$mod_dir"/}"
                fi
            fi
            if ! run_contained test_output "$run_dir" $GO_TEST_CMD "$run_arg"; then
                echo -e "${RED}❌ Tests failed in $target${NC}" >&2
                echo -e "\n${RED}Failed test output:${NC}" >&2
                format_test_output "$test_output" "go" >&2
                return 1
            fi
            echo -e "${GREEN}✅ Tests passed in $target${NC}" >&2
            return 0
        fi
    fi
    
    # Check if we should require tests (only for specific files, not package paths)
    local require_tests=false
    if [[ "$is_package_path" == "false" ]] && ! should_skip_test_requirement "$target"; then
        require_tests=true
    fi
    
    # Parse test modes
    IFS=',' read -ra TEST_MODES <<< "$CLAUDE_HOOKS_TEST_MODES"
    
    local failed=0
    local tests_run=0
    local test_file_exists=false
    
    [[ -f "$test_file" ]] && test_file_exists=true
    
    for mode in "${TEST_MODES[@]}"; do
        mode=$(echo "$mode" | xargs)  # Trim whitespace
        
        case "$mode" in
            "focused")
                # Focused tests only make sense for specific files
                if [[ "$is_package_path" == "false" ]]; then
                    if [[ "$test_file_exists" == "true" ]]; then
                        echo -e "${BLUE}🧪 Running focused tests for $base...${NC}" >&2
                        tests_run=$((tests_run + 1))
                        
                        local test_output
                        if ! run_contained test_output "." $GO_TEST_CMD -run "Test.*${base}" "$dir"; then
                            failed=1
                            echo -e "${RED}❌ Focused tests failed for $base${NC}" >&2
                            echo -e "\n${RED}Failed test output:${NC}" >&2
                            format_test_output "$test_output" "go" >&2
                            add_error "Focused tests failed for $base"
                        fi
                    elif [[ "$require_tests" == "true" ]]; then
                        echo -e "${RED}❌ Missing required test file: $test_file${NC}" >&2
                        echo -e "${YELLOW}📝 This file should have tests!${NC}" >&2
                        add_error "Missing required test file: $test_file"
                        return 2
                    fi
                fi
                ;;
            
            "package")
                local race_msg=""
                if [[ "${CLAUDE_HOOKS_ENABLE_RACE}" == "true" ]]; then
                    race_msg=" (with race detection)"
                fi
                echo -e "${BLUE}📦 Running package tests${race_msg} in $dir...${NC}" >&2
                tests_run=$((tests_run + 1))
                
                # Debug: show the actual command being run
                if [[ "${CLAUDE_HOOKS_DEBUG:-0}" == "1" ]]; then
                    echo "DEBUG: Running command: $GO_TEST_CMD -short \"$dir\"" >&2
                fi
                
                local test_output
                if ! run_contained test_output "." $GO_TEST_CMD -short "$dir"; then
                    failed=1
                    echo -e "${RED}❌ Package tests failed in $dir${NC}" >&2
                    echo -e "\n${RED}Failed test output:${NC}" >&2
                    format_test_output "$test_output" "go" >&2
                    add_error "Package tests failed in $dir"
                fi
                ;;
            
            "all")
                # Run all tests in the project
                local race_msg=""
                if [[ "${CLAUDE_HOOKS_ENABLE_RACE}" == "true" ]]; then
                    race_msg=" (with race detection)"
                fi
                echo -e "${BLUE}🌍 Running all project tests${race_msg}...${NC}" >&2
                tests_run=$((tests_run + 1))
                
                local test_output
                if ! run_contained test_output "." $GO_TEST_CMD -short "./..."; then
                    failed=1
                    echo -e "${RED}❌ Project tests failed${NC}" >&2
                    echo -e "\n${RED}Failed test output:${NC}" >&2
                    format_test_output "$test_output" "go" >&2
                    add_error "Project tests failed"
                fi
                ;;
                
            "integration")
                # Check if integration tests exist
                if go test -tags=integration -list . "$dir" >/dev/null 2>&1; then
                    echo -e "${BLUE}🔗 Running integration tests...${NC}" >&2
                    tests_run=$((tests_run + 1))
                    
                    local test_output
                    if ! run_contained test_output "." $GO_TEST_CMD -tags=integration "$dir"; then
                        failed=1
                        echo -e "${RED}❌ Integration tests failed${NC}" >&2
                        echo -e "\n${RED}Failed test output:${NC}" >&2
                        format_test_output "$test_output" "go" >&2
                        add_error "Integration tests failed"
                    fi
                fi
                ;;
        esac
    done
    
    # Summary
    if [[ $tests_run -eq 0 ]]; then
        if [[ "$require_tests" == "true" && "$test_file_exists" == "false" ]]; then
            echo -e "${RED}❌ No tests found for $target (tests required)${NC}" >&2
            add_error "No tests found for $target (tests required)"
            return 2
        elif [[ "$CLAUDE_HOOKS_TEST_VERBOSE" == "true" ]]; then
            echo -e "${YELLOW}⚠️  No tests run for $target${NC}" >&2
        fi
    elif [[ $failed -eq 0 ]]; then
        log_success "All tests passed for $target"
    fi
    
    return $failed
}

run_python_tests() {
    local file="$1"
    local dir=$(dirname "$file")
    local base=$(basename "$file" .py)
    
    # If this IS a test file, run it directly
    if [[ "$file" =~ (test_.*|.*_test)\.py$ ]]; then
        echo -e "${BLUE}🧪 Running test file directly: $file${NC}" >&2
        local test_output
        if command -v pytest >/dev/null 2>&1; then
            if ! run_contained test_output "." pytest -xvs "$file"; then
                echo -e "${RED}❌ Tests failed in $file${NC}" >&2
                echo -e "\n${RED}Failed test output:${NC}" >&2
                format_test_output "$test_output" "python" >&2
                return 1
            fi
        elif command -v python >/dev/null 2>&1; then
            if ! run_contained test_output "." python -m unittest "$file"; then
                echo -e "${RED}❌ Tests failed in $file${NC}" >&2
                echo -e "\n${RED}Failed test output:${NC}" >&2
                format_test_output "$test_output" "python" >&2
                return 1
            fi
        fi
        echo -e "${GREEN}✅ Tests passed in $file${NC}" >&2
        return 0
    fi
    
    # Check if we should require tests
    local require_tests=true
    # Python files that typically don't need tests
    if [[ "$base" =~ ^(__init__|__main__|setup|setup.py|conf|config|settings)$ ]]; then
        require_tests=false
    fi
    if [[ "$dir" =~ /(migrations|scripts|docs|examples)(/|$) ]]; then
        require_tests=false
    fi
    
    # Find test file
    local test_file=""
    local test_candidates=(
        "${dir}/test_${base}.py"
        "${dir}/${base}_test.py"
        "${dir}/tests/test_${base}.py"
        "${dir}/../tests/test_${base}.py"
    )
    
    for candidate in "${test_candidates[@]}"; do
        if [[ -f "$candidate" ]]; then
            test_file="$candidate"
            break
        fi
    done
    
    local failed=0
    local tests_run=0
    
    # Parse test modes
    IFS=',' read -ra TEST_MODES <<< "$CLAUDE_HOOKS_TEST_MODES"
    
    for mode in "${TEST_MODES[@]}"; do
        mode=$(echo "$mode" | xargs)
        
        case "$mode" in
            "focused")
                if [[ -n "$test_file" ]]; then
                    echo -e "${BLUE}🧪 Running focused tests for $base...${NC}" >&2
                    tests_run=$((tests_run + 1))
                    
                    local test_output
                    if command -v pytest >/dev/null 2>&1; then
                        if ! run_contained test_output "." pytest -xvs "$test_file" -k "$base"; then
                            failed=1
                            echo -e "${RED}❌ Focused tests failed for $base${NC}" >&2
                            echo -e "\n${RED}Failed test output:${NC}" >&2
                            format_test_output "$test_output" "python" >&2
                            add_error "Focused tests failed for $base"
                        fi
                    elif command -v python >/dev/null 2>&1; then
                        if ! run_contained test_output "." python -m unittest "$test_file"; then
                            failed=1
                            echo -e "${RED}❌ Focused tests failed for $base${NC}" >&2
                            echo -e "\n${RED}Failed test output:${NC}" >&2
                            format_test_output "$test_output" "python" >&2
                            add_error "Focused tests failed for $base"
                        fi
                    fi
                elif [[ "$require_tests" == "true" ]]; then
                    echo -e "${RED}❌ Missing required test file for: $file${NC}" >&2
                    echo -e "${YELLOW}📝 Expected one of: ${test_candidates[*]}${NC}" >&2
                    add_error "Missing required test file for: $file"
                    return 2
                fi
                ;;
                
            "package")
                echo -e "${BLUE}📦 Running package tests in $dir...${NC}" >&2
                tests_run=$((tests_run + 1))
                
                if command -v pytest >/dev/null 2>&1; then
                    local test_output
                    if ! run_contained test_output "." pytest -xvs "$dir"; then
                        failed=1
                        echo -e "${RED}❌ Package tests failed in $dir${NC}" >&2
                        echo -e "\n${RED}Failed test output:${NC}" >&2
                        format_test_output "$test_output" "python" >&2
                        add_error "Package tests failed in $dir"
                    fi
                fi
                ;;
        esac
    done
    
    # Summary
    if [[ $tests_run -eq 0 && "$require_tests" == "true" && -z "$test_file" ]]; then
        echo -e "${RED}❌ No tests found for $file (tests required)${NC}" >&2
        add_error "No tests found for $file (tests required)"
        return 2
    elif [[ $failed -eq 0 && $tests_run -gt 0 ]]; then
        log_success "All tests passed for $file"
    fi
    
    return $failed
}

# Nearest ancestor of <file> whose package.json has a real (non-orchestrator)
# test script. A root `turbo test` would parse a file path as a task name.
find_js_package_dir() {
    local candidate
    candidate=$(cd "$(dirname "$1")" 2>/dev/null && pwd) || return 0
    while [[ -n "$candidate" && "$candidate" != "/" ]]; do
        if [[ -f "$candidate/package.json" ]] \
           && jq -e '.scripts.test' "$candidate/package.json" >/dev/null 2>&1; then
            if ! jq -re '.scripts.test' "$candidate/package.json" \
                 | grep -qE '(^|[[:space:]/])(turbo|nx|lerna)([[:space:]]|$)'; then
                printf '%s\n' "$candidate"
                return 0
            fi
        fi
        candidate=$(dirname "$candidate")
    done
    return 0
}

# Invoke the local runner binary directly: a wrapper script like
# "pnpm run test:unit -- --run" swallows the file filter through its second `--`.
select_js_runner() {
    if [[ -x "$1/node_modules/.bin/vitest" ]]; then
        printf '%s\n' "node_modules/.bin/vitest run"
    elif [[ -x "$1/node_modules/.bin/jest" ]]; then
        printf '%s\n' "node_modules/.bin/jest"
    fi
}

select_js_related_runner() {
    if [[ -x "$1/node_modules/.bin/vitest" ]]; then
        printf '%s\n' "node_modules/.bin/vitest related --run"
    elif [[ -x "$1/node_modules/.bin/jest" ]]; then
        printf '%s\n' "node_modules/.bin/jest --findRelatedTests --passWithNoTests"
    fi
}

run_javascript_tests() {
    local file="$1"
    local dir=$(dirname "$file")
    local abs_dir
    if abs_dir=$(cd "$dir" 2>/dev/null && pwd); then
        dir="$abs_dir"
        file="$abs_dir/$(basename "$file")"
    fi
    # Pure parameter expansion, no sed: the old GNU-BRE \? is a literal '?' to
    # BSD sed (extension never stripped on macOS), and the unescaped (test|spec)
    # group never matched under any sed flavor.
    local base=$(basename "$file")
    case "$base" in
        *.ts|*.tsx|*.js|*.jsx) base=${base%.*} ;;
    esac
    base=${base%.test}
    base=${base%.spec}

    # Detect package manager (prefer pnpm)
    local pkg_manager="pnpm"
    if ! command -v pnpm >/dev/null 2>&1; then
        if command -v npm >/dev/null 2>&1; then
            pkg_manager="npm"
        else
            echo -e "${YELLOW}⚠️  No package manager found, skipping JS tests${NC}" >&2
            return 0
        fi
    fi

    local pkg_dir runner="" test_output
    pkg_dir=$(find_js_package_dir "$file")
    if [[ -n "$pkg_dir" ]]; then
        runner=$(select_js_runner "$pkg_dir")
    fi

    # If this IS a test file, run it directly
    if [[ "$file" =~ \.(test|spec)\.[tj]sx?$ ]]; then
        echo -e "${BLUE}🧪 Running test file directly: $file${NC}" >&2

        if [[ -n "$pkg_dir" ]]; then
            # vitest/jest resolve filters against their own root, not the repo root.
            local rel_file="${file#"$pkg_dir"/}"

            if [[ -n "$runner" ]]; then
                if ! run_contained test_output "$pkg_dir" $runner "$rel_file"; then
                    echo -e "${RED}❌ Tests failed in $file${NC}" >&2
                    echo -e "\n${RED}Failed test output:${NC}" >&2
                    format_test_output "$test_output" "javascript" >&2
                    return 1
                fi
                echo -e "${GREEN}✅ Tests passed in $file${NC}" >&2
                return 0
            fi

            if ! run_contained test_output "$pkg_dir" $pkg_manager test -- "$rel_file"; then
                echo -e "${RED}❌ Tests failed in $file${NC}" >&2
                echo -e "\n${RED}Failed test output:${NC}" >&2
                format_test_output "$test_output" "javascript" >&2
                return 1
            fi
        elif command -v jest >/dev/null 2>&1; then
            if ! run_contained test_output "." jest "$file"; then
                echo -e "${RED}❌ Tests failed in $file${NC}" >&2
                echo -e "\n${RED}Failed test output:${NC}" >&2
                format_test_output "$test_output" "javascript" >&2
                return 1
            fi
        fi
        echo -e "${GREEN}✅ Tests passed in $file${NC}" >&2
        return 0
    fi

    # Check if we should require tests
    local require_tests=true
    # JS/TS files that typically don't need tests
    if [[ "$base" =~ ^(index|main|app|config|setup|.*[.-]config)$ ]]; then
        require_tests=false
    fi
    if [[ "$dir" =~ /(dist|build|node_modules|coverage|docs|examples|scripts)(/|$) ]]; then
        require_tests=false
    fi
    # Skip declaration files
    if [[ "$file" =~ \.d\.ts$ ]]; then
        require_tests=false
    fi

    # Find test file
    local test_file="" candidate
    local test_candidates=(
        "${dir}/${base}.test.js"
        "${dir}/${base}.spec.js"
        "${dir}/${base}.test.ts"
        "${dir}/${base}.spec.ts"
        "${dir}/${base}.test.jsx"
        "${dir}/${base}.test.tsx"
        "${dir}/__tests__/${base}.test.js"
        "${dir}/__tests__/${base}.spec.js"
        "${dir}/__tests__/${base}.test.ts"
    )

    for candidate in "${test_candidates[@]}"; do
        if [[ -f "$candidate" ]]; then
            test_file="$candidate"
            break
        fi
    done

    local failed=0
    local tests_run=0

    if [[ -n "$pkg_dir" ]]; then
        # Parse test modes
        IFS=',' read -ra TEST_MODES <<< "$CLAUDE_HOOKS_TEST_MODES"

        for mode in "${TEST_MODES[@]}"; do
            mode=$(echo "$mode" | xargs)

            case "$mode" in
                "focused")
                    if [[ -n "$test_file" ]]; then
                        echo -e "${BLUE}🧪 Running focused tests for $base...${NC}" >&2
                        tests_run=$((tests_run + 1))

                        local rel_test="${test_file#"$pkg_dir"/}"
                        local focused_ok=true
                        if [[ -n "$runner" ]]; then
                            run_contained test_output "$pkg_dir" $runner "$rel_test" || focused_ok=false
                        else
                            run_contained test_output "$pkg_dir" $pkg_manager test -- "$rel_test" || focused_ok=false
                        fi
                        if [[ "$focused_ok" != "true" ]]; then
                            failed=1
                            echo -e "${RED}❌ Focused tests failed for $base${NC}" >&2
                            echo -e "\n${RED}Failed test output:${NC}" >&2
                            format_test_output "$test_output" "javascript" >&2
                            add_error "Focused tests failed for $base"
                        fi
                    elif [[ "$require_tests" == "true" ]]; then
                        echo -e "${RED}❌ Missing required test file for: $file${NC}" >&2
                        echo -e "${YELLOW}📝 Expected one of: ${test_candidates[*]}${NC}" >&2
                        add_error "Missing required test file for: $file"
                        return 2
                    fi
                    ;;

                "package")
                    local related_cmd=""
                    related_cmd=$(select_js_related_runner "$pkg_dir")
                    tests_run=$((tests_run + 1))

                    local package_ok=true
                    if [[ -n "$related_cmd" ]]; then
                        echo -e "${BLUE}📦 Running tests related to $file...${NC}" >&2
                        run_contained test_output "$pkg_dir" $related_cmd "$file" || package_ok=false
                    else
                        echo -e "${BLUE}📦 Running all package tests...${NC}" >&2
                        run_contained test_output "$pkg_dir" $pkg_manager test || package_ok=false
                    fi
                    if [[ "$package_ok" != "true" ]]; then
                        failed=1
                        echo -e "${RED}❌ Package tests failed${NC}" >&2
                        echo -e "\n${RED}Failed test output:${NC}" >&2
                        format_test_output "$test_output" "javascript" >&2
                        add_error "Package tests failed"
                    fi
                    ;;
            esac
        done
    elif [[ "$require_tests" == "true" && -z "$test_file" ]]; then
        echo -e "${RED}❌ No test runner configured and no tests found${NC}" >&2
        add_error "No test runner configured and no tests found"
        return 2
    fi

    # Summary
    if [[ $tests_run -eq 0 && "$require_tests" == "true" && -z "$test_file" ]]; then
        echo -e "${RED}❌ No tests found for $file (tests required)${NC}" >&2
        add_error "No tests found for $file (tests required)"
        return 2
    elif [[ $failed -eq 0 && $tests_run -gt 0 ]]; then
        log_success "All tests passed for $file"
    fi

    return $failed
}

# ============================================================================
# MAIN EXECUTION
# ============================================================================

# Prints python|node for an extensionless file whose shebang names that runtime
shebang_runtime() {
    local file="$1"
    local first_line=""
    [[ "$(basename "$file")" == *.* ]] && return 0
    [[ -f "$file" ]] || return 0
    IFS= read -r first_line < "$file" || true
    case "$first_line" in
        "#!"*python*) echo python ;;
        "#!"*node*) echo node ;;
    esac
}

# Determine file type and run appropriate tests
main() {
    # Print header
    print_test_header
    
    local failed=0
    
    # Language-specific test runners
    if [[ "$FILE_PATH" =~ \.go$ ]]; then
        # Specific Go file
        run_go_tests "$FILE_PATH" || failed=1
    elif [[ "$FILE_PATH" == "./..." ]] && [[ -f "go.mod" || -f "go.sum" ]]; then
        # Only run Go tests if it's actually a Go project
        run_go_tests "$FILE_PATH" || failed=1
    elif [[ "$FILE_PATH" =~ \.py$ ]]; then
        run_python_tests "$FILE_PATH" || failed=1
    elif [[ "$FILE_PATH" =~ \.[jt]sx?$ ]]; then
        run_javascript_tests "$FILE_PATH" || failed=1
    elif [[ -n "$(shebang_runtime "$FILE_PATH")" ]] && should_skip_test_requirement "$FILE_PATH"; then
        log_info "Skipping tests for $FILE_PATH (matches skip patterns)"
        exit 0
    elif [[ "$(shebang_runtime "$FILE_PATH")" == "python" ]]; then
        run_python_tests "$FILE_PATH" || failed=1
    elif [[ "$(shebang_runtime "$FILE_PATH")" == "node" ]]; then
        run_javascript_tests "$FILE_PATH" || failed=1
    else
        # No tests for this file type or not a recognized project
        log_info "No applicable tests for this context"
        exit 0
    fi
    
    if [[ $failed -ne 0 ]]; then
        exit_with_test_failure "$FILE_PATH"
    else
        exit_with_success_message "Tests pass. Continue with your task."
    fi
}

# Run main
main
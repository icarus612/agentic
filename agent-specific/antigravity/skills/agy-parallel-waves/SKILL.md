---
name: agy-parallel-waves
description: Antigravity-only run_workflow templates for parallel dae committee fan-out and builder coder/contract-tester packet waves. Invoked by the dae orchestrator, committee, or builder on Antigravity; never installed to Claude Code.
domain: universal
rules: [verify-dont-assume, run-artifacts]
model: sonnet
model-fallback: [gemini-pro]
---

# agy-parallel-waves

Runs `dae`'s two high-fan-out parallel stages natively through Antigravity's `run_workflow` (`parallel()` + `agent()`) while preserving `dae`'s git worktree layout (`workspace="inherit"`) and structural blindness between `coder` and `contract-tester`.

## When to use

- **`committee` fan-out (`rigor: med|high`)**: run N cold reviewers concurrently and collect their claim file paths.
- **`builder` packet wave**: run each packet's `coder` and `contract-tester` concurrently inside the builder's child worktree without either agent seeing the other's artifacts.

## How it works

1. **Committee fan-out**: invoke `run_workflow` with `ScriptPath` set to `~/.gemini/config/skills/agy-parallel-waves/scripts/committee_wave.py` and `Cwd` set to the parent worktree:
   ```json
   {
     "skill_path": "~/.gemini/config/skills/review-code/SKILL.md",
     "committee_dir": "/abs/path/to/.artifacts/committees/review-code",
     "brief": "Review diff against plan at ...",
     "count": 3,
     "model": "pro"
   }
   ```
   Each member writes `<committee_dir>/claims-c<n>.md` and returns its structured envelope (`status`, `artifacts`, `next`, `blockers`) for consolidation.
2. **Builder packet wave**: invoke `run_workflow` with `ScriptPath` set to `~/.gemini/config/skills/agy-parallel-waves/scripts/builder_packet_wave.py` and `Cwd` set to the builder's child worktree:
   ```json
   {
     "worktree": "/abs/path/to/.workflows/<name>-l1",
     "contract_path": "/abs/path/to/.artifacts/contracts/l1.md",
     "model": "inherit",
     "packets": [
       {
         "id": "p1",
         "title": "Core parser",
         "impl_files": ["src/parser.ts"],
         "test_files": ["tests/parser.test.ts"]
       }
     ]
   }
   ```
   For each packet, `coder` receives only `contract_path` + `impl_files` (forbidden from reading or writing tests) and `contract-tester` receives only `contract_path` + `test_files` (forbidden from reading implementation). Both execute in `workspace="inherit"` against the builder's child worktree so changes persist for verification and git merge-back.

## Notes

- Both scripts require `workspace="inherit"` so edits land in the existing `workflow-setup.sh` worktree rather than an ephemeral clone that disappears when the workflow exits.
- If any member in `parallel()` fails, `run_workflow` cancels siblings and returns the failure line so the caller can re-dispatch cleanly.

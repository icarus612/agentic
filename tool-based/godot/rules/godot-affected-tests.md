---
name: godot-affected-tests
description: In any project that uses gdUnit4, run only the affected test dirs through the project's own selector, never the whole test tree unasked.
domain: godot
---

# Godot: run affected tests, not the whole tree

This applies only when the project actually uses gdUnit4. Check the project (`addons/gdUnit4/`); don't assume (`tech-agnostic`).

- **gdUnit4 has no changed-files or import-graph mode.** The affected-only command is the project's own selector, which maps changed files to test dirs. The project's instruction file names it.
- **Run the selected dirs** with `addons/gdUnit4/runtest.sh -a <dir>`, one `-a` per dir.
- **No selector in the project:** the dae run asks the user once, per `test-scope`, which dirs to run. It never runs the whole test tree unasked.

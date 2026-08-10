# Android Memory Efficiency — agent instructions

This directory is a portable agent skill. Claude Code loads `SKILL.md` via its frontmatter;
Codex, Cursor, Gemini CLI, and other agents should read this file.

## When to activate

Activate when the task involves any of: Android 17 memory limits, `MemoryLimiter`, processes
killed with no stack trace, `OutOfMemoryError`, heap dumps, memory leaks, LeakCanary, bitmap or
image memory, `onTrimMemory`, R8 / ProGuard keep rules for memory, `ProfilingManager`,
`ApplicationExitInfo`, or a general request to reduce an Android app's RAM usage.

## What to do

Read `SKILL.md` and follow its workflow. It is the single source of truth. In short:

0. Measure a baseline (`dumpsys meminfo`, `am memory-limiter status`) — never skip this.
1. Run `scripts/audit.sh <project-root>` for a static pass.
2. Fix one workstream at a time, one commit each, reading the matching `references/*.md` first:
   R8 (`r8.md`) → images (`images.md`) → leaks (`leaks.md`) → trim (`trim-memory.md`) →
   observability (`profiling.md`). Limit mechanics live in `memory-limits.md`.
3. Verify on device with `scripts/simulate_limit.sh`, re-measure, and report real numbers.

## Tool-name mapping

`SKILL.md` uses generic shell commands and file edits, so it works as-is on any agent. Where a
step says "read file X", use your platform's file-read tool; where it says "run", use your shell
tool. No Claude-specific tools are required.

## Hard rules

- Never delete an R8 keep rule without checking for reflection, JNI, serialization, or
  `Class.forName` reach. Narrow rather than delete when uncertain.
- Never call `bitmap.recycle()` on a bitmap owned by a View or an image-loading library.
- A green build is not verification of an R8 change — a release-build smoke test is.
- Report measured deltas, and state explicitly anything you could not verify.

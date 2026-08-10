# android-memory-efficiency

A portable AI agent skill that audits and fixes an Android app's memory usage so it survives the
per-app memory limits enforced starting in **Android 17**.

Built from:
- [Prioritizing Memory Efficiency: Essential Steps for Android 17](https://android-developers.googleblog.com/2026/06/prioritizing-memory-efficiency-steps-for-android-17.html) — Android Developers Blog, 2 June 2026
- [Engineering memory-performant Android apps](https://www.youtube.com/watch?v=fOXJR5qLq54) — the companion talk
- [Memory Limiter](https://source.android.com/docs/core/perf/memory-limiter) — AOSP

## What it covers

| Workstream | Reference |
|---|---|
| Android 17 limit mechanics, `MemoryLimiter:AnonSwap` detection, adb simulation | `references/memory-limits.md` |
| R8 full-mode config, keep-rule hygiene, Configuration Analyzer | `references/r8.md` |
| Bitmap downsampling, RGB_565, vectors, pooling, duplicate-bitmap hunting | `references/images.md` |
| Leak patterns (Compose + Views), LeakCanary profiler task | `references/leaks.md` |
| `onTrimMemory` with the two levels that still fire | `references/trim-memory.md` |
| `ProfilingManager` OOM/anomaly triggers, Perfetto Heap Dump Explorer | `references/profiling.md` |

Plus two scripts: `scripts/audit.sh` (static grep audit of a project) and
`scripts/simulate_limit.sh` (impose a limit on a running app and watch for the kill).

## Install

**Claude Code** — copy the skill directory into your skills folder:

```bash
cp -r android-memory-efficiency ~/.claude/skills/
```

Then invoke it with `/android-memory-efficiency`, or just describe a memory problem — the
`description:` frontmatter triggers auto-activation.

**Codex / Cursor / Gemini CLI / other agents** — the skill ships an `AGENTS.md`. Either drop the
directory into the repo you're working on, or reference it from your project's root `AGENTS.md`:

```markdown
For Android memory work, read ./android-memory-efficiency/AGENTS.md and follow it.
```

**Standalone** — the reference files are plain Markdown and the scripts are plain bash; both are
useful without any agent.

## Usage

```bash
# static audit, no device needed
./android-memory-efficiency/scripts/audit.sh /path/to/android/project

# on-device: impose a 256 MB limit and watch for a limiter kill
./android-memory-efficiency/scripts/simulate_limit.sh com.example.app 256
```

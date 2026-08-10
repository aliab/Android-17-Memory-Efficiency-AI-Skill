# Android 17 Memory Efficiency — AI Agent Marketplace

A Claude Code **plugin marketplace** that ships a single skill:
`android-memory-efficiency` — an AI agent skill that audits and fixes an Android
app's memory usage so it survives the per-app memory limits enforced starting in
**Android 17**.

Built from:
- [Prioritizing Memory Efficiency: Essential Steps for Android 17](https://android-developers.googleblog.com/2026/06/prioritizing-memory-efficiency-steps-for-android-17.html) — Android Developers Blog, 2 June 2026
- [Engineering memory-performant Android apps](https://www.youtube.com/watch?v=fOXJR5qLq54) — the companion talk
- [Memory Limiter](https://source.android.com/docs/core/perf/memory-limiter) — AOSP

## Install (Claude Code)

Add this repo as a marketplace, then install the plugin:

```text
/plugin marketplace add aliab/Android-17-Memory-Efficiency-AI-Skill
/plugin install android-memory-efficiency@android-memory-efficiency-marketplace
```

That's it. The skill auto-activates on Android memory topics (OOM, LeakCanary,
bitmap memory, R8, `onTrimMemory`, Android 17 limits, …) or can be invoked
directly with `/android-memory-efficiency`.

### Other agents (Codex, Cursor, Gemini CLI, …)

The skill ships an `AGENTS.md` next to `SKILL.md`, so any agent that reads
`AGENTS.md` files can use it. Either:

- Drop the skill directory into your repo:
  ```bash
  git clone https://github.com/aliab/Android-17-Memory-Efficiency-AI-Skill.git
  cp -r Android-17-Memory-Efficiency-AI-Skill/plugins/android-memory-efficiency/skills/android-memory-efficiency /path/to/your/repo/
  ```
- Or reference it from your project's root `AGENTS.md`:
  ```markdown
  For Android memory work, read ./android-memory-efficiency/AGENTS.md and follow it.
  ```

### Standalone (no agent)

The reference files are plain Markdown and the scripts are plain bash — both are
useful without any agent. See
[`plugins/android-memory-efficiency/skills/android-memory-efficiency/`](plugins/android-memory-efficiency/skills/android-memory-efficiency/).

## What the skill covers

| Workstream | Reference |
|---|---|
| Android 17 limit mechanics, `MemoryLimiter:AnonSwap` detection, adb simulation | `references/memory-limits.md` |
| R8 full-mode config, keep-rule hygiene, Configuration Analyzer | `references/r8.md` |
| Bitmap downsampling, RGB_565, vectors, pooling, duplicate-bitmap hunting | `references/images.md` |
| Leak patterns (Compose + Views), LeakCanary profiler task | `references/leaks.md` |
| `onTrimMemory` with the two levels that still fire | `references/trim-memory.md` |
| `ProfilingManager` OOM/anomaly triggers, Perfetto Heap Dump Explorer | `references/profiling.md` |

Plus two scripts:

- `scripts/audit.sh` — static grep audit of a project (no device needed)
- `scripts/simulate_limit.sh` — impose a memory limit on a running app and watch for the kill

```bash
SKILL_DIR=plugins/android-memory-efficiency/skills/android-memory-efficiency

# static audit
"$SKILL_DIR/scripts/audit.sh" /path/to/android/project

# on-device: impose a 256 MB limit and watch for a limiter kill
"$SKILL_DIR/scripts/simulate_limit.sh" com.example.app 256
```

## Repository layout

```
.
├── .claude-plugin/
│   └── marketplace.json                     # ← makes this repo a marketplace
├── plugins/
│   └── android-memory-efficiency/
│       ├── .claude-plugin/
│       │   └── plugin.json                  # ← plugin manifest
│       └── skills/
│           └── android-memory-efficiency/   # ← the actual skill
│               ├── SKILL.md                 #   Claude Code skill (frontmatter)
│               ├── AGENTS.md                #   same instructions for other agents
│               ├── references/              #   six deep-dive Markdown files
│               └── scripts/                 #   audit.sh, simulate_limit.sh
└── README.md
```

## Adding your own plugin to this marketplace

1. Create `plugins/<your-plugin>/` with a `.claude-plugin/plugin.json` manifest.
2. Add an entry to `.claude-plugin/marketplace.json` under `plugins`.
3. Commit and push — users can `/plugin install <your-plugin>@android-memory-efficiency-marketplace`.

## License

See the repository for license details.

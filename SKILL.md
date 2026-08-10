---
name: android-memory-efficiency
description: Audit and fix an Android app's memory usage so it survives Android 17 per-app memory limits. Use when the user mentions memory limits, MemoryLimiter, OutOfMemoryError, heap dumps, memory leaks, LeakCanary, bitmap/image memory, onTrimMemory, R8 shrinking for memory, ProfilingManager, or asks to prepare an app for Android 17 / reduce RAM usage / stop silent process kills.
---

# Android Memory Efficiency (Android 17 readiness)

Starting in Android 17, the system enforces per-app memory limits derived from the device's
total RAM. An app that exceeds its limit is killed with **no stack trace and no crash log** —
it just disappears. This skill turns an Android codebase into one that stays under the limit.

Source: [Prioritizing Memory Efficiency: Essential Steps for Android 17](https://android-developers.googleblog.com/2026/06/prioritizing-memory-efficiency-steps-for-android-17.html)
(Alice Yuan, Ajesh Pai, Fung Lam — 2 June 2026) and the companion talk
*Engineering memory-performant Android apps* (https://www.youtube.com/watch?v=fOXJR5qLq54).

## The five workstreams

Run them in this order — earlier ones are cheap and high-yield, later ones need a device.

1. **R8 bytecode optimization** — biggest single lever on resident memory. → `references/r8.md`
2. **Image / bitmap loading** — bitmaps are usually the largest objects on the heap. → `references/images.md`
3. **Memory leaks** — retained Activities/Views/listeners. → `references/leaks.md`
4. **`onTrimMemory`** — give memory back when the UI is hidden. → `references/trim-memory.md`
5. **Field observability** — `ProfilingManager` triggers + `ApplicationExitInfo`. → `references/profiling.md`

Limit mechanics, adb simulation commands, and how to prove a kill was the limiter:
`references/memory-limits.md`.

## Workflow

### Step 0 — Establish the baseline (do not skip)

Never report an improvement you have not measured. Before changing anything:

```bash
adb shell am memory-limiter status          # current visible / non-visible limits
adb shell dumpsys meminfo <applicationId>   # PSS breakdown: Java heap, native, graphics, code
```

Record `TOTAL PSS`, `Java Heap`, `Native Heap`, and `Graphics` for: cold start, main screen,
and the app's heaviest screen. Re-measure the same three points after the work.

### Step 1 — Static audit (no device needed)

Run the bundled auditor over the project:

```bash
./scripts/audit.sh /path/to/android/project
```

It reports on `isMinifyEnabled` / `isShrinkResources`, legacy `proguard-android.txt`,
`android.enableR8.fullMode=false`, optimization-killing keep rules
(`-dontoptimize`/`-dontshrink`/`-dontobfuscate`), package-wide keep rules, `ARGB_8888` usage,
missing `onTrimMemory`, `bitmap.recycle()` handling, and library modules that ship internal
rules in `consumer-rules.pro`.

Read each finding against the matching reference file before proposing an edit — the auditor
is a grep, not an oracle. **Never remove a keep rule without checking whether the target is
reached by reflection, JNI, serialization (Gson/Moshi/kotlinx-serialization), or
`Class.forName`.** When unsure, narrow the rule instead of deleting it.

### Step 2 — Fix, one workstream at a time

Apply changes in separate commits per workstream so a regression can be bisected.
After the R8 changes, always do a **release build + smoke test of every reflection-touching
path** (DI graph, JSON parsing, WebView JS bridges, Room, navigation deep links). R8 breakage
shows up at runtime, not at compile time.

### Step 3 — Verify on device

```bash
./scripts/simulate_limit.sh <applicationId> 256   # enforce a 256 MB limit, then exercise the app
```

Then confirm the app no longer dies, and re-run the Step 0 measurements. Report the before/after
numbers verbatim, including any that did not improve.

### Step 4 — Wire up field observability

Add `ProfilingManager` triggers (`TRIGGER_TYPE_OOM`, `TRIGGER_TYPE_ANOMALY`) and an
`ApplicationExitInfo` check for `MemoryLimiter:AnonSwap` so limiter kills in production are
attributable. See `references/profiling.md`.

## Reporting rules

- State the measured PSS/heap deltas, not "should reduce memory."
- Call out every keep rule you narrowed and why it is safe.
- List anything you could not verify (e.g. no device attached) explicitly.
- If the project cannot enable full-mode R8 yet (blocking library, reflection-heavy module),
  say so and deliver the rest rather than silently skipping it.

## Tooling notes

- **Android Studio Narwhal 4+**: Profiler → Heap Dump → filter **Duplicate Bitmaps** (⚠️ marker)
  → Bitmap Preview to see the offending image.
- **Android Studio Panda 3+**: dedicated **LeakCanary profiler task**; analysis runs on the host
  machine, is source-linked, and supports *Go to declaration*.
- **R8 Configuration Analyzer**: Obfuscation / Optimization / Shrinking scores, plus how many
  classes/methods/fields each keep rule blocks, and which rules are redundant, unused, or subsumed.
- **Perfetto Heap Dump Explorer**: default heap-dump view; retained sizes, shortest path to GC
  root, allocation flamegraph. Drag a `.hprof`/profile file into https://ui.perfetto.dev.

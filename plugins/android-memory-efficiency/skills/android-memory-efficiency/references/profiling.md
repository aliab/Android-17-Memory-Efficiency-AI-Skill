# Workstream 5 — Advanced memory observability with ProfilingManager

Local repro is not always possible. `ProfilingManager` (introduced in **Android 15**) lets you
programmatically collect **real-user Perfetto profiles** from the field.

## Android 17 event-driven triggers

- **`TRIGGER_TYPE_OOM`** — automatically collects a **Java heap dump at the exact moment an
  `OutOfMemoryError` crash occurs**, giving precise allocation state. The collected OOM profile is
  delivered on the **next app start**, to the `registerForAllProfilingResults` callback.
- **`TRIGGER_TYPE_ANOMALY`** — detects severe performance issues such as excessive binder spam or
  breached memory thresholds. The memory anomaly delivers a **heap dump just prior to the system
  terminating the app** — this is how you get evidence for an Android 17 limiter kill.

## Setup

```kotlin
val profilingManager =
    applicationContext.getSystemService(ProfilingManager::class.java)
val triggers = ArrayList<ProfilingTrigger>()

triggers.add(
    ProfilingTrigger.Builder(ProfilingTrigger.TRIGGER_TYPE_ANOMALY).build()
)
val mainExecutor: Executor = Executors.newSingleThreadExecutor()
val resultCallback = Consumer<ProfilingResult> { profilingResult ->
    if (profilingResult.errorCode != ProfilingResult.ERROR_NONE) {
        // upload profile result to server for further analysis
        setupProfileUploadWorker(profilingResult.resultFilePath)
    }
}

profilingManager.registerForAllProfilingResults(mainExecutor, resultCallback)
profilingManager.addProfilingTriggers(triggers)
```

Register in `Application.onCreate()` — the callback must be live at startup to receive the
previous session's OOM profile. Add `TRIGGER_TYPE_OOM` alongside `TRIGGER_TYPE_ANOMALY`.

Upload via `WorkManager` on unmetered networks only; heap dumps are large. Sample the upload rate
and honour the user's privacy settings — a heap dump can contain user data, so treat it as
sensitive and gate collection behind consent where your policy requires it.

For teams without infrastructure to host performance artifacts, **Crashlytics is exploring a
specialized solution** for this workflow and is inviting developer feedback.

## Analyzing the result

Download the profile from your server, or locally:

```bash
adb pull /data/.../profile.perfetto-trace ./
```

Drag and drop into the **Perfetto UI** (https://ui.perfetto.dev). Heap dumps open in the
**Heap Dump Explorer**, the new default view, which gives you:

- object allocation hierarchies
- computed **retained** memory sizes
- the **shortest path from a GC root** (this is what identifies the leak holder)
- an embedded **flamegraph** to navigate the highest-allocating objects

Use it to pinpoint leaks, bloated retained objects such as excessive bitmap allocations, and
allocation patterns — all in one place.

## Pair with ApplicationExitInfo

`ProfilingManager` tells you *what was on the heap*; `ApplicationExitInfo` tells you *why the
process died*. Together they attribute an unexplained disappearance to the Android 17 limiter.
See `memory-limits.md` for the `MemoryLimiter:AnonSwap` check.

# Android 17 app memory limits

## What changed

Android 17 enforces per-app memory limits based on the device's **total RAM**. Exceeding the
limit terminates the process **with no associated stack trace**.

Rationale from the Android team:

- **Preventing cascading kills** — an app that bloats or leaks while holding a privileged state
  (e.g. a Foreground Service) is shielded from the Low Memory Killer. As it hoards RAM, the LMK
  compensates by killing dozens of smaller, well-behaved cached apps and background jobs.
- **Preserving multitasking and user state** — purging cached apps turns near-instant warm
  resumes into sluggish cold starts, burns CPU and battery, and destroys scroll positions,
  navigation stacks, and in-game progress.

Even below the hard limit, high memory use hurts: approaching the heap limit triggers frequent
GC (UI stutter), and system-wide pressure causes page reclaim (CPU strain, latency, battery drain)
and LMK events.

## Implementation (AOSP)

The Memory Limiter is a system service using **Linux cgroup v2** (kernel must support cgroup v2 +
the memory controller). Details from https://source.android.com/docs/core/perf/memory-limiter:

- Monitors app processes with **UID >= 10000**; system processes are generally exempt.
- Limits are assigned by **process state** — visible vs. not-visible.
- Not-visible processes get roughly **1/4 to 1/3 of total physical RAM**. OEMs may choose
  differently based on device capability.
- Crossing `memory.high` makes the kernel evict file-backed memory and swap out anonymous
  memory; the app runs slower, and if it keeps allocating until swap is exhausted, allocation
  fails and it dies.
- As of Android 17 (SDK 37) there is **no runtime API for an app to query its own limit**.
- Applies to all app processes, including preinstalled apps. No allowlist.

## Detecting a limiter kill in the field

```kotlin
val am = getSystemService(ActivityManager::class.java)
val exits = am.getHistoricalProcessExitReasons(packageName, /* pid = */ 0, /* maxNum = */ 10)
for (info in exits) {
    val killedByLimiter = info.reason == ApplicationExitInfo.REASON_OTHER &&
        info.description?.contains("MemoryLimiter:AnonSwap") == true
    if (killedByLimiter) {
        // report to your analytics backend with lastKnownScreen / session length
    }
}
```

Check this early in `Application.onCreate()` on a background thread. Pair it with
`TRIGGER_TYPE_ANOMALY` profiling (see `profiling.md`) so you also get a heap dump from just
before the kill.

Google is also working to surface in-field memory metrics in the **Google Play Console**.

## Simulating limits locally

These `am memory-limiter` subcommands adjust or disable limits on any device that imposes them.
They are no-ops on devices that don't.

```bash
adb shell pidof com.example.app                     # get the PID
adb shell am memory-limiter status                  # visible / non-visible limits in force
adb shell am memory-limiter manual <pid> 256MB      # impose 256 MB on that process
adb shell am memory-limiter manual <pid> 1GB        # also accepts bytes: 1073741824
adb shell am memory-limiter manual <pid> max        # remove all limits on the process
adb shell am memory-limiter manual <pid> none       # drop manual limit, restore system default
```

There is also an `ignore` subcommand to make the limiter skip some or all processes.

Caveat: the PID changes on every process restart, so re-read it after each kill.

## Complementary measurement

```bash
adb shell dumpsys meminfo <applicationId>           # PSS by category
adb shell dumpsys meminfo <applicationId> -d        # + dalvik/native detail
adb shell am dumpheap <pid> /data/local/tmp/x.hprof # heap dump, then adb pull
```

Track `TOTAL PSS`, `Java Heap`, `Native Heap`, and `Graphics` — bitmaps land in Java heap on
modern Android but GPU-backed surfaces show under Graphics.

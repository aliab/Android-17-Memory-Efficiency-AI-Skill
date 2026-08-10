# Workstream 4 — Trim memory when the app leaves the visible state

Android reclaims memory from your app when it isn't visible: discarding code and data pages, or
compressing heap allocations. When the user resumes and touches reclaimed memory, the OS swaps it
back in on demand — slow, and a source of unexpected jank on resume.

If you leave the choice to the OS, it may reclaim exactly what you need immediately after resume.
Instead, **voluntarily discard allocations you can cheaply regenerate**, via `ComponentCallbacks2`.

Implement `onTrimMemory` in an `Activity`, `Fragment`, `Service`, or the custom `Application`
class. The `Application` class is highly effective for **global cache management**.

## Only two levels still matter

Since **Android 14** the system stopped delivering the other legacy constants, and they were
formally deprecated in **Android 15**. Focus exclusively on:

- **`TRIM_MEMORY_UI_HIDDEN`** — the UI has moved out of the user's view. Release substantial
  allocations tied strictly to the interface: bitmaps, video playback buffers, complex animation
  resources.
- **`TRIM_MEMORY_BACKGROUND`** — the process is in the background and is now a candidate for
  termination. Aggressively release anything cheaply reconstructible to extend time in the cached
  state and reduce cold starts.

Any code branching on `TRIM_MEMORY_RUNNING_LOW`, `TRIM_MEMORY_MODERATE`, `TRIM_MEMORY_COMPLETE`,
etc. is dead code on modern Android — delete it.

## Implementation

```kotlin
import android.content.ComponentCallbacks2
// Other import statements.

class MainActivity : AppCompatActivity(), ComponentCallbacks2 {

    /**
     * Release memory when the UI becomes hidden or when system resources become low.
     * @param level the memory-related event that is raised.
     */
    override fun onTrimMemory(level: Int) {

        if (level >= ComponentCallbacks2.TRIM_MEMORY_UI_HIDDEN) {
            // Release memory related to UI elements, such as bitmap caches.
        }

        if (level >= ComponentCallbacks2.TRIM_MEMORY_BACKGROUND) {
            // Release memory related to background processing, such as by
            // closing a database connection.
        }
    }
}
```

Application-level version for global caches:

```kotlin
class App : Application(), ComponentCallbacks2 {
    override fun onTrimMemory(level: Int) {
        super.onTrimMemory(level)
        if (level >= ComponentCallbacks2.TRIM_MEMORY_UI_HIDDEN) {
            imageLoader.memoryCache?.clear()   // Coil
            // Glide: Glide.get(this).trimMemory(level)
        }
        if (level >= ComponentCallbacks2.TRIM_MEMORY_BACKGROUND) {
            // drop in-memory caches, close pooled connections, cancel prefetches
        }
    }
}
```

Rule: only release what you can **regenerate cheaply on demand**. Dropping something expensive to
rebuild trades a memory win for a jank-on-resume loss.

**Note:** `onTrimMemory` integration may depend on SDK support — some games rely on their game
engine to enable it. See the game memory optimization documentation.

## Verification

Send the app to background, then:

```bash
adb shell dumpsys meminfo <applicationId>
```

Java heap should drop measurably after backgrounding. Then resume and confirm no visible stall.

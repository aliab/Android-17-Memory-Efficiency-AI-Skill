# Workstream 3 — Detect and fix memory leaks

A leak is code holding an object's reference long after its lifecycle ended. The GC can't reclaim
it, producing sluggish performance and eventually `OutOfMemoryError` — or, on Android 17, a
silent limiter kill.

## Tooling: Android Studio Panda 3+

Panda 3 ships a dedicated **LeakCanary profiler task**:

- Analysis moves **off the device onto the development machine** — significantly faster than
  on-device analysis.
- Results are contextualized in the IDE and integrated with source: **Go to declaration** and
  related code connections, cutting investigation time.

Use it as a Profiler task rather than only shipping the LeakCanary dependency in debug builds.

## The four causes

1. Retaining references to **Fragments, Activities, or Views** that are no longer in use.
2. **Mismanaging `Context` references.**
3. Failing to **unregister** observers, listeners, and receivers.
4. **Static references** to objects bound to components with shorter lifecycles.

## Scenario table

### Leaking Context

| | Compose | Views |
|---|---|---|
| **Example** | Passing `LocalContext.current` to a ViewModel | Storing an `Activity` in a `companion object` or static variable |
| **Fix** | Keep Context-dependent logic in the UI layer. For non-UI layers, use dependency injection or observe UI state via Kotlin Flow. | Don't hold static references to UI components. Use dependency injection or observe UI state via Kotlin Flow. |

### Leaking Listeners

| | Compose | Views |
|---|---|---|
| **Example** | `DisposableEffect` starts a listener but `onDispose` is left empty | Registering for `SensorManager` updates and forgetting to unregister |
| **Fix** | Put the unregistration and cleanup logic inside `onDispose`. | Call `unregisterListener()` in `onStop()` or `onDestroy()`. |

### Leaking Views

| | Compose | Views |
|---|---|---|
| **Example** | Holding a reference to a legacy `View` inside `AndroidView` with no release strategy | Keeping a view binding object after the Fragment is destroyed |
| **Fix** | Use the `release` block of the `AndroidView` composable to clean up. | Set the binding variable to `null` in `onDestroyView()`. |

## Patterns worth grepping for

```
companion object { ... (Context|Activity|View|Fragment|Application) ... }
LocalContext.current   passed outside a @Composable
DisposableEffect ... onDispose { }        // empty
registerReceiver / registerListener / addObserver / addCallback   without a matching remove
_binding                                  // check for onDestroyView nulling
Handler(...)  / postDelayed               // long-delay posts holding an outer class
object : ... inner anonymous class in an Activity retained past onDestroy
```

## Verification

A leak is fixed only when a heap dump proves it. Workflow: rotate / navigate away / navigate back
5–10 times, force GC, take a heap dump, and confirm zero retained instances of the class. Report
the retained-instance count before and after.

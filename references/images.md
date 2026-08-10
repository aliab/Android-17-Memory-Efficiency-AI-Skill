# Workstream 2 — Optimize image loading

Bitmaps are usually the largest common objects in an app's memory. They are the decoded form of
a compressed JPEG/PNG: memory cost is driven by **pixel dimensions × color depth**, not file size.
A 100 KB compressed image can balloon into several megabytes of RAM. Bitmap work also sits on the
critical path to drawing frames, so unoptimized images cause both memory bloat and UI jank.

Rough cost: `width × height × bytesPerPixel`. A 4000×3000 photo at ARGB_8888 = **48 MB**.

## Library choice

- **Coil** — Kotlin-first projects, especially Jetpack Compose.
- **Glide** — Java-based applications.

Both downsample by default; hand-rolled `BitmapFactory` code usually does not.

## The five best practices

### 1. Downsample

Never decode a massive image into a small view.

```kotlin
// Manual decoding
val opts = BitmapFactory.Options().apply { inSampleSize = 4 }
val bmp = BitmapFactory.decodeResource(resources, R.drawable.big, opts)
```

- Glide: configure via `DownsampleStrategy`.
- Coil: configure via `ImageLoader`.

### 2. Cropping / padding

Don't bake letterboxing or transparent borders into the image file — those pixels cost real RAM.
Use `InsetDrawable`, or apply padding on the `View` / Composable containing the bitmap.

### 3. Config (pixel format)

Use `RGB_565` when transparency isn't needed — **half the memory** of the default `ARGB_8888`.

```kotlin
// Coil
AsyncImage(model = url, contentDescription = null, /* on the request: */)
ImageRequest.Builder(context).data(url).bitmapConfig(Bitmap.Config.RGB_565).build()

// Glide
Glide.with(context).load(url).format(DecodeFormat.PREFER_RGB_565).into(imageView)
```

Caveat: RGB_565 introduces banding on smooth gradients. Use it for thumbnails, list rows, and
photographic content; keep ARGB_8888 for assets with alpha or hero imagery.

### 4. Prefer vector drawables

For basic geometric assets, use `ShapeDrawable` / vector drawables instead of decoding rasterized
bitmaps. Defined once in XML, they scale across all display densities and eliminate
resource-driven memory bloat (no per-density PNG variants held in memory).

### 5. Reuse

- Manual bitmaps: when no longer required, call `bitmap.recycle()` and **immediately discard the
  reference**.
- With Glide or Coil: return the bitmap to the library's managed pool. Supplying an existing
  buffer for future needs avoids new-allocation overhead and reduces memory churn.

Never call `recycle()` on a bitmap still referenced by a View or a library cache — that's an
immediate crash. If a library owns it, let the library own it.

## Hunting redundant bitmaps (Android Studio Narwhal 4+)

1. Open the **Profiler** tab.
2. Click **Heap Dump** (or "Analyze Memory Usage") and hit record.
3. Scan for the yellow warning triangle ⚠️ flagging duplicate bitmaps stored multiple times.
   Alternatively: profiler header → **Filter by:** → **Duplicate Bitmaps**.
4. Click a flagged entry to open the **Bitmap Preview** pane and see which image repeats.
5. Trace the redundant loading logic and fix the caching strategy.

Duplicates almost always mean two code paths load the same URL/resource through different
cache keys, or a bitmap is copied for a transform that could be done at decode time.

Reference: "Optimizing performance for images" in the Android docs.

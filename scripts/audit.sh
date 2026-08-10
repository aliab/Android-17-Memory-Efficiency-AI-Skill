#!/usr/bin/env bash
# Static memory-efficiency audit for an Android project (Android 17 readiness).
# Usage: ./audit.sh [project-root]   (defaults to current directory)
#
# This is a grep-based heuristic, not an oracle. Every finding must be checked
# against the matching reference file before you change code.

set -uo pipefail
ROOT="${1:-.}"
cd "$ROOT" || { echo "No such directory: $ROOT" >&2; exit 1; }

FINDINGS=0
say()  { printf '\n\033[1m== %s ==\033[0m\n' "$1"; }
hit()  { printf '  \033[33m[!]\033[0m %s\n' "$1"; FINDINGS=$((FINDINGS+1)); }
ok()   { printf '  \033[32m[ok]\033[0m %s\n' "$1"; }
note() { printf '  ... %s\n' "$1"; }

# Source dirs only; skip build output and caches.
SRC_PRUNE=(-path ./build -prune -o -path '*/build' -prune -o -path ./.git -prune -o
           -path '*/.gradle' -prune -o -path '*/node_modules' -prune -o)
# /dev/null is appended so grep always prints the filename, even with one match file.
gradle_files() { find . "${SRC_PRUNE[@]}" \( -name 'build.gradle' -o -name 'build.gradle.kts' \) -print; echo /dev/null; }
kt_java()      { find . "${SRC_PRUNE[@]}" \( -name '*.kt' -o -name '*.java' \) -print; echo /dev/null; }
pro_files()    { find . "${SRC_PRUNE[@]}" -name '*.pro' -print; echo /dev/null; }

echo "Android memory-efficiency audit: $(pwd)"

# ---------------------------------------------------------------- R8 / shrinking
say "R8 / bytecode optimization"

if gradle_files | xargs grep -lE 'isMinifyEnabled\s*=\s*true|minifyEnabled\s+true' 2>/dev/null | grep -q .; then
  ok "minifyEnabled is true somewhere"
else
  hit "No 'isMinifyEnabled = true' found — R8 is off. See references/r8.md"
fi

if gradle_files | xargs grep -lE 'isShrinkResources\s*=\s*true|shrinkResources\s+true' 2>/dev/null | grep -q .; then
  ok "shrinkResources is true somewhere"
else
  hit "No 'isShrinkResources = true' found. See references/r8.md"
fi

if gradle_files | xargs grep -nE "getDefaultProguardFile\(\s*[\"']proguard-android\.txt" 2>/dev/null | grep -q .; then
  hit "Uses legacy proguard-android.txt (prevents optimization; unsupported in AGP 9):"
  gradle_files | xargs grep -nE "getDefaultProguardFile\(\s*[\"']proguard-android\.txt" 2>/dev/null | sed 's/^/      /'
  note "Replace with proguard-android-optimize.txt"
else
  ok "No legacy proguard-android.txt reference"
fi

if grep -rn 'android.enableR8.fullMode\s*=\s*false' --include='gradle.properties' . 2>/dev/null | grep -q .; then
  hit "android.enableR8.fullMode=false disables full-mode R8:"
  grep -rn 'android.enableR8.fullMode' --include='gradle.properties' . 2>/dev/null | sed 's/^/      /'
  note "Remove the line, then smoke-test the release build's reflection paths"
else
  ok "Full-mode R8 not disabled"
fi

# ---------------------------------------------------------------- keep rules
say "Keep rules"

GLOBAL_OFF=$(pro_files | xargs grep -nE '^\s*-(dontoptimize|dontshrink|dontobfuscate)\b' 2>/dev/null)
if [ -n "$GLOBAL_OFF" ]; then
  hit "Global switches disabling optimization across the whole codebase:"
  echo "$GLOBAL_OFF" | sed 's/^/      /'
else
  ok "No -dontoptimize / -dontshrink / -dontobfuscate"
fi

BROAD=$(pro_files | xargs grep -nE '^\s*-keep[a-z]*\s+.*\*\*\s*(\{\s*\*;?\s*\}|$)' 2>/dev/null)
if [ -n "$BROAD" ]; then
  hit "Package-wide keep rules (narrow these to specific classes/members):"
  echo "$BROAD" | sed 's/^/      /'
  note "Rank by impact using the R8 Configuration Analyzer before editing"
else
  ok "No obvious package-wide keep rules"
fi

COMPONENTS=$(pro_files | xargs grep -nE '^\s*-keep.*(android\.app\.Activity|android\.app\.Service|android\.view\.View|BroadcastReceiver)' 2>/dev/null)
if [ -n "$COMPONENTS" ]; then
  hit "Keep rules protecting Android components (AGP already handles these):"
  echo "$COMPONENTS" | sed 's/^/      /'
else
  ok "No redundant Android-component keep rules"
fi

CONSUMER=$(find . "${SRC_PRUNE[@]}" -name 'consumer-rules.pro' -print 2>/dev/null)
if [ -n "$CONSUMER" ]; then
  note "Library modules ship consumer rules — verify these are ONLY rules consumers need:"
  echo "$CONSUMER" | sed 's/^/      /'
  echo "$CONSUMER" | xargs grep -cE '^\s*-keep' 2>/dev/null | sed 's/^/      keeps: /'
fi

# ---------------------------------------------------------------- images
say "Image / bitmap loading"

ARGB=$(kt_java | xargs grep -n 'ARGB_8888' 2>/dev/null)
if [ -n "$ARGB" ]; then
  hit "Explicit ARGB_8888 — use RGB_565 where transparency isn't needed (half the memory):"
  echo "$ARGB" | sed 's/^/      /'
else
  ok "No explicit ARGB_8888 config"
fi

DECODE=$(kt_java | xargs grep -nE 'BitmapFactory\.decode' 2>/dev/null)
if [ -n "$DECODE" ]; then
  hit "Manual BitmapFactory decoding — confirm inSampleSize downsampling is used:"
  echo "$DECODE" | sed 's/^/      /'
  if kt_java | xargs grep -q 'inSampleSize' 2>/dev/null; then
    note "inSampleSize appears somewhere in the codebase"
  else
    note "No inSampleSize anywhere — full-resolution decodes are likely"
  fi
else
  ok "No manual BitmapFactory decoding"
fi

if kt_java | xargs grep -qE 'createBitmap|BitmapFactory\.decode' 2>/dev/null; then
  if kt_java | xargs grep -q '\.recycle()' 2>/dev/null; then
    ok "bitmap.recycle() is used somewhere"
  else
    hit "Manually created bitmaps but no .recycle() call found. See references/images.md"
  fi
fi

if kt_java | xargs grep -qE 'coil|Coil|AsyncImage|com\.bumptech\.glide|Glide\.' 2>/dev/null; then
  ok "An image loading library (Coil/Glide) is in use"
else
  note "No Coil/Glide usage detected — Google recommends Coil (Compose/Kotlin) or Glide (Java)"
fi

PNGCOUNT=$(find . "${SRC_PRUNE[@]}" -path '*/res/drawable*' \( -name '*.png' -o -name '*.jpg' \) -print 2>/dev/null | wc -l | tr -d ' ')
VECCOUNT=$(find . "${SRC_PRUNE[@]}" -path '*/res/drawable*' -name '*.xml' -print 2>/dev/null | wc -l | tr -d ' ')
note "res/drawable: $PNGCOUNT raster assets vs $VECCOUNT xml/vector assets"
if [ "$PNGCOUNT" -gt 0 ]; then
  BIG=$(find . "${SRC_PRUNE[@]}" -path '*/res/drawable*' \( -name '*.png' -o -name '*.jpg' \) -size +200k -print 2>/dev/null)
  [ -n "$BIG" ] && { hit "Raster drawables over 200 KB (decoded size is far larger):"; echo "$BIG" | sed 's/^/      /'; }
fi

# ---------------------------------------------------------------- onTrimMemory
say "onTrimMemory"

if kt_java | xargs grep -ln 'onTrimMemory' 2>/dev/null | grep -q .; then
  ok "onTrimMemory implemented in:"
  kt_java | xargs grep -ln 'onTrimMemory' 2>/dev/null | sed 's/^/      /'
  DEPRECATED=$(kt_java | xargs grep -nE 'TRIM_MEMORY_(RUNNING_LOW|RUNNING_MODERATE|RUNNING_CRITICAL|MODERATE|COMPLETE)' 2>/dev/null)
  if [ -n "$DEPRECATED" ]; then
    hit "Deprecated trim levels (not delivered since Android 14) — dead code:"
    echo "$DEPRECATED" | sed 's/^/      /'
    note "Keep only TRIM_MEMORY_UI_HIDDEN and TRIM_MEMORY_BACKGROUND"
  fi
else
  hit "No onTrimMemory implementation. See references/trim-memory.md"
fi

# ---------------------------------------------------------------- leaks
say "Leak-prone patterns"

STATIC_CTX=$(kt_java | xargs grep -nE '(static|@JvmStatic).*(Context|Activity|View)\b' 2>/dev/null | grep -v 'applicationContext')
[ -n "$STATIC_CTX" ] && { hit "Possible static references to Context/Activity/View:"; echo "$STATIC_CTX" | head -20 | sed 's/^/      /'; } || ok "No obvious static Context/Activity/View fields"

EMPTY_DISPOSE=$(kt_java | xargs grep -nE 'onDispose\s*\{\s*\}' 2>/dev/null)
[ -n "$EMPTY_DISPOSE" ] && { hit "Empty onDispose blocks — listener cleanup likely missing:"; echo "$EMPTY_DISPOSE" | sed 's/^/      /'; } || ok "No empty onDispose blocks"

REG=$(kt_java | xargs grep -oE '(^|[^a-zA-Z])(registerReceiver|registerListener|addObserver)' 2>/dev/null | wc -l | tr -d ' ')
UNREG=$(kt_java | xargs grep -oE '(unregisterReceiver|unregisterListener|removeObserver)' 2>/dev/null | wc -l | tr -d ' ')
if [ "$REG" -gt "$UNREG" ]; then
  hit "register/add calls ($REG) exceed unregister/remove calls ($UNREG) — check for unbalanced listeners"
else
  ok "register/unregister counts look balanced ($REG / $UNREG)"
fi

if kt_java | xargs grep -qE '_binding|viewBinding' 2>/dev/null; then
  if kt_java | xargs grep -q 'onDestroyView' 2>/dev/null; then
    ok "View binding used with onDestroyView present — verify the binding is nulled there"
  else
    hit "View binding used but no onDestroyView found — bindings likely leak past Fragment destruction"
  fi
fi

# ---------------------------------------------------------------- field observability
say "Field observability"

kt_java | xargs grep -q 'ProfilingManager' 2>/dev/null \
  && ok "ProfilingManager is wired up" \
  || hit "No ProfilingManager usage — add TRIGGER_TYPE_OOM / TRIGGER_TYPE_ANOMALY. See references/profiling.md"

kt_java | xargs grep -q 'ApplicationExitInfo' 2>/dev/null \
  && ok "ApplicationExitInfo is checked" \
  || hit "No ApplicationExitInfo check — limiter kills (MemoryLimiter:AnonSwap) will be invisible"

printf '\n\033[1m%s finding(s).\033[0m Verify each against references/ before editing.\n' "$FINDINGS"

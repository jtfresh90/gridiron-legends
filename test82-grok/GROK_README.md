# Gridiron Legends — test82 (patched from test81)

**Date:** 2026-12-22  
**Base:** test81 (MD5 c0fff6a1d430ee716de6bf02681bfd2d)  
**Goal:** Keep full visual density (crowd/stands/Renderpeople/Fab/HI models) while adding instrumentation and the first high-ROI crash fixes.

## What this patch already contains

1. **`__glMark(label, extra)` instrumentation**
   - Logs heap (MB), body cache size, mixer count, and renderer.info memory/draw stats.
   - Writes into the existing `__glLog` / localStorage system.
   - Boot mark already fires: `boot_patched_test82`.

2. **`makeSkinnedMat(baseOpts)` factory**
   - Creates proper `MeshStandardMaterial` with `skinning: true`.
   - Shared via a small cache so identical materials are reused.
   - Ready to replace the old `MeshLambertMaterial` + forced `.skinning = true` pattern.

3. **Helper notes** for walkout / prewarm so they can be called once the exact call sites are identified.

## What still needs to be wired (manual / next pass)

Because the main logic is a large monolithic script, the following high-value changes should be applied carefully in the next edit:

### A. Call the marks at the real transition points
Insert these calls at the natural places in the flow:

```js
__glMark('commentator_start');
__glMark('commentator_end');
__glMark('walkout_begin');
__glMark('gameplay_first_frame');
__glMark('kickoff');
```

### B. Convert the remaining skinning paths
There are still a few places that do:

```js
const c = q.clone();
c.skinning = true;
```

Change those to use `makeSkinnedMat({ color, map, normalMap, ... })` instead of cloning a Lambert and forcing the flag.

### C. Make walkout activation cheap
- Pre-build / compile the exact bodies needed for walkout *before* the commentator sequence ends.
- In the live walkout path, only set visibility + start mixers (no new geometry/material work).

### D. Studio → field disposal
Call a focused dispose of studio-only temporary assets once the camera leaves the studio.

## How to use this file

1. Replace the contents of `test81/index.html` (or create `test82/index.html`) with `test82_patched.html`.
2. Keep all the existing model files, textures, and vendor scripts exactly as they are (the HTML still references the same `../models/` and `models/` paths).
3. Deploy and test on the phone. Open the browser console / check localStorage `gl_crash_log` for the new `mark` entries.
4. Send the mark timestamps + heap numbers from a crash (or near-crash) run — that will tell us the next surgical target.

## Files
- `test82_patched.html` — the patched single-file build
- This README

The external models, animations, textures, and vendor scripts remain the ones already on the GitHub Pages site (or in the original zip). No models were removed or reduced.

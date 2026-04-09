# Animation Mixer Plan

## Context

Currently, transitions between Clippy animations use a 150ms `CATransition` cross-fade on the layer — a simple opacity blend. This looks fine for idle-to-idle transitions (where source and target are the same rest pose), but for mid-animation interrupts (e.g., Thinking → Processing), Clippy "pops" between unrelated poses. The goal is a proper morph that warps pixel positions between the two frames, generating smooth intermediate frames.

## Approach: Grid-Based Mesh Warping + Cross-Dissolve

For each `.blend` transition:
1. Capture the last displayed frame (source) and the first frame of the incoming animation (target)
2. Estimate a displacement field using block matching on a grid
3. Generate 5 intermediate morph frames by warping both images toward an intermediate shape and alpha-blending them
4. Play the morph frames through the existing timer pipeline, then start the real animation

### Why this approach
- Sprites are tiny (124x93px) — CPU block matching + warping takes ~11ms total, well within budget
- No external dependencies needed, pure CoreGraphics
- Matches the existing 150ms transition feel (5 frames x 30ms)
- Degrades gracefully: if source/target are identical (most idle transitions), morphing is skipped entirely

## New File: `Sources/ClippyClaude/AnimationMixer.swift` (~200-250 lines)

### Config
- Grid: 8 columns x 6 rows (9x7 = 63 vertices, ~15px per cell)
- Search radius: 10px per vertex for block matching
- Morph steps: 5 frames at 30ms each = 150ms total
- Luminance-based SAD (Sum of Absolute Differences) for block matching

### Pipeline
```
Source CGImage + Target CGImage
  → cgImageToPixels (RGBA byte arrays, done once)
  → estimateDisplacements (block matching on grid vertices → displacement vectors)
  → for each step t in [0.2, 0.4, 0.5, 0.6, 0.8]:
      → warp source by t*displacement (inverse warp, bilinear interpolation)
      → warp target by (1-t)*displacement
      → blend: result = (1-t)*warped_source + t*warped_target
      → pixelsToCGImage
  → return [CGImage] array
```

### Skip conditions (return empty array → no morph)
- Source or target is nil
- Images are identical (same pixel content → fast hash comparison)
- First frame of target animation has no `images` data

## Modify: `Sources/ClippyClaude/AnimationEngine.swift`

### New properties
- `private let mixer = AnimationMixer()`
- `private var lastDisplayedCGImage: CGImage?` — stored in `extractFrame(x:y:)` before wrapping in NSImage

### New method: `playMorphThenAnimation(_:morphFrames:generation:)`
Recursive timer-based playback (mirrors existing `renderNextFrame` pattern):
- Emit one morph frame via `onFrameUpdate`
- Schedule next morph frame at `mixer.config.frameDuration`
- After last morph frame, call `playAnimation()` for the real animation
- Guarded by `generation` check for cancellation

### Modified `.blend` case in `transition(to:_:loop:)`
```
1. Same-animation guard (existing)
2. Capture lastDisplayedCGImage as source
3. Extract first frame of incoming animation as target
4. Call mixer.generateMorphFrames(from:to:)
5. If non-empty: invalidate timers, increment generation, play morph then animation
6. If empty: fallback to direct playAnimation() (no CATransition needed — frames are identical)
```

### Modified `onAnimationEnd()`
When playing a pending animation (from `.queue`), use the same morph logic.

## Modify: `Sources/ClippyClaude/ClippyWindow.swift`

Remove the `CATransition` from `onTransition` callback — morph frames are delivered through `onFrameUpdate` naturally. The sprite view just sees a sequence of image updates.

## Edge Cases
- **First frame ever** (app launch, `Show` animation): `lastDisplayedCGImage` is nil → skip morph
- **Animations with null images in first frame**: Skip morph
- **Generation mismatch during morph**: Timer callback bails out (existing pattern)
- **Loop repetitions**: Only morph on initial transition, not on loop replay

## Verification
1. `swift build` — must compile without errors
2. Run the app, trigger transitions from the menu bar (Wave, Greeting, Thinking, etc.) — should see smooth warped transitions instead of cross-fades
3. Send rapid HTTP events via curl to test mid-animation interrupts:
   ```bash
   TOKEN=$(cat ~/.claude/clippy-token)
   curl -X POST http://127.0.0.1:7483/event -H "Content-Type: application/json" -H "X-Clippy-Token: $TOKEN" -d '{"type":"pre_tool","tool":"Bash"}'
   sleep 1
   curl -X POST http://127.0.0.1:7483/event -H "Content-Type: application/json" -H "X-Clippy-Token: $TOKEN" -d '{"type":"pre_tool","tool":"Read"}'
   ```
4. Open Debug Log window to verify events are flowing and transitions aren't stalling
5. Check that identical-frame transitions (idle → idle) are instant (no visible morph)

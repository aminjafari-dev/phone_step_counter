# Liquid Glass in Flutter: How It Works + How To Build It Without Any Package

This document explains two things:

1. **How `liquid_glass_renderer` works internally** (based on its source code).
2. **How you can build a similar liquid-glass UI yourself** using only Flutter + custom shaders (no third-party glass package).

---

## 1) What the package actually does

At a high level, the package uses a **two-pass rendering pipeline**:

- **Pass A (geometry pass):** Build a texture that stores per-pixel glass geometry data (displacement, height, alpha).
- **Pass B (final pass):** Sample background pixels, offset them using displacement, apply tint/saturation/highlights, output final glass color.

This architecture exists because recomputing geometry every frame is expensive. The package tries to cache geometry and only rebuild when shape/layout/settings require it.

---

## 2) Key source files and responsibilities

The following are the most important files in the installed package:

- `lib/src/liquid_glass.dart`
  - Main `LiquidGlass` widget.
  - Supports:
    - `LiquidGlass(...)` for normal use inside a parent layer.
    - `LiquidGlass.grouped(...)` for blended groups.
    - `LiquidGlass.withOwnLayer(...)` for standalone convenience.
- `lib/src/rendering/liquid_glass_layer.dart`
  - `LiquidGlassLayer` creates the rendering scope for multiple glass shapes.
  - Falls back to `FakeGlass` when shader filtering is unavailable.
- `lib/src/rendering/liquid_glass_render_object.dart`
  - Base render object that assembles shape geometry, caches matte images, sets shader uniforms, and paints.
- `lib/src/internal/render_liquid_glass_geometry.dart`
  - Geometry caching model (`UnrenderedGeometryCache`, `RenderedGeometryCache`).
  - Rebuild rules and shape data structures.
- `lib/src/liquid_glass_blend_group.dart`
  - Coordinates multiple grouped shapes and blending distance.
  - Enforces max shape count (16).
- `lib/assets/shaders/liquid_glass_geometry_blended.frag`
  - Precompute displacement/height/alpha for blended shapes.
- `lib/assets/shaders/liquid_glass_final_render.frag`
  - Final glass shading pass (refraction + tint + saturation + lighting).
- `lib/src/fake_glass.dart`
  - Lightweight fallback (blur + color/specular approximation, no true refraction).

---

## 3) Render pipeline in plain language

## Step 1: Register and track shapes

Every `LiquidGlass` widget creates/updates a render object (`RenderLiquidGlass`) that:

- Stores shape type/radius and `glassContainsChild`.
- Registers itself into a blend/layer link (`GlassGroupLink` / `GeometryRenderLink`).
- Notifies parent when layout or transform changes.

So the layer always knows *which glass shapes exist and where they are*.

## Step 2: Build geometry cache

The layer gathers all active shape bounds and transforms.  
If geometry changed (layout, transform, certain settings), it rebuilds a matte:

- Runs geometry shader logic over shape data.
- Produces image/texture with encoded displacement + height + alpha.
- Caches it as `RenderedGeometryCache`.

If nothing important changed, it reuses cached geometry.

## Step 3: Final shading pass

The final fragment shader:

- Reads encoded geometry data.
- Decodes displacement vector.
- Samples background texture at displaced UV.
- Applies optional chromatic aberration.
- Applies tint (`glassColor`) and saturation.
- Computes edge lighting from geometry gradient/normal.
- Outputs alpha-blended final pixel.

This is why the effect looks like real refraction instead of just blur.

---

## 4) Why performance can be expensive

Even with caching, liquid glass is costly because:

- Refraction + multi-pass shaders are GPU-heavy on mobile.
- Geometry textures can be large if the covered area is large.
- Animated/moving shapes force rebuilds frequently.
- Grouped shapes can trigger group-wide recompute.

Practical limits seen in source/docs:

- Blend groups support up to **16 shapes**.
- Impeller is expected for proper support.
- Motion and large blend areas are the main performance killers.

---

## 5) Understanding the settings (what matters most)

From `LiquidGlassSettings`, the key visual controls are:

- `thickness`: stronger displacement/refraction.
- `refractiveIndex`: optical bending strength.
- `blur`: frosted look (independent from displacement).
- `glassColor`: tint color/alpha.
- `lightAngle` + `lightIntensity`: specular highlight direction/strength.
- `ambientStrength`: base edge light.
- `saturation`: colorfulness through the glass.
- `chromaticAberration`: color fringe splitting (expensive/noisy if overused).

---

## 6) Build similar UI **without** any package

You can recreate the look with pure Flutter by implementing your own mini-engine.

## Architecture you should build

1. **`GlassLayer` widget**
   - Collects shapes in subtree (or gets explicit shape list).
   - Owns geometry cache texture.
   - Owns final shader.

2. **`GlassShape` widget**
   - Defines shape type + bounds + child.
   - Reports transform/bounds to `GlassLayer`.

3. **Geometry shader (`geometry.frag`)**
   - Input: shape array + global settings.
   - Output texture channels: encoded displacement + height + alpha.

4. **Final shader (`final.frag`)**
   - Input: scene/backdrop + geometry texture + settings.
   - Output: refracted/tinted/highlighted glass pixel.

5. **Caching policy**
   - Rebuild geometry only if:
     - shape set changed,
     - transform changed,
     - `thickness`/`refractiveIndex` changed,
     - DPR changed.

---

## 7) Minimal no-package implementation plan (practical)

## Phase A — Start with “fake glass” first (easiest)

Build this first to validate UX:

- `ClipPath` for your shape.
- `BackdropFilter(ImageFilter.blur(...))`.
- Overlay tinted `Container`.
- Optional manual highlight stroke/gradient.

This gives 70% look for 20% effort.

## Phase B — Add real refraction

Implement custom shaders:

- Geometry pass computes displacement map (normal/height-based).
- Final pass offsets UV into background texture.

In Flutter terms:

- Use `FragmentProgram` + `FragmentShader`.
- Render geometry into offscreen image (picture -> image).
- Pass image as sampler to final shader.

## Phase C — Add blending between shapes

For grouped liquid behavior:

- Use SDF composition of multiple shapes.
- Blend via smooth-min (soft union).
- Derive displacement from SDF gradients.

## Phase D — Optimize

- Clamp max shapes.
- Keep layer bounds tight.
- Quantize updates (don’t rebuild geometry on tiny deltas).
- Avoid continuous animation for large groups.

---

## 8) Pseudo-code skeleton (no third-party package)

```dart
class GlassLayerController extends ChangeNotifier {
  final List<GlassShapeSnapshot> shapes = [];
  ui.Image? geometryCache;
  bool dirty = true;

  void registerOrUpdate(GlassShapeSnapshot shape) {
    // upsert + mark dirty when meaningful data changed
    dirty = true;
    notifyListeners();
  }

  void remove(String id) {
    shapes.removeWhere((s) => s.id == id);
    dirty = true;
    notifyListeners();
  }
}

class GlassLayer extends StatefulWidget {
  final Widget child;
  final GlassSettings settings;
  const GlassLayer({super.key, required this.child, required this.settings});
}

class _GlassLayerState extends State<GlassLayer> {
  late final GlassLayerController controller;
  FragmentShader? geometryShader;
  FragmentShader? finalShader;

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      foregroundPainter: FinalGlassPainter(
        controller: controller,
        settings: widget.settings,
        geometryShader: geometryShader,
        finalShader: finalShader,
      ),
      child: widget.child,
    );
  }
}
```

Painter concept:

1. If dirty => rebuild geometry texture (offscreen).
2. Bind uniforms/samplers to final shader.
3. Draw fullscreen or clipped rect where glass exists.

---

## 9) Draggable 100x100 glass square (no package concept)

For your exact UI goal:

- Keep a `Offset position`.
- Wrap square in `GestureDetector(onPanUpdate: ...)`.
- Draw square via your own glass implementation (`GlassShape`).
- Clamp position to viewport.

If you use “fake first” strategy, this is very easy and gives immediate UX feedback before full shader refraction.

---

## 10) Common mistakes to avoid

- Treating blur as refraction (they are different).
- Rebuilding geometry every frame unnecessarily.
- Large full-screen layers for tiny glass widgets.
- Too many blended shapes in one group.
- Ignoring DPI/pixel snapping in geometry textures.
- Designing effect with no background content behind glass.

---

## 11) Suggested roadmap for your project

1. Build `FakeGlass`-style custom widget (no package) in your app.
2. Add draggable square behavior (already done in your UI).
3. Add custom shader files (`geometry.frag`, `final.frag`).
4. Implement one-shape refraction.
5. Add multi-shape blending.
6. Add cache invalidation rules + profiling.

This order gives fast visible progress while controlling complexity.

---

## 12) References

- Package page: [liquid_glass_renderer on pub.dev](https://pub.dev/packages/liquid_glass_renderer)
- Your installed local package source (inspected directly from pub cache):
  - `liquid_glass_renderer-0.2.0-dev.4/lib/src/...`
  - `liquid_glass_renderer-0.2.0-dev.4/lib/assets/shaders/...`


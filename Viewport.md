[← Camera](Camera) · [Audio →](Audio)

A `Viewport` fits world coordinates into a rectangle of screen pixels. It decides how your game scales when the window changes size. These **1.0.0.0** snippets extend [Getting Started](Getting-Started); use [Assets](Assets)'s `logo` texture and `batch` if you want visible drawing.

## Fit a fixed game world

Import `FitViewport` from `valthorne.viewport`, `BufferUtils` from LWJGL, `java.nio.IntBuffer`, and statically import `glfwGetFramebufferSize` from GLFW. Add:

```java
private final FitViewport viewport = new FitViewport(320f, 180f); // Fixed logical game view.
private final IntBuffer framebufferWidth = BufferUtils.createIntBuffer(1); // Reused physical width output.
private final IntBuffer framebufferHeight = BufferUtils.createIntBuffer(1); // Reused physical height output.
private int pixelWidth; // Last width used for layout.
private int pixelHeight; // Last height used for layout.
```

At the beginning of `render`, replace the starter's clear with:

```java
glfwGetFramebufferSize(Window.getAddress(), framebufferWidth, framebufferHeight);
int width = framebufferWidth.get(0);
int height = framebufferHeight.get(0);
if (width <= 0 || height <= 0) return;
if (width != pixelWidth || height != pixelHeight) {
    pixelWidth = width;
    pixelHeight = height;
    viewport.update(width, height);
}
Window.clear(Color.NAVY);
```

This uses actual framebuffer pixels, including high-DPI scaling, and recalculates layout only on change. Ordinary mouse input remains in logical window units; convert it before picking, as shown below. Very tiny windows can produce a rounded zero-sized fitted rectangle, so check the rectangle before drawing.

## Draw inside the view

After the setup above, add this to `render`:

```java
if (logo == null || viewport.getWidth() <= 0 || viewport.getHeight() <= 0) return;
viewport.bind();
try {
    batch.begin();
    try {
        batch.draw(logo, 0f, 0f, 320f, 180f);
    } finally {
        batch.end();
    }
} finally {
    viewport.unbind();
}
```

Your drawing now uses a 320 × 180 world, regardless of the window's size. `bind` applies the viewport/projection; `unbind` restores the previous state. The batch must finish **before** leaving the scope. Clear the whole frame before binding so unused fit margins have a deliberate background.

If you already have a drawing method, you can retain a `DrawFunction` field (`this::drawWorld`) and use `viewport.render(worldDraw)` instead of writing the outer bind/finally scope. Import `valthorne.graphics.DrawFunction`. Keep the batch's begin/end inside that drawing method. Do not allocate a new callback each frame.

## Choose a scaling strategy

Replace the viewport field with the appropriate class from `valthorne.viewport`:

| Your content | Viewport | Result |
| --- | --- | --- |
| Fixed board that must remain visible | `new FitViewport(320f, 180f)` | Keeps proportions; leaves margins. |
| Background that must cover the screen | `new FillViewport(320f, 180f)` | Keeps proportions; crops outer edges. |
| Stretchable canvas | `new StretchViewport(320f, 180f)` | Shows everything; proportions can change. |
| Pixel art | `new IntegerFitViewport(320f, 180f)` | Prefers whole-number enlargement; falls back to fractional fit below one full copy. |
| Screen-sized tool | `new ScreenViewport(320, 180)` | Uses supplied screen dimensions as world dimensions. |

Declare the field as `Viewport` if you switch strategies at runtime. These objects need no native disposal. Pixel art also needs suitable texture filtering, aligned sprite/camera positions, and suitable zoom; integer scaling alone is not enough.

For an `IntegerFitViewport` preference, call `integerScalingEnabled(false)` to allow ordinary fractional fit, then `update(pixelWidth, pixelHeight)` to recalculate. The default physical-pixel setup keeps `framebufferScale` at one.

![Native comparison of Fit, Fill, Stretch, and IntegerFit viewports.](https://raw.githubusercontent.com/wiki/tehnewb/Valthorne/images/viewport-comparison.png)

Each panel draws the same [320 × 180 test image](https://raw.githubusercontent.com/wiki/tehnewb/Valthorne/images/example-world.png) into a 500 × 320 output with Valthorne 1.0.0.0. Compare the circle and outer border: fit leaves margins, fill crops, stretch distorts, and integer fit keeps a whole-number scale.

## Attach a camera

Import `valthorne.camera.OrthographicCamera` and add:

```java
private final OrthographicCamera camera = new OrthographicCamera(); // Centered world view.
```

In `init`:

```java
camera.setCenter(160f, 90f);
viewport.setCamera(camera);
```

Move/zoom the camera during update; the next viewport bind rebuilds and applies it. Assign it to the actual viewport. In this release, `Scene.setCamera` does not automatically reconnect its viewport ([#23](https://github.com/tehnewb/Valthorne/issues/23)). See [Camera](Camera) for following, zoom, and HUD examples.

## Convert a mouse position to the world

After the latest framebuffer layout, use this in a click handler or other application-thread input action. Import `org.joml.Vector2f` and `valthorne.Mouse`:

```java
if (Window.getWidth() <= 0 || Window.getHeight() <= 0) return;
if (viewport.getWidth() <= 0 || viewport.getHeight() <= 0) return;
float x = Mouse.getX() * (float) pixelWidth / Window.getWidth();
float y = Mouse.getY() * (float) pixelHeight / Window.getHeight();
Vector2f point = viewport.screenToWorld(x, y);
if (point != null) {
    // Use point.x and point.y for your world action here.
}
```

The conversion includes fit margins/fill cropping and an ordinary centered world camera. Refresh layout before input conversion if a resize has occurred since your last render. `screenToWorld` returns null outside the view; inclusive edges count as inside. It returns a reused vector, so copy coordinates if keeping them beyond the next conversion.

For a drag already captured by your application, use `screenToWorldUnclipped(x, y)` to continue outside the rectangle. End capture on button release or focus loss. Do not use the generic conversion for UI/custom camera projections; see the dedicated HUD conversion on [Camera](Camera).

## Advanced: side-by-side panels

Add two independent `FitViewport(320f, 180f)` fields, `leftView` and `rightView`. During layout, using physical `width` and `height` from the first example:

```java
int half = width / 2;
if (half <= 0 || width - half <= 0 || height <= 0) return;
leftView.update(half, height);
rightView.update(width - half, height);
rightView.setPosition(half + rightView.getX(), rightView.getY());
```

Clear once, then draw each panel with its own bind/unbind scope using the earlier drawing pattern. Check each fitted rectangle is positive. Separate viewports keep layout and saved rendering state independent.

## Advanced: clip a static panel

For an **untransformed, camera-free** view, put this inside a begun batch while the viewport is bound:

```java
batch.flush();
if (viewport.beginScissor(40f, 30f, 80f, 40f)) {
    try {
        batch.draw(logo, 0f, 0f, 320f, 180f);
        batch.flush();
    } finally {
        viewport.endScissor();
    }
}
```

Flushing before the clip keeps earlier draws outside it; flushing before ending keeps clipped draws inside it. The release's scissor conversion ignores camera transforms ([#21](https://github.com/tehnewb/Valthorne/issues/21)). Do not nest scissors on the same viewport: it has one saved state slot, not a stack ([#24](https://github.com/tehnewb/Valthorne/issues/24)). The same restriction applies to recursive bind/render on one instance ([#26](https://github.com/tehnewb/Valthorne/issues/26)).

## Advanced: world-size and coordinate preferences

In a settings action, after validating finite positive dimensions, use:

```java
viewport.setWorldSize(640f, 360f);
viewport.update(pixelWidth, pixelHeight);
```

Setters defer layout changes. ScreenViewport replaces world size again on update. Zero, NaN, and infinite dimensions/zoom are not consistently rejected ([#22](https://github.com/tehnewb/Valthorne/issues/22)).

IntegerFitViewport can alternatively use logical update/input dimensions plus an explicit physical/logical `framebufferScale`. That changes native viewport application but not inherited scissor conversion ([#25](https://github.com/tehnewb/Valthorne/issues/25)). Keep the simpler physical-pixel policy above unless you need the alternative and own its clipping conversion. The default native viewport's logical-size limitation is tracked in [#4](https://github.com/tehnewb/Valthorne/issues/4).

[Viewport package](https://github.com/tehnewb/Valthorne/tree/main/src/main/java/valthorne/viewport)

[← Camera](Camera) · [Audio →](Audio)

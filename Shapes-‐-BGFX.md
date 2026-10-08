[← Animation](Animation) · [Lighting →](Lighting)

Valthorne's `BgfxShapeRenderer` draws solid-color shapes through bgfx while sharing the OpenGL context created by `JGL`. Use it when you want this shape-rendering path; ordinary sprites and text still use their existing renderers.

These examples were compiled and run against published **1.2.0.4** and extend `MyGame` from [Getting Started](Getting-Started#3-create-the-application). The integration selects **OpenGL** internally. It does not offer a switch to Vulkan, DirectX, or Metal. Windows, macOS, and Linux/X11 have native-context integration; Linux/Wayland is rejected. A graphics device with instancing support is required. The example below was verified on Windows.

## Draw two shapes

Add these imports to `MyGame`:

```java
import valthorne.graphics.bgfx.BgfxShapeRenderer;
import valthorne.math.geometry.Border;
import valthorne.math.geometry.Circle;
import valthorne.math.geometry.Rectangle;
import valthorne.math.geometry.Polygon;
import valthorne.math.geometry.Shape;
import org.joml.Matrix4f;
import org.joml.Vector2f;
import org.joml.Vector3f;
import java.util.List;
import valthorne.graphics.texture.Texture;
import valthorne.graphics.texture.TextureBatch;
import valthorne.graphics.texture.TextureRegion;
import valthorne.graphics.texture.TextureUtility;
```

Keep the skeleton's `Window` and `Color` imports. Add fields above the methods:

```java
private BgfxShapeRenderer shapes; // Owns the bgfx runtime and drawing buffers.
private Rectangle box; // Reused rectangle geometry and fill color.
private Circle disc; // Reused sampled-circle geometry and fill color.
```

Put this in `init()`:

```java
shapes = new BgfxShapeRenderer();
box = new Rectangle(24f, 32f, 160f, 96f);
box.setColor(new Color(0.15f, 0.75f, 0.85f, 1f));
disc = new Circle(144f, 56f, 52f, 48);
disc.setColor(new Color(1f, 0.55f, 0.2f, 0.7f));
```

The circle's position is the bottom-left of its bounding square, so its center is `(196,108)`. The last argument selects 48 perimeter segments. Create these objects once; avoid rebuilding them in every `render()` call.

Replace the body of `render()` with:

```java
Window.clear(Color.NAVY);
shapes.begin();
shapes.draw(box);
shapes.draw(disc);
shapes.end();
```

Shapes are submitted in order. The translucent orange circle blends over the rectangle where they overlap. `begin()` uses the current `Window` projection, viewport, and scissor; apply your [Camera](Camera) and [Viewport](Viewport) before beginning the batch. The default 2D batch does not use depth testing.

![Actual bgfx output through Valthorne](https://raw.githubusercontent.com/wiki/tehnewb/Valthorne/images/bgfx-shapes.png)

Put this in `dispose()`:

```java
shapes.close();
```

The renderer owns its bgfx runtime, programs, buffers, and internal cached geometry. The Java shape objects do not need disposal. Create, draw, and close the renderer on the same graphics thread while the original OpenGL context is current. Only one `BgfxShapeRenderer` can be active at a time.

## Change existing shapes

For a rotating rectangle, add this to `update(float delta)`:

```java
box.setRotation(box.getRotation() + 45f * delta);
```

This advances the angle by 45 degrees per second. The next draw uses the changed geometry. bgfx has no separate `update(delta)` call for this renderer.

For a border, add this once after the rectangle is created in `init()`:

```java
box.setBorder(new Border(Color.WHITE, 3f));
```

The border is centered on the shape's boundary. Rotated shapes and bordered shapes use the polygon path rather than the compact rectangle/circle path. Reuse the shape and border instead of recreating them each frame.

Geometry and colors are copied when `draw()` is called. If you change a shape afterward, that change affects its next submission, not the already queued draw.

## Mix shapes with sprites

Finish each renderer's batch before beginning the next. For example, finish a `TextureBatch` containing background sprites, run the `shapes.begin()` / `draw()` / `end()` sequence above, then start another texture batch for foreground sprites or labels.

`shapes.end()` executes its queued commands immediately and restores the covered OpenGL state. It does not clear the window or present a frame; `JGL` still handles presentation. Keep your clear call at the beginning of `render()`. This integration targets the window framebuffer, so use a separate approach for off-screen rendering.

Always pair `begin()` with `end()`. If your code intentionally abandons an open batch, use:

```java
shapes.cancel();
```

`cancel()` drops queued submissions without drawing them; it does not undo shapes from an already completed batch. Do not nest `begin()` calls or leave a texture batch open across bgfx drawing.

## Inspect a completed batch

After `end()`, you can read the most recent batch's counters when investigating performance:

```java
int drawCalls = shapes.getLastDrawCalls();
long uploadedBytes = shapes.getLastUploadedBytes();
```

These describe submissions and uploads, not a GPU timing measurement. Avoid printing them every frame. Keep shape boundaries finite and use simple valid polygons; unsupported geometry can throw during submission.

The published artifact includes the required bgfx shader binaries and LWJGL bgfx dependency. No external shader compiler or shader download is needed for this example. If initialization fails, check the current graphics context, platform, instancing support, and whether another renderer is already live. Keep the original failure rather than silently continuing with an unusable renderer.

See the [bgfx source package](https://github.com/tehnewb/Valthorne/tree/main/src/main/java/valthorne/graphics/bgfx) for the lower-level APIs.

## Draw a concave polygon

Add a field:

```java
private Polygon corner; // Reused L-shaped polygon boundary.
```

In `init()`, after creating the renderer:

```java
corner = new Polygon(new Vector2f(24f, 32f), new Vector2f(120f, 32f), new Vector2f(120f, 64f), new Vector2f(64f, 64f), new Vector2f(64f, 128f), new Vector2f(24f, 128f));
corner.setColor(new Color(0.25f, 0.85f, 0.4f, 1f));
```

Instead of the two shape draws, use this complete render body:

```java
Window.clear(Color.NAVY);
shapes.begin();
shapes.draw(corner);
shapes.end();
```

The renderer triangulates this concave boundary. List vertices around the perimeter; use finite points without self-intersections or holes. Keep the polygon and its vectors alive for reuse. The polygon retains the supplied vectors, so later edits change its next draw.

## Submit a triangle

Add fields:

```java
private Vector3f triangleA; // Reused first triangle position.
private Vector3f triangleB; // Reused second triangle position.
private Vector3f triangleC; // Reused third triangle position.
private Color triangleColor; // Reused triangle tint.
```

In `init()`:

```java
triangleA = new Vector3f(176f, 24f, 0f);
triangleB = new Vector3f(296f, 24f, 0f);
triangleC = new Vector3f(236f, 112f, 0f);
triangleColor = new Color(1f, 0.7f, 0.2f, 1f);
```

Inside an open `shapes.begin()` / `end()` batch:

```java
shapes.triangle(triangleA, triangleB, triangleC, triangleColor);
```

Use zero Z for this 2D example. The positions and color are copied at submission, so the vectors can be reused without allocating new ones every frame.

![Native concave polygon and triangle output](https://raw.githubusercontent.com/wiki/tehnewb/Valthorne/images/bgfx-polygon-triangle.png)

## Choose your own projection

Add fields:

```java
private Matrix4f view; // Reused world-to-view matrix.
private Matrix4f projection; // Reused OpenGL-style projection matrix.
```

In `init()`:

```java
view = new Matrix4f()
        .translation(-16f, 0f, 0f);
projection = new Matrix4f()
        .ortho2D(0f, 320f, 0f, 208f);
```

Replace the render body with:

```java
Window.clear(Color.NAVY);
shapes.begin(view, projection, false);
shapes.draw(box);
shapes.draw(disc);
shapes.end();
```

This views a 320 × 208 world rectangle and shifts the shapes left by 16 world units. `false` disables depth testing. These matrices replace the default Window projection for this batch; the current viewport still controls where the result is drawn. Rebuild matrices when your camera or intended world extent changes, rather than allocating them per frame.

## Submit a reused collection

After adding the polygon recipe, add a field:

```java
private List<Shape> sceneShapes; // Stable ordered references to existing shapes.
```

In `init()`, after creating all three shapes:

```java
sceneShapes = List.of(box, disc, corner);
```

Inside an open bgfx batch, replace individual draw calls with:

```java
shapes.drawAll(sceneShapes);
```

Iteration order controls drawing order. Reuse the collection; its shape references remain live even though the list itself is immutable.

## Put a sprite in front of bgfx shapes

For this optional recipe, download the [sword sheet used by Animation](https://raw.githubusercontent.com/wiki/tehnewb/Valthorne/images/sword-attack-sheet.png) to `assets/animation/sword-attack.png`. Add fields:

```java
private Texture spriteSheet; // Owns the optional sprite texture.
private TextureRegion sprite; // Borrows the first 351-by-207 frame.
private TextureBatch sprites; // Owns the OpenGL sprite drawing resources.
```

In `init()`:

```java
spriteSheet = new Texture("assets/animation/sword-attack.png");
sprite = TextureUtility.split(spriteSheet, 1, 16)[0][0];
sprites = new TextureBatch(100);
```

Replace the render body with:

```java
Window.clear(Color.NAVY);
sprites.begin();
sprites.draw(sprite, 0f, 0f, 351f, 207f);
sprites.end();
shapes.begin();
shapes.draw(box);
shapes.draw(disc);
shapes.end();
sprites.begin();
sprites.draw(sprite, 128f, 96f, 175.5f, 103.5f);
sprites.end();
```

The first sprite sits behind the shapes; the second is half-sized and drawn in front. Each batch ends before the next begins. Both copies borrow one texture, preserving the frame's aspect ratio.

Add this to `dispose()` before closing `shapes`:

```java
sprites.dispose();
spriteSheet.dispose();
```

The borrowed region needs no separate disposal.

---

[← Animation](Animation) · [Lighting →](Lighting)

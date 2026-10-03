`Viewport` connects a logical drawing area to a rectangle on the screen. Use it to keep a game's proportions while resizing, crop a decorative background, enlarge pixel art by whole numbers, or draw content in separate panels. The viewport also supplies a matching world-coordinate conversion for ordinary bottom-left views.

These examples target **Valthorne 1.0.0.0**. Follow [Getting Started](Getting-Started) for dependency and launch instructions. For moving or zooming the visible world, see [Camera](Camera); a viewport chooses where the view is drawn and how it scales.

- [Run the scaling comparison](#compare-the-scaling-choices-in-one-application)
- [Choose a strategy](#choose-a-strategy-for-the-content)
- [Handle high-DPI coordinates](#keep-logical-dimensions-and-physical-pixels-separate)
- [Scale pixel art](#give-pixel-art-a-whole-number-scale)
- [Scope rendering](#finish-drawing-before-leaving-the-viewport)
- [Clear margins](#clear-the-unused-margins-deliberately)
- [Connect a camera](#connect-a-world-camera-to-the-same-viewport)
- [Convert clicks](#pick-a-point-without-losing-letterbox-or-crop-offsets)
- [Continue a captured drag](#continue-a-captured-drag-outside-the-view)
- [Draw two panels](#draw-into-two-side-by-side-panels)
- [Clip a panel](#clip-a-static-panel-inside-an-ordinary-world-view)
- [Change world size](#change-logical-world-size-through-a-settings-action)

## Compare the scaling choices in one application

Create `assets/square.png` in your working directory: a small opaque white-square PNG, such as 8 × 8 pixels. The example reuses it for tinted rectangles.

Save this as `ViewportExample.java`. Release 1 through 5 to choose a scaling strategy, click to move the orange marker, and resize the window. Escape closes normally:

```java
import org.joml.Vector2f;
import org.lwjgl.BufferUtils;
import valthorne.Application;
import valthorne.JGL;
import valthorne.JGLConfiguration;
import valthorne.Keyboard;
import valthorne.Mouse;
import valthorne.Window;
import valthorne.event.EventHandler;
import valthorne.event.EventTypes;
import valthorne.event.events.KeyReleaseEvent;
import valthorne.event.events.MousePressEvent;
import valthorne.graphics.Color;
import valthorne.graphics.texture.Texture;
import valthorne.graphics.texture.TextureBatch;
import valthorne.viewport.FillViewport;
import valthorne.viewport.FitViewport;
import valthorne.viewport.IntegerFitViewport;
import valthorne.viewport.ScreenViewport;
import valthorne.viewport.StretchViewport;
import valthorne.viewport.Viewport;

import java.nio.IntBuffer;

import static org.lwjgl.glfw.GLFW.glfwGetFramebufferSize;

/**
 * Compares five viewport strategies using the same drawing and input path.
 * Release 1 through 5 to select a strategy, click to move the orange marker,
 * and resize to see fitting, cropping, stretching, and pixel scaling. The
 * application owns its texture, batch, and event handlers; viewport state is
 * reused and needs no disposal. Render rectangles use framebuffer pixels, and
 * logical mouse input is converted to that same space before picking.
 */
public final class ViewportExample implements Application {
    private final Viewport[] choices = {new FitViewport(320f, 180f), new FillViewport(320f, 180f), new StretchViewport(320f, 180f), new IntegerFitViewport(320f, 180f), new ScreenViewport(320, 180)}; // Preallocated scaling choices.
    private final IntBuffer framebufferWidth = BufferUtils.createIntBuffer(1); // Reused framebuffer-width output.
    private final IntBuffer framebufferHeight = BufferUtils.createIntBuffer(1); // Reused framebuffer-height output.
    private Viewport viewport = choices[0]; // Active rendering and picking strategy.
    private int pixelWidth; // Cached framebuffer width used for layout and pointer conversion.
    private int pixelHeight; // Cached framebuffer height used for layout and pointer conversion.
    private boolean layoutDirty = true; // Whether a strategy change requires another layout update.
    private float markerX = 160f; // Marker center in the active viewport's world coordinates.
    private float markerY = 90f; // Marker center in the active viewport's world coordinates.
    private Texture square; // Owned white-square image reused for tinted rectangles.
    private TextureBatch batch; // Application-owned reusable drawing batch.
    private final EventHandler<KeyReleaseEvent> commands = this::handleCommand; // Retained strategy/exit release handler.
    private final EventHandler<MousePressEvent> clicks = event -> {
        if (event.getButton() == Mouse.LEFT) moveMarker(event.getX(), event.getY());
    }; // Retained click handler using bottom-left logical input.

    /**
     * Opens the viewport comparison on the process main thread.
     *
     * @param args unused command-line arguments
     */
    public static void main(String[] args) {
        /*
         * Keep native rendering and input interaction on JGL's context thread.
         * The white image is loaded later when the context exists.
         */
        JGLConfiguration config = JGLConfiguration.defaults()
                .title("1 Fit - 2 Fill - 3 Stretch - 4 Integer - 5 Screen - click: move")
                .size(1000, 600)
                .audioEnabled(false);
        JGL.init(new ViewportExample(), config);
    }

    @Override
    public void init() {
        square = new Texture("assets/square.png");
        try {
            batch = new TextureBatch(32);
            JGL.subscribe(EventTypes.KEY_RELEASE, commands);
            JGL.subscribe(EventTypes.MOUSE_PRESS, clicks);
        } catch (RuntimeException | Error failure) {
            try {
                if (batch != null) batch.dispose();
            } finally {
                square.dispose();
            }
            throw failure;
        }
    }

    @Override
    public void update(float delta) {
        // Event handlers own this comparison's strategy and marker changes.
    }

    @Override
    public void render() {
        Window.clear(Color.NAVY);
        if (!refreshLayout()) return;
        viewport.bind();
        try {
            drawWorld();
        } finally {
            viewport.unbind();
        }
    }

    @Override
    public void dispose() {
        JGL.unsubscribe(EventTypes.KEY_RELEASE, commands);
        JGL.unsubscribe(EventTypes.MOUSE_PRESS, clicks);
        try {
            batch.dispose();
        } finally {
            square.dispose();
        }
    }

    /**
     * Lays out the active strategy when physical dimensions or selection change.
     *
     * @return whether the drawable viewport has positive dimensions
     */
    private boolean refreshLayout() {
        glfwGetFramebufferSize(Window.getAddress(), framebufferWidth, framebufferHeight);
        int width = framebufferWidth.get(0);
        int height = framebufferHeight.get(0);
        if (width <= 0 || height <= 0) return false;
        if (layoutDirty || width != pixelWidth || height != pixelHeight) {
            pixelWidth = width;
            pixelHeight = height;
            viewport.update(width, height);
            layoutDirty = false;
        }
        return viewport.getWidth() > 0 && viewport.getHeight() > 0;
    }

    /**
     * Draws a full-world background, two corner landmarks, and a movable square.
     * Every queued draw finishes before the viewport scope ends.
     */
    private void drawWorld() {
        float width = viewport.getWorldWidth();
        float height = viewport.getWorldHeight();
        batch.begin();
        try {
            batch.draw(square, 0f, 0f, width, height, Color.DARK_GRAY);
            batch.draw(square, 8f, 8f, 16f, 16f, Color.CYAN);
            batch.draw(square, width - 24f, height - 24f, 16f, 16f, Color.GREEN);
            batch.draw(square, markerX - 12f, markerY - 12f, 24f, 24f, Color.ORANGE);
        } finally {
            batch.end();
        }
    }

    /**
     * Chooses a preallocated scaling strategy without repeating on a held key.
     *
     * @param event application-thread key release
     */
    private void handleCommand(KeyReleaseEvent event) {
        int index = event.getKey() - Keyboard.KEY_1;
        if (index >= 0 && index < choices.length) {
            viewport = choices[index];
            layoutDirty = true;
            if (refreshLayout()) {
                markerX = viewport.getWorldWidth() * 0.5f;
                markerY = viewport.getWorldHeight() * 0.5f;
            }
            Window.setTitle("Viewport: " + viewport.getClass().getSimpleName() + " - 1 to 5: select - click: move");
        }
        if (event.getKey() == Keyboard.ESCAPE) Window.requestClose();
    }

    /**
     * Maps logical pointer coordinates through the active physical viewport.
     *
     * @param x bottom-left logical window X
     * @param y bottom-left logical window Y
     */
    private void moveMarker(float x, float y) {
        if (Window.getWidth() <= 0 || Window.getHeight() <= 0 || !refreshLayout()) return;
        float screenX = x * pixelWidth / Window.getWidth();
        float screenY = y * pixelHeight / Window.getHeight();
        Vector2f point = viewport.screenToWorld(screenX, screenY);
        if (point == null) return;
        markerX = Math.max(0f, Math.min(viewport.getWorldWidth(), point.x));
        markerY = Math.max(0f, Math.min(viewport.getWorldHeight(), point.y));
    }
}
```

The first four strategies keep a 320 × 180 logical world. The fifth, `ScreenViewport`, replaces its world dimensions with the latest screen dimensions passed to `update()`. Consequently its 24-unit marker is 24 framebuffer pixels wide, while the other strategies enlarge those same world units.

Selecting a strategy recenters the marker in that strategy's world. A later resize keeps its stored world position. Corner landmarks make cropping easy to see; the orange square shows when a stretch changes proportions. All five objects are created once. Switching does not recreate textures or drawing batches.

The native framebuffer query uses two reusable buffers. Layout is recomputed only when the framebuffer dimensions or active strategy change. Input events refresh layout before converting their coordinates, so they do not intentionally use an obsolete resize cache.

## Choose a strategy for the content

| Situation | Strategy | What changes on resize |
| --- | --- | --- |
| A puzzle board or fixed game view that must remain completely visible | `FitViewport` | Preserves aspect ratio and leaves unused margins. |
| A background that should cover the window even if its edges disappear | `FillViewport` | Preserves aspect ratio by extending the viewport beyond the screen on one axis. |
| A deliberately stretchable canvas | `StretchViewport` | Fills the screen with the complete world, distorting its aspect ratio when needed. |
| A fixed-resolution pixel-art game | `IntegerFitViewport` | Prefers the largest whole-number enlargement that fits; falls back to fractional fitting below one full-size copy. |
| A drawing tool where one world unit should represent one supplied screen unit | `ScreenViewport` | Uses the full rectangle and overwrites world dimensions to match the update dimensions. |

For a 320 × 180 world inside a 1000 × 600 framebuffer, the actual release computes:

| Strategy | Screen rectangle `(x, y, width, height)` | Result |
| --- | --- | --- |
| Fit | `(0, 19, 1000, 562)` | Thin horizontal margins. |
| Fill | `(-33, 0, 1066, 600)` | Left/right world edges cropped by the framebuffer. |
| Stretch | `(0, 0, 1000, 600)` | All content visible with unequal horizontal/vertical scale. |
| Integer Fit | `(20, 30, 960, 540)` | Three physical pixels per world unit, with centered margins. |
| Screen | `(0, 0, 1000, 600)` | World size becomes 1000 × 600. |

Integer rounding can leave one extra margin pixel on a side. Save actual framebuffer dimensions separately; do not infer them from `viewport width + twice its X offset`.

`Viewport` itself is abstract. Use a concrete strategy unless you genuinely need a different layout algorithm. The base class holds rendering scope, coordinate conversion, optional camera association, and scissor support shared by those strategies.

## Keep logical dimensions and physical pixels separate

The starter uses this consistent policy:

1. Query the framebuffer's physical dimensions.
2. Pass those dimensions to `viewport.update(...)`.
3. Render through the resulting physical viewport rectangle.
4. Multiply logical mouse coordinates by framebuffer/window scale before picking.

On a high-DPI display, `Window.getWidth()` can differ from framebuffer width. Passing logical dimensions to an ordinary viewport's native `glViewport` can produce a view that covers only part of the framebuffer. The release's own default viewport also has this limitation ([issue #4](https://github.com/tehnewb/Valthorne/issues/4)); the explicit viewport scope in this example supplies its own physical rectangle.

Polling framebuffer size also catches scale changes without a logical window resize. It does not replace callbacks owned by Valthorne. A resize-listener workflow must initialize layout once and independently account for framebuffer-only changes. Do not use APIs added only in an unpublished checkout when targeting 1.0.0.0.

Guard positive framebuffer dimensions before layout and drawing. Guard finite positive world dimensions when accepting external settings; the viewport constructors/setters do not consistently validate them. Degenerate world dimensions can make projections or conversions invalid ([issue #22](https://github.com/tehnewb/Valthorne/issues/22)).

## Give pixel art a whole-number scale

To use only the pixel-art strategy, replace the starter's active-field initialization with:

```java
private Viewport viewport = choices[3]; // Starts with the preallocated integer-fit strategy.
```

The starter passes physical framebuffer dimensions and leaves `framebufferScale` at its default one. This gives whole-number enlargement in **physical pixels** when one full copy fits. `Texture` uses nearest filtering by default in this release. Fractional camera positions, fractional sprite positions, non-integer zoom, or an unsuitable texture filter can still make pixel art uneven; a viewport alone does not guarantee every draw is pixel aligned.

For a user preference that permits fractional fitting, use this method inside the starter:

```java
/**
 * Changes the integer-fit preference and invalidates its next layout.
 *
 * @param enabled whether to prefer whole-number enlargement
 */
private void applyIntegerPreference(boolean enabled) {
    IntegerFitViewport integer = (IntegerFitViewport) choices[3];
    integer.integerScalingEnabled(enabled);
    layoutDirty = true;
}
```

Call it when a settings option changes. The setter does not recompute the rectangle itself; the next `refreshLayout()` updates the active strategy. If the integer strategy is inactive, selecting it also marks layout dirty. With integer mode disabled, its layout follows ordinary Fit behavior.

### Optional: keep IntegerFitViewport input in logical window coordinates

`IntegerFitViewport.framebufferScale(...)` supports another policy: compute its rectangle in logical window units and scale only its native viewport when applying it. For a standalone integer viewport, the layout sequence is:

```java
int windowWidth = Window.getWidth();
int windowHeight = Window.getHeight();
int physicalWidth = framebufferWidth.get(0);
int physicalHeight = framebufferHeight.get(0);
if (windowWidth > 0 && windowHeight > 0 && physicalWidth > 0 && physicalHeight > 0) {
    integer.framebufferScale((float) physicalWidth / windowWidth, (float) physicalHeight / windowHeight);
    integer.update(windowWidth, windowHeight);
}
```

Here `integer` is an `IntegerFitViewport` field, and the two buffers were just filled by `glfwGetFramebufferSize(...)`. Use **unscaled logical** mouse coordinates with its `screenToWorld(...)`; multiplying them by framebuffer scale again would double-scale input. Refresh on both logical size and physical size/scale changes.

This mode chooses integer enlargement in logical units. A non-integer display scale can therefore produce a non-integer physical enlargement. Use the starter's physical policy when physical pixel scaling is the priority. Do not set a non-one `framebufferScale` on a viewport that is already updated in physical pixels.

The inherited scissor helper currently does not multiply its rectangle by this optional framebuffer scale ([issue #25](https://github.com/tehnewb/Valthorne/issues/25)). Keep scissoring out of this logical-coordinate mode unless you explicitly implement the physical clipping conversion. This limitation is separate from ordinary world picking.

## Finish drawing before leaving the viewport

The starter uses a clear rendering scope:

```java
viewport.bind();
try {
    drawWorld();
} finally {
    viewport.unbind();
}
```

`bind()` captures the previous native viewport and Window's shared projection, then applies this viewport. `unbind()` restores those values. End or flush batches while their intended projection remains selected; otherwise queued sprites can use another pass's matrix when they finally draw.

For a shorter equivalent rendering callback, add `import valthorne.graphics.DrawFunction;` and retain a field:

```java
private final DrawFunction worldDraw = this::drawWorld; // Reused scoped drawing callback.
```

Replace `render()` with:

```java
@Override
public void render() {
    Window.clear(Color.NAVY);
    if (!refreshLayout()) return;
    viewport.render(worldDraw);
}
```

Retaining the callback avoids creating a method-reference object on every frame. `render(...)` restores projection/viewport in `finally`, including when its callback throws. These scopes do not promise to restore every OpenGL state changed by arbitrary drawing code.

Use a viewport instance once per active scope. The release stores only one saved projection/viewport slot on each instance, so recursively binding or rendering **the same instance** overwrites its outer snapshot ([issue #26](https://github.com/tehnewb/Valthorne/issues/26)). Separate viewport objects can be used for separate nested scopes, with each object's lifetime properly paired. Sequential world/HUD passes are usually simpler.

## Clear the unused margins deliberately

`Window.clear(...)` clears the currently bound framebuffer's color buffer. A native viewport rectangle does not limit a clear; an enabled scissor test can. Clearing navy **before** binding the world view gives the Fit/Integer margins their background color. Drawing the dark-gray world rectangle fills only the projected view.

Do not clear the whole framebuffer again between two panels unless that is intended. Do not assume `viewport.bind()` also binds an offscreen framebuffer, clears color/depth, or clips every external drawing operation. It applies a native viewport and a shared projection.

## Connect a world camera to the same viewport

Add `import valthorne.camera.OrthographicCamera;` and this field:

```java
private final OrthographicCamera camera = new OrthographicCamera(); // Centered world camera applied by the selected viewport.
```

During `init()`, assign the camera to the fixed-world strategies:

```java
camera.setCenter(160f, 90f);
camera.setZoom(1f);
for (int i = 0; i < 4; i++) choices[i].setCamera(camera);
```

At that center and zoom, the initial 320 × 180 view matches the no-camera fallback. Change the center to pan, or increase zoom to see a smaller region. Each `bind()`/`apply()` rebuilds the camera using that viewport's world dimensions and applies its projection. Rebuilding the camera manually with different dimensions is overwritten on the next application.

Assigning a camera to one viewport does not assign it to others. The loop deliberately excludes Screen because Screen changes world dimensions on update; decide whether that behavior fits your screen-space pass. `viewport.setCamera(null)` restores its fallback projection on later applications.

Ordinary centered `OrthographicCamera` picking accounts for center and zoom, provided input uses the viewport's coordinate policy. UI/custom-camera picking is incorrect in the release's generic conversion ([issue #20](https://github.com/tehnewb/Valthorne/issues/20)), and scissor conversion ignores camera transforms ([issue #21](https://github.com/tehnewb/Valthorne/issues/21)). The [Camera page](Camera) shows a separate top-left HUD conversion. For Scene-based integration, do not assume `Scene.setCamera(...)` reconnects the scene's viewport in this release ([issue #23](https://github.com/tehnewb/Valthorne/issues/23)); this example assigns the actual viewport directly.

## Pick a point without losing letterbox or crop offsets

The starter's `moveMarker` method scales logical pointer coordinates into its physical policy, then calls `screenToWorld(...)`. Fit/Integer margins return null. Fill uses its negative screen offset when mapping a visible click, so the cropped world edges are not mistakenly treated as the screen origin.

The returned `Vector2f` is shared scratch storage. Copy its coordinates immediately; another conversion through that viewport overwrites the same vector. Mouse events are also reused, so keep their values rather than the event itself.

Move the pointer inside the window before testing the first click. In this release, the initial cursor position is not queried from the native device until movement updates the cache ([issue #12](https://github.com/tehnewb/Valthorne/issues/12)).

`screenToWorld(...)` accepts its rectangle edges inclusively and can throw if a zero-sized viewport point reaches the conversion. The starter checks positive layout first. Validate arbitrary external coordinates for finiteness; the conversion does not reject NaN reliably. For mouse input, the engine's cached short coordinates are finite but have the precision/range limitations described on [Mouse and Keyboard](Mouse-and-Keyboard).

## Continue a captured drag outside the view

Start capture only after a press hits a target inside the viewport. Once your application owns a drag, use the unclipped conversion so movement can continue into a letterbox margin or beyond the drawable rectangle. A method in the starter can map captured pointer values as follows:

```java
/**
 * Maps an already captured logical pointer without rejecting viewport margins.
 *
 * @param x bottom-left logical window X
 * @param y bottom-left logical window Y
 * @return shared world coordinate result, or null when drawing is unavailable
 */
private Vector2f capturedPointer(float x, float y) {
    if (Window.getWidth() <= 0 || Window.getHeight() <= 0 || !refreshLayout()) return null;
    float screenX = x * pixelWidth / Window.getWidth();
    float screenY = y * pixelHeight / Window.getHeight();
    return viewport.screenToWorldUnclipped(screenX, screenY);
}
```

Copy the result immediately and apply your own bounds/grab-offset policy. This method does not begin capture, receive off-window events on every platform, or reset a drag on release/focus loss. Retain and clear application capture state as shown in the input page. Do not use the unclipped route to begin arbitrary clicks outside the view.

## Draw into two side-by-side panels

Add two fields to an application that owns `square` and `batch`:

```java
private final FitViewport leftView = new FitViewport(320f, 180f); // Independent left-panel scope and layout.
private final FitViewport rightView = new FitViewport(320f, 180f); // Independent right-panel scope and layout.
```

Inside your `render()` method, after querying physical `width` and `height`, lay out each half. Skip the whole panel pass if either half is unavailable:

```java
int half = width / 2;
if (half <= 0 || width - half <= 0 || height <= 0) return;
leftView.update(half, height);
rightView.update(width - half, height);
rightView.setPosition(half + rightView.getX(), rightView.getY());
```

Each Fit rectangle is centered within its own half. Add the right half's origin **after** its update; updating again would reset that manual position. Give the odd extra pixel to the right half. Update both before rendering or picking after a framebuffer resize.

Still inside `render()`, confirm that each fitted rectangle has positive dimensions. Very narrow panels can round one dimension down to zero. Then draw the scopes sequentially, clearing only once beforehand:

```java
if (leftView.getWidth() <= 0 || leftView.getHeight() <= 0 || rightView.getWidth() <= 0 || rightView.getHeight() <= 0) return;
Window.clear(Color.NAVY);
drawPanel(leftView, Color.GREEN);
drawPanel(rightView, Color.CYAN);
```

Add this method:

```java
/**
 * Draws a colored panel while preserving the surrounding viewport/projection.
 *
 * @param panel positive-sized panel viewport
 * @param color panel background tint
 */
private void drawPanel(Viewport panel, Color color) {
    panel.bind();
    try {
        batch.begin();
        try {
            batch.draw(square, 0f, 0f, 320f, 180f, color);
        } finally {
            batch.end();
        }
    } finally {
        panel.unbind();
    }
}
```

Route input to the panel whose screen rectangle contains the converted pointer, then use **that panel's** `screenToWorld(...)`. Use distinct cameras if each panel follows a different subject. A panel's screen position changes its native rectangle/input offset; it does not move objects in the logical world.

## Clip a static panel inside an ordinary world view

For a single clip region with **no camera assigned** and physical coordinates/default framebuffer scale, replace the starter's `drawWorld()` with:

```java
/**
 * Clips one immediate, untransformed panel region while batches remain scoped.
 */
private void drawWorld() {
    batch.begin();
    try {
        batch.draw(square, 0f, 0f, viewport.getWorldWidth(), viewport.getWorldHeight(), Color.DARK_GRAY);
        batch.flush();
        if (viewport.beginScissor(40f, 30f, 80f, 40f)) {
            try {
                batch.draw(square, 0f, 0f, viewport.getWorldWidth(), viewport.getWorldHeight(), Color.ORANGE);
                batch.flush();
            } finally {
                viewport.endScissor();
            }
        }
    } finally {
        batch.end();
    }
}
```

The clip is `(40, 30, 80, 40)` in the active viewport's world units. The orange full-world rectangle becomes visible only through that region. Calling `batch.begin()` first matters because TextureBatch temporarily disables an already active external scissor test when it begins. Flush queued work before changing the scissor and flush clipped work before ending it.

Only call `endScissor()` after `beginScissor()` returned true. An empty region skips drawing. This helper is appropriate for the untransformed fallback projection used here; it currently ignores camera center/zoom (#21) and IntegerFitViewport's optional non-one framebuffer scale.

Keep this a **single active scissor scope per viewport instance**. The release uses one saved box/enable flag rather than a stack. Nested calls on the same instance overwrite restoration state; even a rejected empty inner intersection can overwrite that state ([issue #24](https://github.com/tehnewb/Valthorne/issues/24)). Do not treat the advertised nesting description as working stack behavior. Intersect clip rectangles in application state and apply one region, or use an explicitly designed clipping owner.

`applyScissor(...)` offers a callback wrapper around begin/end for a simple scope. Retain a `DrawFunction` callback if invoked per frame, and still finish any queued batch draw while the clip is active. The wrapper does not make nested scopes stack-safe.

## Change logical world size through a settings action

For a fixed-world strategy, validate settings at their boundary, then invalidate layout:

```java
/**
 * Changes this fixed-world viewport's finite positive base dimensions.
 *
 * @param width desired world width
 * @param height desired world height
 */
private void applyWorldSize(float width, float height) {
    if (!Float.isFinite(width) || !Float.isFinite(height) || width <= 0f || height <= 0f)
        throw new IllegalArgumentException("World dimensions must be finite and positive");
    viewport.setWorldSize(width, height);
    layoutDirty = true;
}
```

`setWorldSize(...)` stores dimensions but does not immediately recompute the screen rectangle or fallback matrix. Update before the next draw/pick. ScreenViewport intentionally overwrites those dimensions on its next update. Changing one preallocated strategy does not change the other choices in the comparison; keep a shared configuration if your application wants them all to use a new base view.

Likewise, `setSize(...)` and `setPosition(...)` let an application manually arrange a rectangle, but a concrete strategy's next `update(...)` can overwrite it. Set manual panel positions after automatic layout. Viewport getters describe its stored rectangle/world size; they do not query the native window.

Sources: [Viewport implementations](https://github.com/tehnewb/Valthorne/tree/main/src/main/java/valthorne/viewport), [Camera](Camera), [Window](Window), and [Mouse and Keyboard](Mouse-and-Keyboard).

[Camera](Camera) · [Getting Started](Getting-Started) · [Window](Window)

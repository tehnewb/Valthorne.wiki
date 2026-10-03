`Camera` chooses which part of your 2D world you see. Use `OrthographicCamera` to follow a player or pan around a map, and `UIOrthographicCamera` to draw a menu or HUD from a top-left origin. A camera stores a center, zoom, and projection; your renderer or viewport must apply that projection before drawing.

These examples target **Valthorne 1.0.0.0**. Follow [Getting Started](Getting-Started) for the dependency and launch setup. All window, input, camera mutation, and drawing below run on JGL's application thread.

- [Run the camera playground](#follow-a-player-through-a-larger-level)
- [Choose a camera and viewport](#decide-whether-you-need-a-camera-a-viewport-or-both)
- [Control zoom](#understand-zoom-before-connecting-a-slider)
- [Smooth player following](#follow-with-a-soft-delay)
- [Keep the view inside the level](#stop-the-camera-at-the-level-edge)
- [Pan a map editor](#pan-a-map-editor-instead-of-following-a-player)
- [Pick a world position](#turn-a-click-into-a-world-position)
- [Zoom around the pointer](#zoom-around-the-pointer-in-a-free-camera-editor)
- [Draw a stationary HUD](#draw-a-hud-that-stays-still-while-the-world-moves)
- [Hit-test the HUD](#hit-test-content-drawn-by-a-ui-camera)
- [Apply the projection directly](#apply-a-camera-directly-to-an-existing-renderer)
- [Manage camera state](#keep-camera-state-ownership-clear)

## Follow a player through a larger level

Create `assets/marker.png` in your working directory: a small opaque white square PNG, such as 8 × 8 pixels. Its pixels are reused to draw tinted rectangles, so this example needs no level file or additional artwork.

Save this as `CameraExample.java` and use `CameraExample` as your main class. Hold WASD to move the orange marker, scroll to zoom, release R to restore zoom, and release Escape to close. Resize the window to see the view retain its proportions:

```java
import org.lwjgl.BufferUtils;
import valthorne.Application;
import valthorne.JGL;
import valthorne.JGLConfiguration;
import valthorne.Keyboard;
import valthorne.Mouse;
import valthorne.Window;
import valthorne.camera.OrthographicCamera;
import valthorne.event.EventHandler;
import valthorne.event.EventTypes;
import valthorne.event.events.KeyReleaseEvent;
import valthorne.event.listeners.MouseScrollListener;
import valthorne.graphics.Color;
import valthorne.graphics.texture.Texture;
import valthorne.graphics.texture.TextureBatch;
import valthorne.viewport.FitViewport;

import java.nio.IntBuffer;

import static org.lwjgl.glfw.GLFW.glfwGetFramebufferSize;

/**
 * Follows a movable marker through a larger level using an orthographic camera.
 * A fit viewport preserves the 320 by 180 base view while resizing. Scroll
 * changes zoom, R resets zoom, and Escape closes. The application owns its
 * batch, image, and subscriptions; camera and viewport state need no disposal.
 * Framebuffer query buffers and drawing resources are reused between frames.
 */
public final class CameraExample implements Application {
    /*
     * Logical view width before zoom; the level is larger than this view.
     */
    private static final float VIEW_WIDTH = 320f;
    /*
     * Logical view height before zoom, defining the base 16:9 aspect ratio.
     */
    private static final float VIEW_HEIGHT = 180f;
    /*
     * Level width used for drawing and player movement bounds.
     */
    private static final float LEVEL_WIDTH = 960f;
    /*
     * Level height used for drawing and player movement bounds.
     */
    private static final float LEVEL_HEIGHT = 540f;

    private final OrthographicCamera camera = new OrthographicCamera(); // Centered Y-up world camera.
    private final FitViewport viewport = new FitViewport(VIEW_WIDTH, VIEW_HEIGHT); // Aspect-preserving drawable rectangle.
    private final IntBuffer framebufferWidth = BufferUtils.createIntBuffer(1); // Reusable native pixel-width output.
    private final IntBuffer framebufferHeight = BufferUtils.createIntBuffer(1); // Reusable native pixel-height output.
    private int pixelWidth; // Last framebuffer width used to lay out the viewport.
    private int pixelHeight; // Last framebuffer height used to lay out the viewport.
    private Texture marker; // Owned white-square image and decoded data.
    private TextureBatch batch; // Reusable world drawing batch.
    private float playerX = LEVEL_WIDTH * 0.5f; // World X coordinate of the marker's center.
    private float playerY = LEVEL_HEIGHT * 0.5f; // World Y coordinate of the marker's center.
    private final MouseScrollListener zoomListener = event -> {
        float zoom = camera.getZoom() * (float) Math.pow(1.1, event.preciseYOffset());
        camera.setZoom(Math.max(0.5f, Math.min(4f, zoom)));
    }; // Uses fractional wheel/trackpad steps and an application zoom range.
    private final EventHandler<KeyReleaseEvent> commands = event -> {
        if (event.getKey() == Keyboard.R) camera.setZoom(1f);
        if (event.getKey() == Keyboard.ESCAPE) Window.requestClose();
    }; // Reset and exit actions delivered once per release.

    /**
     * Opens the camera playground on the process main thread.
     *
     * @param args unused command-line arguments
     */
    public static void main(String[] args) {
        /*
         * Graphics resources are constructed later in init, after JGL creates
         * the context. This example needs no audio device.
         */
        JGLConfiguration config = JGLConfiguration.defaults()
                .title("WASD: move - scroll: zoom - R: reset zoom - Escape: exit")
                .size(960, 540)
                .audioEnabled(false);
        JGL.init(new CameraExample(), config);
    }

    @Override
    public void init() {
        marker = new Texture("assets/marker.png");
        try {
            batch = new TextureBatch(32);
            viewport.setCamera(camera);
            camera.setCenter(playerX, playerY);
            Mouse.addScrollListener(zoomListener);
            JGL.subscribe(EventTypes.KEY_RELEASE, commands);
        } catch (RuntimeException | Error failure) {
            try {
                if (batch != null) batch.dispose();
            } finally {
                marker.dispose();
            }
            throw failure;
        }
    }

    @Override
    public void update(float delta) {
        float horizontal = (Keyboard.isKeyDown(Keyboard.D) ? 1f : 0f) - (Keyboard.isKeyDown(Keyboard.A) ? 1f : 0f);
        float vertical = (Keyboard.isKeyDown(Keyboard.W) ? 1f : 0f) - (Keyboard.isKeyDown(Keyboard.S) ? 1f : 0f);
        if (horizontal != 0f && vertical != 0f) {
            horizontal *= 0.70710677f;
            vertical *= 0.70710677f;
        }
        playerX = Math.max(8f, Math.min(LEVEL_WIDTH - 8f, playerX + horizontal * 120f * delta));
        playerY = Math.max(8f, Math.min(LEVEL_HEIGHT - 8f, playerY + vertical * 120f * delta));
        camera.setCenter(playerX, playerY);
    }

    @Override
    public void render() {
        Window.clear(Color.NAVY);
        if (!updateViewport()) return;
        viewport.bind();
        try {
            batch.begin();
            try {
                batch.draw(marker, 0f, 0f, LEVEL_WIDTH, LEVEL_HEIGHT, Color.DARK_GRAY);
                batch.draw(marker, 400f, 220f, 24f, 24f, Color.GREEN);
                batch.draw(marker, 540f, 300f, 24f, 24f, Color.CYAN);
                batch.draw(marker, 700f, 160f, 24f, 24f, Color.YELLOW);
                batch.draw(marker, playerX - 8f, playerY - 8f, 16f, 16f, Color.ORANGE);
            } finally {
                batch.end();
            }
        } finally {
            viewport.unbind();
        }
    }

    @Override
    public void dispose() {
        Mouse.removeScrollListener(zoomListener);
        JGL.unsubscribe(EventTypes.KEY_RELEASE, commands);
        try {
            batch.dispose();
        } finally {
            marker.dispose();
        }
    }

    /**
     * Refreshes the viewport when physical framebuffer dimensions change.
     * Polling also catches display-scale changes without a logical resize.
     *
     * @return whether the drawable rectangle has positive dimensions
     */
    private boolean updateViewport() {
        glfwGetFramebufferSize(Window.getAddress(), framebufferWidth, framebufferHeight);
        int width = framebufferWidth.get(0);
        int height = framebufferHeight.get(0);
        if (width <= 0 || height <= 0) return false;
        if (width != pixelWidth || height != pixelHeight) {
            pixelWidth = width;
            pixelHeight = height;
            viewport.update(width, height);
        }
        return viewport.getWidth() > 0 && viewport.getHeight() > 0;
    }
}
```

The level is 960 × 540 world units, while the base camera view is 320 × 180. The marker's position is its center; drawing subtracts eight units to place its 16 × 16 rectangle around that point. Updating the camera to the same center keeps the marker in the middle while landmarks move around it.

`FitViewport` fits the base view into the framebuffer and leaves navy margins where the aspect ratios differ. It does not constrain the camera to the level. `viewport.bind()` rebuilds the assigned camera and applies its projection; finishing the batch before `unbind()` ensures all queued sprites use that view. The previous shared projection and native viewport are restored afterward.

The PNG and batch are created after the graphics context exists and disposed on the same thread. Cameras and viewports are ordinary reusable state objects; they have no graphics handles to dispose. Framebuffer query buffers are reused. `updateViewport()` caches actual framebuffer dimensions, rather than inferring them from a rounded letterbox rectangle, and skips zero-sized surfaces. This also avoids using logical window dimensions as physical viewport pixels on a high-DPI display.

## Decide whether you need a camera, a viewport, or both

| Situation | What controls it |
| --- | --- |
| Follow a player or move the visible world | Camera center. |
| Show more or less of the world | Camera zoom. |
| Fit a 16:9 game view inside a differently shaped window | A viewport such as `FitViewport`. |
| Keep a menu panel at the top-left | A separate `UIOrthographicCamera` pass. |
| Convert a click through letterboxing and world-camera zoom | Matching viewport dimensions and its world-camera conversion. |

The camera's rebuild dimensions describe the **base view**, not the total map size. At zoom one, a centered camera rebuilt with 320 × 180 sees 160 units to either side of its center and 90 above/below. Passing the entire map size would show the entire map at zoom one.

The concrete camera classes have zero-argument constructors. `Camera` is abstract and is useful as a shared type when a renderer can accept several camera implementations; ordinary world gameplay can use the concrete `OrthographicCamera` directly.

## Understand zoom before connecting a slider

The starter's scroll listener preserves fractional trackpad offsets and limits zoom to 0.5–4. Larger zoom means a smaller visible world region:

| Zoom | Visible world width × height with the starter's base view |
| --- | --- |
| 0.5 | 640 × 360 |
| 1 | 320 × 180 |
| 2 | 160 × 90 |
| 4 | 80 × 45 |

For a settings slider, add this method inside `CameraExample` and call it when the selected value changes:

```java
/**
 * Applies a finite application zoom preference to the world camera.
 *
 * @param requested selected zoom factor
 */
private void applyZoom(float requested) {
    if (!Float.isFinite(requested))
        throw new IllegalArgumentException("Zoom must be finite");
    camera.setZoom(Math.max(0.5f, Math.min(4f, requested)));
}
```

The library clamps ordinary small/negative values to 0.001, but that is a safety floor, not a useful gameplay range. It does not reject NaN or positive infinity in this release. Keep external zoom preferences finite and use a sensible bounded range; invalid projection handling is tracked in [issue #22](https://github.com/tehnewb/Valthorne/issues/22).

`setCenter(...)` and `setZoom(...)` change camera state without rebuilding or applying the projection. In the starter, the next `viewport.bind()` does both. Do not rebuild manually and then assume an unrelated renderer automatically sees the matrix.

## Follow with a soft delay

Exact following is useful for a small top-down game. For a softer view, add this method to `CameraExample` and add `import org.joml.Vector2f;`:

```java
/**
 * Follows a target with exponential easing rather than a fixed per-frame blend.
 * Initialize at the target for an immediate first view; replace exact following
 * with this method rather than applying both policies in one update.
 *
 * @param x finite target world X
 * @param y finite target world Y
 * @param delta finite nonnegative elapsed seconds supplied by the game loop
 */
private void followSmoothly(float x, float y, float delta) {
    float blend = (float) -Math.expm1(-8.0 * delta);
    Vector2f center = camera.getCenter();
    camera.setCenter(center.x + (x - center.x) * blend, center.y + (y - center.y) * blend);
}
```

Replace **only the final** `camera.setCenter(playerX, playerY)` in `update()` with:

```java
followSmoothly(playerX, playerY, delta);
```

Keep the initial `setCenter` in `init()` so the first view starts at the player. The exponential blend uses elapsed seconds, rather than a fixed fraction per frame. A larger coefficient than 8 makes following faster; a smaller one makes it looser. This is camera easing, not a fixed-step physics simulation. For teleporting or loading another level, snap once with `setCenter(...)` so the camera does not sweep across the map.

## Stop the camera at the level edge

Add this method, importing `Vector2f` as above:

```java
/**
 * Keeps the visible view inside a level anchored at world origin.
 * Centers any axis where the level is smaller than the visible span.
 * Apply after following or panning, and after zoom changes.
 *
 * @param levelWidth finite positive level width
 * @param levelHeight finite positive level height
 */
private void clampToLevel(float levelWidth, float levelHeight) {
    float halfWidth = viewport.getWorldWidth() * 0.5f / camera.getZoom();
    float halfHeight = viewport.getWorldHeight() * 0.5f / camera.getZoom();
    Vector2f center = camera.getCenter();
    float x = levelWidth <= halfWidth * 2f ? levelWidth * 0.5f : Math.max(halfWidth, Math.min(levelWidth - halfWidth, center.x));
    float y = levelHeight <= halfHeight * 2f ? levelHeight * 0.5f : Math.max(halfHeight, Math.min(levelHeight - halfHeight, center.y));
    camera.setCenter(x, y);
}
```

Call it after the follow/pan operation in `update()`:

```java
clampToLevel(LEVEL_WIDTH, LEVEL_HEIGHT);
```

The limits use half the **visible** span, including zoom. Clamping only the camera center to 0–level width would still reveal space beyond the map. Near an edge, the player moves away from the screen center because the camera stops first. When the view is wider or taller than the level, that axis centers the level and accepts visible margins; no center position can make the smaller level fill it.

Apply the bound policy after zoom changes too. The starter runs its updates after native input dispatch, so adding the clamp at the end of `update()` handles both movement and scroll changes. Supply finite positive level dimensions.

## Pan a map editor instead of following a player

Add this method, with `Vector2f` imported:

```java
/**
 * Pans a free camera with normalized two-axis input. Dividing by zoom keeps
 * movement comparable in screen space at different zoom factors.
 *
 * @param horizontal digital input direction: -1, 0, or 1
 * @param vertical digital input direction: -1, 0, or 1
 * @param delta finite nonnegative elapsed seconds supplied by the game loop
 */
private void pan(float horizontal, float vertical, float delta) {
    if (horizontal != 0f && vertical != 0f) {
        horizontal *= 0.70710677f;
        vertical *= 0.70710677f;
    }
    float distance = 120f * delta / camera.getZoom();
    Vector2f center = camera.getCenter();
    camera.setCenter(center.x + horizontal * distance, center.y + vertical * distance);
}
```

Replace the starter's `update()` with:

```java
@Override
public void update(float delta) {
    float horizontal = (Keyboard.isKeyDown(Keyboard.RIGHT) ? 1f : 0f) - (Keyboard.isKeyDown(Keyboard.LEFT) ? 1f : 0f);
    float vertical = (Keyboard.isKeyDown(Keyboard.UP) ? 1f : 0f) - (Keyboard.isKeyDown(Keyboard.DOWN) ? 1f : 0f);
    pan(horizontal, vertical, delta);
}
```

The player marker stays at its world position while the arrow keys move the view. Dividing movement by zoom keeps the apparent pan speed comparable at different zoom levels; omit that division if your editor should use a fixed world-units-per-second speed instead. Do not retain the exact-follow assignment in this mode, because it would overwrite panning each frame. Release R still resets zoom; change the title to describe the new arrow-key controls.

## Turn a click into a world position

Mouse events contain bottom-left **logical window** coordinates. The starter viewport contains bottom-left **framebuffer pixel** coordinates. Convert between them before picking, then use the viewport's world-camera conversion to account for letterboxing, center, and zoom.

Add imports for `org.joml.Vector2f` and `valthorne.event.events.MousePressEvent`. Add this retained field at the top of `CameraExample`:

```java
private final EventHandler<MousePressEvent> moveTarget = event -> {
    if (event.getButton() == Mouse.LEFT) movePlayerToPointer(event.getX(), event.getY());
}; // Moves the marker only for a left press inside the world viewport.
```

Subscribe in `init()` after the other subscriptions and unsubscribe in `dispose()` with the same instance:

```java
JGL.subscribe(EventTypes.MOUSE_PRESS, moveTarget);
```

```java
JGL.unsubscribe(EventTypes.MOUSE_PRESS, moveTarget);
```

Add this method:

```java
/**
 * Moves the marker to a logical-window pointer mapped through the world view.
 *
 * @param x bottom-left logical window X
 * @param y bottom-left logical window Y
 */
private void movePlayerToPointer(float x, float y) {
    if (Window.getWidth() <= 0 || Window.getHeight() <= 0 || !updateViewport()) return;
    float screenX = x * pixelWidth / Window.getWidth();
    float screenY = y * pixelHeight / Window.getHeight();
    Vector2f point = viewport.screenToWorld(screenX, screenY);
    if (point == null) return;
    playerX = Math.max(8f, Math.min(LEVEL_WIDTH - 8f, point.x));
    playerY = Math.max(8f, Math.min(LEVEL_HEIGHT - 8f, point.y));
}
```

A click in a letterbox margin is ignored. The returned vector is reused by the viewport; copy its X/Y into your own state immediately. Do not retain the event or returned vector as a snapshot. `screenToWorld` performs its inversion from current center/zoom values, so it does not need a rebuild just for this conversion. If several events change the camera in one frame, choose whether picking should use the last presented view or the newly edited state.

For this release, move the pointer into the window before testing the first click: its initial cached position is not queried from the native device ([issue #12](https://github.com/tehnewb/Valthorne/issues/12)). For ordinary world-camera conversions, use matching viewport dimensions. Do not use this recipe with `UIOrthographicCamera` or an arbitrary custom projection; [issue #20](https://github.com/tehnewb/Valthorne/issues/20) tracks that conversion mismatch.

## Zoom around the pointer in a free-camera editor

Use this with the panning recipe, so exact player following does not overwrite the adjusted camera center. Add this method with `Vector2f` imported:

```java
/**
 * Changes zoom while preserving the world point under a framebuffer pointer.
 * A pointer outside the viewport leaves the camera unchanged.
 *
 * @param screenX finite bottom-left framebuffer X
 * @param screenY finite bottom-left framebuffer Y
 * @param factor finite positive multiplicative zoom change
 * @return whether the pointer was inside the drawable viewport
 */
private boolean zoomAtPointer(float screenX, float screenY, float factor) {
    if (!Float.isFinite(factor) || factor <= 0f)
        throw new IllegalArgumentException("Zoom factor must be finite and positive");
    if (viewport.getWidth() <= 0 || viewport.getHeight() <= 0) return false;
    Vector2f point = viewport.screenToWorld(screenX, screenY);
    if (point == null) return false;
    float beforeX = point.x;
    float beforeY = point.y;
    camera.setZoom(Math.max(0.5f, Math.min(4f, camera.getZoom() * factor)));
    point = viewport.screenToWorld(screenX, screenY);
    Vector2f center = camera.getCenter();
    camera.setCenter(center.x + beforeX - point.x, center.y + beforeY - point.y);
    return true;
}
```

Replace the starter's `zoomListener` field with:

```java
private final MouseScrollListener zoomListener = event -> {
    if (Window.getWidth() <= 0 || Window.getHeight() <= 0 || !updateViewport()) return;
    float screenX = Mouse.getX() * (float) pixelWidth / Window.getWidth();
    float screenY = Mouse.getY() * (float) pixelHeight / Window.getHeight();
    float factor = (float) Math.pow(1.1, event.preciseYOffset());
    if (Float.isFinite(factor) && factor > 0f) zoomAtPointer(screenX, screenY, factor);
}; // Keeps the world point under the cached pointer fixed while zooming.
```

The method first copies the world point under the pointer, changes zoom, converts the same screen point again, then offsets the camera by the difference. It returns false for margins or an unavailable drawable area. Camera bounds applied afterward may move the anchor near a level edge; decide which policy takes priority. This method assumes the centered, unrotated world camera used in the starter.

## Draw a HUD that stays still while the world moves

Save this independent alternative as `CameraHudExample.java`, using the same white-square PNG. Arrow keys move the world camera; the cyan panel stays twelve logical units from the top-left:

```java
import org.lwjgl.BufferUtils;
import org.joml.Vector2f;
import valthorne.Application;
import valthorne.JGL;
import valthorne.JGLConfiguration;
import valthorne.Keyboard;
import valthorne.Window;
import valthorne.camera.OrthographicCamera;
import valthorne.camera.UIOrthographicCamera;
import valthorne.graphics.Color;
import valthorne.graphics.texture.Texture;
import valthorne.graphics.texture.TextureBatch;

import java.nio.IntBuffer;

import static org.lwjgl.glfw.GLFW.glfwGetFramebufferSize;
import static org.lwjgl.opengl.GL11.GL_VIEWPORT;
import static org.lwjgl.opengl.GL11.glGetIntegerv;
import static org.lwjgl.opengl.GL11.glViewport;

/**
 * Draws a moving world camera followed by a stationary top-left HUD camera.
 * Each projection is applied outside an active batch. Shared projection and
 * viewport state are restored after both passes. Arrow keys pan the world,
 * while the cyan HUD panel remains twelve logical units from the top-left.
 * Resources and scratch storage are allocated once and used on the JGL thread.
 */
public final class CameraHudExample implements Application {
    private final OrthographicCamera worldCamera = new OrthographicCamera(); // Centered Y-up world view.
    private final UIOrthographicCamera hudCamera = new UIOrthographicCamera(); // Top-left Y-down HUD view.
    private final float[] matrixValues = new float[16]; // Reused upload values for each separate pass.
    private final float[] savedProjection = new float[16]; // Independent snapshot restored after rendering.
    private final int[] savedViewport = new int[4]; // Previous native viewport rectangle.
    private final IntBuffer framebufferWidth = BufferUtils.createIntBuffer(1); // Reused framebuffer-width output.
    private final IntBuffer framebufferHeight = BufferUtils.createIntBuffer(1); // Reused framebuffer-height output.
    private Texture marker; // Owned white-square image used for world and HUD rectangles.
    private TextureBatch batch; // Application-owned batch shared across separate passes.

    /**
     * Opens the world/HUD projection example.
     *
     * @param args unused command-line arguments
     */
    public static void main(String[] args) {
        /*
         * The two camera objects need no native allocation; drawing resources
         * are created only after JGL establishes a graphics context.
         */
        JGLConfiguration config = JGLConfiguration.defaults()
                .title("Arrow keys: pan world - cyan HUD stays fixed - Escape: exit")
                .size(960, 540)
                .audioEnabled(false);
        JGL.init(new CameraHudExample(), config);
    }

    @Override
    public void init() {
        marker = new Texture("assets/marker.png");
        try {
            batch = new TextureBatch(16);
            worldCamera.setCenter(400f, 300f);
            hudCamera.setCenter(0f, 0f);
        } catch (RuntimeException | Error failure) {
            marker.dispose();
            throw failure;
        }
    }

    @Override
    public void update(float delta) {
        if (Keyboard.isKeyDown(Keyboard.ESCAPE)) Window.requestClose();
        float x = (Keyboard.isKeyDown(Keyboard.RIGHT) ? 1f : 0f) - (Keyboard.isKeyDown(Keyboard.LEFT) ? 1f : 0f);
        float y = (Keyboard.isKeyDown(Keyboard.UP) ? 1f : 0f) - (Keyboard.isKeyDown(Keyboard.DOWN) ? 1f : 0f);
        if (x != 0f && y != 0f) {
            x *= 0.70710677f;
            y *= 0.70710677f;
        }
        Vector2f center = worldCamera.getCenter();
        worldCamera.setCenter(center.x + x * 120f * delta, center.y + y * 120f * delta);
    }

    @Override
    public void render() {
        Window.clear(Color.NAVY);
        glfwGetFramebufferSize(Window.getAddress(), framebufferWidth, framebufferHeight);
        int width = framebufferWidth.get(0);
        int height = framebufferHeight.get(0);
        if (width <= 0 || height <= 0 || Window.getWidth() <= 0 || Window.getHeight() <= 0) return;
        Window.copyProjectionMatrix(savedProjection);
        glGetIntegerv(GL_VIEWPORT, savedViewport);
        try {
            glViewport(0, 0, width, height);
            worldCamera.rebuild(180f * width / height, 180f);
            worldCamera.getProjection()
                    .get(matrixValues);
            Window.setProjectionMatrix(matrixValues);
            batch.begin();
            try {
                batch.draw(marker, 0f, 0f, 960f, 540f, Color.DARK_GRAY);
                batch.draw(marker, 392f, 292f, 16f, 16f, Color.ORANGE);
            } finally {
                batch.end();
            }

            hudCamera.rebuild(Window.getWidth(), Window.getHeight());
            hudCamera.getProjection()
                    .get(matrixValues);
            Window.setProjectionMatrix(matrixValues);
            batch.begin();
            try {
                batch.draw(marker, 12f, 12f, 100f, 20f, Color.CYAN);
            } finally {
                batch.end();
            }
        } finally {
            Window.setProjectionMatrix(savedProjection);
            glViewport(savedViewport[0], savedViewport[1], savedViewport[2], savedViewport[3]);
        }
    }

    @Override
    public void dispose() {
        try {
            batch.dispose();
        } finally {
            marker.dispose();
        }
    }
}
```

`OrthographicCamera` interprets its center as the middle of a Y-up view. `UIOrthographicCamera` interprets its center as the **top-left corner** of a Y-down view. Setting the UI center to `(0, 0)` and rebuilding with logical window dimensions at zoom one gives familiar top-left layout coordinates. Its default inherited center is already zero; do not set it to half the window size as you would for a centered world camera.

The world example preserves 180 world units vertically while adapting horizontal coverage to the framebuffer aspect ratio. The HUD uses logical window dimensions while the native viewport covers framebuffer pixels, so UI size stays consistent across ordinary display scaling. The texture is a white square, so the inverted UI Y direction has no image-orientation ambiguity; check your sprite row/UV orientation when drawing actual artwork through a Y-down camera.

Each batch ends before the next projection is selected. A batch can read projection state when it flushes; changing the shared matrix while sprites are queued can make earlier draws use the wrong projection. The two passes reuse upload arrays and restore an independent projection snapshot in `finally`. `Window.getProjectionMatrix()` is a shared live array, so it is unsuitable as that restoration snapshot.

## Hit-test content drawn by a UI camera

For a full-window HUD like the example, convert a bottom-left logical mouse position to its top-left UI space without the viewport's centered-camera shortcut. Add `import org.joml.Vector2f;` if needed, and allocate one reusable output field:

```java
private final Vector2f uiPointer = new Vector2f(); // Reused top-left UI pointer result.
```

Add this method to `CameraHudExample`:

```java
/**
 * Maps bottom-left logical mouse coordinates into this full-window UI camera.
 *
 * @param mouseX bottom-left logical window X
 * @param mouseY bottom-left logical window Y
 * @return shared UI coordinate result, or null outside a valid window
 */
private Vector2f pointerInHud(float mouseX, float mouseY) {
    int width = Window.getWidth();
    int height = Window.getHeight();
    if (width <= 0 || height <= 0 || mouseX < 0f || mouseY < 0f || mouseX > width || mouseY > height) return null;
    Vector2f origin = hudCamera.getCenter();
    return uiPointer.set(origin.x + mouseX / hudCamera.getZoom(), origin.y + (height - mouseY) / hudCamera.getZoom());
}
```

Use the result immediately when testing the cyan panel's rectangle `(12, 12, 100, 20)`. This formula includes UI zoom and its top-left origin. It assumes a full-window viewport and a projection rebuilt from logical window dimensions. A smaller UI viewport first needs pointer coordinates relative to its own rectangle.

`Viewport.screenToWorld(...)` currently applies the centered Y-up world formula to every assigned Camera, which gives incorrect UI results ([issue #20](https://github.com/tehnewb/Valthorne/issues/20)). Likewise, the current `Viewport.beginScissor(...)` does not account for camera center/zoom ([issue #21](https://github.com/tehnewb/Valthorne/issues/21)). Do not assume either helper understands a UI/custom camera. Draw the simple HUD without scissoring, or implement clipping with an explicit conversion appropriate to its projection.

## Apply a camera directly to an existing renderer

When your application manages the native viewport itself, the essential sequence is:

```java
camera.rebuild(viewWidth, viewHeight);
camera.getProjection()
        .get(matrixValues);
Window.setProjectionMatrix(matrixValues);
```

Here `camera` is your camera, `viewWidth` and `viewHeight` are finite positive base-view dimensions, and `matrixValues` is a reusable `float[16]` field. This belongs immediately before starting a batch that reads Window's shared projection. The HUD example shows the complete resource and state scope around it. Changing projection does not configure the native viewport and does not populate every custom shader's uniforms automatically.

With an assigned viewport camera, call `viewport.bind()` instead of duplicating this sequence. The viewport rebuilds from its own world dimensions; a manual rebuild with different dimensions would be overwritten on the next bind. Avoid zero dimensions when minimized, and reject invalid external dimensions before rebuilding ([issue #22](https://github.com/tehnewb/Valthorne/issues/22)).

## Keep camera state ownership clear

`getCenter()` and `getProjection()` return live mutable objects. A center reference tracks later mutations; it is not a saved position. To bookmark a view, save primitive X/Y/zoom values. For a matrix snapshot, copy its values into reusable independent storage. Do not let a worker mutate these objects while the application thread renders.

The built-in camera implementations are axis-aligned and do not expose rotation, shake, collision avoidance, or automatic following. Those are application policies. A small shake can offset the render center temporarily, but keep the stable gameplay center separate and restore it so offsets do not accumulate. For a genuinely different projection, a separate class extending `Camera` implements `rebuild(float worldWidth, float worldHeight)`; viewport picking/scissor helpers currently need their own matching conversion for that projection.

Sources: [Camera](https://github.com/tehnewb/Valthorne/blob/main/src/main/java/valthorne/camera/Camera.java), [OrthographicCamera](https://github.com/tehnewb/Valthorne/blob/main/src/main/java/valthorne/camera/OrthographicCamera.java), [UIOrthographicCamera](https://github.com/tehnewb/Valthorne/blob/main/src/main/java/valthorne/camera/UIOrthographicCamera.java), and [Viewport](https://github.com/tehnewb/Valthorne/blob/main/src/main/java/valthorne/viewport/Viewport.java).

[Getting Started](Getting-Started) · [Window](Window) · [Mouse and Keyboard](Mouse-and-Keyboard) · [Viewport](Viewport)

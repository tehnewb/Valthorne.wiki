`Window` lets your application react to the desktop around it: resize its content, change presentation settings, switch fullscreen, adjust a camera, or close cleanly. These examples show where those operations fit in a game or tool.

Examples target **Valthorne 1.0.0.0**. JGL creates the window before your application's `init()` and destroys it after `dispose()`. Keep window and graphics operations on the application thread. For startup choices, see [JGL and JGLConfiguration](JGL-and-JGLConfiguration).

## Start with a window you can resize

Save this as `WindowExample.java`. Resize it by dragging an edge, or release 1 for 960 × 540 and 2 for 1280 × 720. Release V to toggle VSync and Escape to exit. The title displays the content dimensions and current presentation preference. A 640 × 360 minimum keeps the example usable. This class is the starting point for the later snippets.

```java
import valthorne.Application;
import valthorne.JGL;
import valthorne.JGLConfiguration;
import valthorne.Keyboard;
import valthorne.SwapInterval;
import valthorne.Window;
import valthorne.event.EventHandler;
import valthorne.event.EventTypes;
import valthorne.event.events.KeyReleaseEvent;
import valthorne.event.listeners.WindowResizeListener;
import valthorne.graphics.Color;

import static org.lwjgl.glfw.GLFW.GLFW_DONT_CARE;

/**
 * Displays content dimensions and VSync state while allowing two size presets.
 * Release 1 or 2 to request a preset, V to toggle VSync, or Escape to close.
 * JGL owns the window; this application owns its input and resize subscriptions.
 */
public final class WindowExample implements Application {
    private final WindowResizeListener resizeListener = event -> updateTitle(event.getNewWidth(), event.getNewHeight()); // Retained listener identity.
    private final EventHandler<KeyReleaseEvent> settingsKeys = this::applyWindowAction; // Retained release handler avoids repeat toggles.

    /**
     * Runs the example on the process main thread.
     *
     * @param args unused command-line arguments
     */
    public static void main(String[] args) {
        /*
         * Choose initial settings before JGL creates the native window.
         * Runtime controls can then be used from application callbacks.
         */
        JGLConfiguration config = JGLConfiguration.defaults()
                .title("Window Example")
                .size(960, 540);
        JGL.init(new WindowExample(), config);
    }

    @Override
    public void init() {
        Window.setSizeLimits(640, 360, GLFW_DONT_CARE, GLFW_DONT_CARE);
        Window.addWindowResizeListener(resizeListener);
        JGL.subscribe(EventTypes.KEY_RELEASE, settingsKeys);
        updateTitle(Window.getWidth(), Window.getHeight());
    }

    @Override
    public void update(float delta) {
        // Update game state here.
    }

    @Override
    public void render() {
        Window.clear(Color.NAVY);
        // Draw your content after clearing.
    }

    @Override
    public void dispose() {
        JGL.unsubscribe(EventTypes.KEY_RELEASE, settingsKeys);
        Window.removeWindowResizeListener(resizeListener);
    }

    /**
     * Shows logical content dimensions after startup or a resize.
     *
     * @param width current logical width
     * @param height current logical height
     */
    private void updateTitle(int width, int height) {
        Window.setTitle("Window Example - " + width + " x " + height + " - VSync " + Window.getSwapInterval());
    }

    /**
     * Applies one deliberate size, presentation, or exit action on key release.
     * Native resize events update the title when a requested size takes effect.
     *
     * @param event key release delivered on the application thread
     */
    private void applyWindowAction(KeyReleaseEvent event) {
        switch (event.getKey()) {
            case Keyboard.KEY_1 -> Window.setSize(960, 540);
            case Keyboard.KEY_2 -> Window.setSize(1280, 720);
            case Keyboard.V -> {
                boolean enabled = Window.getSwapInterval() == SwapInterval.VSYNC;
                Window.setSwapInterval(enabled ? SwapInterval.OFF : SwapInterval.VSYNC);
                updateTitle(Window.getWidth(), Window.getHeight());
            }
            case Keyboard.ESCAPE -> Window.requestClose();
        }
    }
}
```

Use the [Getting Started](Getting-Started) launch instructions with `WindowExample` as the main class. On macOS, retain `-XstartOnFirstThread`. Do not call `Window.init(...)` yourself inside an application callback: JGL has already created the window.

Size presets request native changes; the retained resize listener updates the title after the cache changes. VSync toggles on release so a held key does not repeatedly flip it. The cached preference shown in the title does not verify driver behavior. The two subscriptions are removed by identity during cleanup.

Later snippets are alternatives or additions to this class. Put fields at the top, imports above the class, and merge callback bodies when combining examples.

## Change the background while a game is paused

Add a field and replace `render()`:

```java
private boolean paused; // Updated by your pause menu or focus handler.

@Override
public void render() {
    Window.clear(paused ? Color.BLACK : Color.NAVY);
    // Draw the game or pause menu here.
}
```

Clear before drawing to replace the previous frame. `Window.clear(...)` clears the color buffer of the currently bound framebuffer. It does not bind the default framebuffer, clear depth/stencil, or swap buffers. JGL presents the frame after `render()` returns.

## Show a document name in the title

Call this from your document-open action on the application thread:

```java
Window.setTitle("Map Editor - forest.map");
```

Use titles for a document name, mode, or an unsaved-change marker. Update when that information changes instead of assembling the same text every frame. Replace the starter's resize-title behavior if you want to keep your document title after resizing.

## Apply a window-size preference

Inside a settings action, request the selected content size:

```java
Window.setSize(1280, 720);
```

Dimensions exclude decorations. This requests a native resize; the callback updates Valthorne's cached dimensions and default projection. Do not assume an immediate getter on every platform already contains the new size. Apply dependent layout from a resize listener.

## Keep an editor above its minimum usable size

Add this import:

```java
import static org.lwjgl.glfw.GLFW.GLFW_DONT_CARE;
```

Add the following to `init()`:

```java
Window.setSizeLimits(640, 360, GLFW_DONT_CARE, GLFW_DONT_CARE);
```

This gives an interface room for its controls without imposing a maximum. Each unrestricted bound uses `GLFW_DONT_CARE`. To remove all bounds later:

```java
Window.setSizeLimits(GLFW_DONT_CARE, GLFW_DONT_CARE, GLFW_DONT_CARE, GLFW_DONT_CARE);
```

For a deliberately fixed layout, use `Window.setResizable(false)` instead. That affects user resizing, not your own calls to `setSize(...)`.

## Recalculate layout after a resize

As an alternative to the starter's listener, use these fields and callbacks:

```java
private float centerX; // Horizontal center used by your content layout.
private float centerY; // Vertical center used by your content layout.
private final WindowResizeListener layoutListener = event -> updateLayout(event.getNewWidth(), event.getNewHeight()); // Retained layout subscription.

@Override
public void init() {
    updateLayout(Window.getWidth(), Window.getHeight());
    Window.addWindowResizeListener(layoutListener);
}

@Override
public void dispose() {
    Window.removeWindowResizeListener(layoutListener);
}

/**
 * Repositions layout anchors within the logical content area.
 *
 * @param width current content width
 * @param height current content height
 */
private void updateLayout(int width, int height) {
    centerX = width * 0.5f;
    centerY = height * 0.5f;
}
```

Use these anchors when placing your own UI or drawing. Initialize once from the getters because registering a listener does not send an initial event. Resize events are reused; save their values, not the event object. A priority can be supplied as `Window.addWindowResizeListener(layoutListener, 100)` when this stage must run before default-priority listeners.

```mermaid
flowchart LR
    A[Native resize] --> B[Window updates cached size]
    B --> C[Default viewport and projection rebuilt]
    C --> D[Your listener updates layout or camera]
    D --> E[Render the next frame]
```

## Center a window after changing its size

For a “Reset window size” action, avoid centering against dimensions that may still be cached from the previous size. Add these members:

```java
private boolean centerAfterResize; // Whether the next resize should center the window.
private final WindowResizeListener centeringListener = event -> {
    if (!centerAfterResize) return;
    centerAfterResize = false;
    Window.center();
}; // Centers after the size cache has been updated.

/**
 * Restores a preferred content size and centers once that size takes effect.
 */
private void resetWindowSize() {
    if (Window.getWidth() == 960 && Window.getHeight() == 540) {
        Window.center();
        return;
    }
    centerAfterResize = true;
    Window.setSize(960, 540);
}
```

Register `centeringListener` in `init()` and remove it in `dispose()`. Call `resetWindowSize()` from your reset action. Set the flag before requesting the resize because some platforms deliver the callback during that call. This assumes the request can be satisfied; cancel the pending flag if your own window-mode or size-limit policy prevents it.

`center()` uses the primary monitor's video-mode dimensions. It does not center within another monitor's work area or account for taskbars and decorations. Use it as a simple primary-monitor convenience.

## Remember a windowed position and size

Add these fields and methods for an in-session placement snapshot:

```java
private int savedX; // Saved windowed desktop X coordinate.
private int savedY; // Saved windowed desktop Y coordinate.
private int savedWidth = 960; // Saved windowed content width.
private int savedHeight = 540; // Saved windowed content height.

/**
 * Saves the current windowed rectangle before a mode change.
 */
private void rememberWindowedBounds() {
    savedX = Window.getX();
    savedY = Window.getY();
    savedWidth = Window.getWidth();
    savedHeight = Window.getHeight();
}

/**
 * Requests the saved rectangle after returning to windowed mode.
 */
private void restoreWindowedBounds() {
    Window.setSize(savedWidth, savedHeight);
    Window.setPosition(savedX, savedY);
}
```

Position is measured in desktop screen coordinates; content layout normally starts at `(0, 0)` inside the window. For persistence across launches, store the four values in your settings system and validate them against the current monitor arrangement before restoring. A disconnected monitor can make old coordinates unusable.

## Toggle fullscreen and restore the previous rectangle

With the saved-bounds members above, add:

```java
/**
 * Switches fullscreen while preserving this application's windowed rectangle.
 */
private void toggleDisplayMode() {
    if (Window.isFullscreen()) {
        Window.setFullscreen(false);
        restoreWindowedBounds();
    } else {
        rememberWindowedBounds();
        Window.setFullscreen(true);
    }
}
```

Call this once per settings/menu action. It assumes the application initially starts windowed, so a real windowed rectangle is saved before entry. A fullscreen-starting application needs its own preferred initial windowed rectangle.

Valthorne switches fullscreen on the primary monitor using its current video mode. This release does not separately preserve old windowed bounds, so keeping them in the application avoids relying on the cache after fullscreen callbacks overwrite it. The underlying improvement is tracked in [issue #3](https://github.com/tehnewb/Valthorne/issues/3).

If you do not need previous placement restoration, `Window.toggleFullscreen()` provides the simple toggle. Neither form lets you select a different monitor through this wrapper.

## Connect custom window controls

For a custom title bar, these calls belong in the corresponding button actions:

```java
Window.minimize();
```

```java
Window.maximize();
```

```java
Window.restore();
```

These are separate actions, not a sequence to run together. Restore reverses minimization/maximization; it does not load saved settings or leave fullscreen. Minimization also does not automatically stop your application's update loop.

To remove native decorations, call this during initialization or a deliberate appearance change:

```java
Window.setBorderless(true);
```

Provide your own close action and usable movement controls before removing standard chrome. Borderless does not mean fullscreen. `Window.isBorderless()` can drive a checked menu option, and `Window.setBorderless(false)` requests standard decorations again.

## Close through the normal application lifecycle

For an Exit action:

```java
Window.requestClose();
```

This lets JGL leave the loop, call your application's `dispose()`, and release runtime resources. It does not terminate the JVM immediately, and the current frame can finish. Prefer it to destroying the native window handle yourself.

## Let users turn VSync on or off

Add `import valthorne.SwapInterval;` and this method:

```java
/**
 * Applies the user's presentation synchronization preference.
 *
 * @param enabled whether swaps should synchronize with refresh
 */
private void applyVSync(boolean enabled) {
    Window.setSwapInterval(enabled ? SwapInterval.VSYNC : SwapInterval.OFF);
}
```

Call it from a settings action on the application thread. To initialize that setting's displayed state:

```java
boolean vsyncSelected = Window.getSwapInterval() == SwapInterval.VSYNC;
```

The getter reports the cached preference, not verified driver behavior. `OFF` may allow tearing and greater power use. `HALF` and `TRIPLE` request every second or third refresh; their achieved frame rates depend on the display and workload. `TRIPLE` does not mean triple buffering.

## Keep a reference tool above ordinary windows

From an “Always on top” option:

```java
Window.setAlwaysOnTop(true);
```

Use `false` to restore normal stacking. This is useful for a palette or reference panel, subject to platform support. It does not give the window keyboard focus. If an explicit user action needs to bring the application forward, request focus separately:

```java
Window.focus();
```

Do not repeatedly request focus in the update loop; that can interfere with users switching applications.

## Make a reference window partially transparent

```java
Window.setOpacity(0.85f);
```

Call this from a transparency preference and restore full opacity with `Window.setOpacity(1f)`. Supply finite values; ordinary out-of-range values are clamped to `[0, 1]`, but `NaN` is not sanitized.

This changes whole-window opacity where supported. It is separate from per-pixel framebuffer transparency. Do not combine those mechanisms without checking the native restrictions in GLFW's [transparency guide](https://www.glfw.org/docs/latest/window_guide.html#window_transparency).

## Give the application an icon

Add `import valthorne.graphics.texture.TextureData;` and place this in `init()`, using an image path accepted by your project:

```java
TextureData icon = TextureData.load("icon.png", false);
try {
    Window.setIcon(icon);
} finally {
    icon.dispose();
}
```

The `false` keeps the image's row orientation suitable for the native icon instead of vertically flipping it for a texture workflow. GLFW copies the image during the call, so this locally loaded data can be released afterward. Do not dispose shared data that another owner still needs. Desktop icon behavior varies by platform; see [GLFW window icons](https://www.glfw.org/docs/latest/window_guide.html#window_icon).

## Inspect the graphics device for a diagnostics screen

Place this in `init()` or a diagnostics action:

```java
System.out.println("Vendor: " + Window.getGraphicsCapabilities().vendor());
System.out.println("Renderer: " + Window.getGraphicsCapabilities().renderer());
System.out.println("Version: " + Window.getGraphicsCapabilities().version());
System.out.println("Compute path: " + Window.getGraphicsCapabilities().compute());
```

These values describe the actual created context, which is useful after automatic context negotiation or when collecting a bug report. A capability flag is not a performance rating. Query after initialization; the getter throws when no capability snapshot is available.

## Draw across the actual framebuffer on a high-DPI display

Window content dimensions and framebuffer pixel dimensions can differ. If your renderer needs a pixel-correct viewport, add these imports:

```java
import org.lwjgl.BufferUtils;
import java.nio.IntBuffer;

import static org.lwjgl.glfw.GLFW.glfwGetFramebufferSize;
import static org.lwjgl.opengl.GL11.glViewport;
```

Add two reusable fields, then replace `render()` with this default-framebuffer example:

```java
private final IntBuffer framebufferWidth = BufferUtils.createIntBuffer(1); // Reused native framebuffer-width output.
private final IntBuffer framebufferHeight = BufferUtils.createIntBuffer(1); // Reused native framebuffer-height output.

@Override
public void render() {
    glfwGetFramebufferSize(Window.getAddress(), framebufferWidth, framebufferHeight);
    int width = framebufferWidth.get(0);
    int height = framebufferHeight.get(0);
    if (width <= 0 || height <= 0) return;
    glViewport(0, 0, width, height);
    Window.clear(Color.NAVY);
    // Draw using your logical projection across the pixel-sized viewport.
}
```

This sets the viewport after the engine's logical-size callback has run. Keep logical dimensions for layout while using pixel dimensions for the drawable surface. If another framebuffer is bound, use that target's dimensions instead.

The native query catches scale changes even without a logical resize. Both tiny output buffers are created once, avoiding the array allocated by `Window.getFramebufferSize()` on every call. GLFW's buffer overload writes at the current buffer position without advancing it; absolute reads keep both outputs reusable. Do not replace the engine's owned callbacks to install this workaround. An engine-owned framebuffer-size callback would avoid repeated polling; that improvement is tracked in [issue #4](https://github.com/tehnewb/Valthorne/issues/4). See GLFW's [framebuffer sizing guide](https://www.glfw.org/docs/latest/window_guide.html#window_fbsize) for the coordinate distinction.

## Keep a fixed world height as the window changes shape

For a camera showing 100 world units vertically while adjusting the horizontal range to the aspect ratio, add `import org.joml.Matrix4f;` and these members. Replace `init()` and `dispose()`:

```java
private final Matrix4f cameraProjection = new Matrix4f(); // Reusable camera matrix.
private final float[] cameraValues = new float[16]; // Reusable column-major upload values.
private final WindowResizeListener cameraListener = event -> updateCamera(event.getNewWidth(), event.getNewHeight()); // Reapplies the camera after native resizing.

@Override
public void init() {
    updateCamera(Window.getWidth(), Window.getHeight());
    Window.addWindowResizeListener(cameraListener);
}

@Override
public void dispose() {
    Window.removeWindowResizeListener(cameraListener);
}

/**
 * Preserves world height while adapting horizontal coverage to the window.
 *
 * @param width logical content width
 * @param height logical content height
 */
private void updateCamera(int width, int height) {
    if (width <= 0 || height <= 0) return;
    float worldHeight = 100f;
    float worldWidth = worldHeight * width / height;
    cameraProjection.setOrtho(0f, worldWidth, 0f, worldHeight, -1f, 1f)
            .get(cameraValues);
    Window.setProjectionMatrix(cameraValues);
}
```

Use a renderer that reads Window's shared projection. Setting the matrix does not update every custom shader's uniforms or change the viewport. Native resizing rebuilds the default projection before listeners run, which is why the camera is reapplied from the listener.

## Temporarily draw a pass with another projection

For a renderer that switches between a world camera and a HUD, add two reusable arrays and a matrix:

```java
private final float[] savedProjection = new float[16]; // Projection restored after the HUD pass.
private final float[] hudProjection = new float[16]; // Reusable logical-pixel projection values.
private final Matrix4f hudMatrix = new Matrix4f(); // Matrix used to prepare the HUD projection.

/**
 * Establishes logical-pixel coordinates for a HUD rendering pass.
 */
private void drawHudPass() {
    if (Window.getWidth() <= 0 || Window.getHeight() <= 0) return;
    hudMatrix.setOrtho(0f, Window.getWidth(), 0f, Window.getHeight(), -1f, 1f)
            .get(hudProjection);
    Window.copyProjectionMatrix(savedProjection);
    try {
        Window.setProjectionMatrix(hudProjection);
        // Draw HUD content with your renderer here.
    } finally {
        Window.setProjectionMatrix(savedProjection);
    }
}
```

Import `org.joml.Matrix4f` and call `drawHudPass()` after world drawing. Flush any batches that captured or depend on the old projection before changing it, and finish the HUD batch before restoring it according to your renderer's contract.

Do not save `Window.getProjectionMatrix()` as your restoration snapshot: that array is shared and changes with the projection. `copyProjectionMatrix(...)` saves independent values without allocating a new array per pass. Custom nested passes need separate saved storage for each active scope.

## Temporarily substitute a clear color

If existing drawing code calls `Window.clear(...)` and a preview pass needs a different background, add `import java.util.function.UnaryOperator;` and scope a filter around that code:

```java
UnaryOperator<Color> previous = Window.setClearColorFilter(color -> Color.BLACK);
try {
    Window.clear(Color.NAVY);
    // Other drawing code in this scope also uses the temporary clear policy.
} finally {
    Window.setClearColorFilter(previous);
}
```

Here a requested navy clear becomes black. The filter affects clears, not every drawn color. Restoring the previous reference supports properly nested scopes and avoids leaving the policy installed after an exception. Keep filters on the rendering thread and return non-null colors.

Explicit restoration matters because this release does not clear the filter during window reset; that cleanup improvement is tracked in [issue #5](https://github.com/tehnewb/Valthorne/issues/5).

## Read content bounds through a geometry interface

For an API that accepts `Dimensional`, import `valthorne.math.geometry.Dimensional`:

```java
Dimensional bounds = Window.getDimensional();
float centerX = bounds.getX() + bounds.getWidth() * 0.5f;
float centerY = bounds.getY() + bounds.getHeight() * 0.5f;
```

The shared adapter reports content origin `(0, 0)` and live cached dimensions, making it useful for layout calculations. It is not a saved rectangle. Its position setters move the desktop window even though its position getters remain zero, so use it as a bounds provider unless your caller intentionally controls the native window.

## Use a native feature the wrapper does not expose

For example, GLFW can request attention without directly requesting keyboard focus. Add:

```java
import static org.lwjgl.glfw.GLFW.glfwRequestWindowAttention;
```

In an application-thread notification action:

```java
long handle = Window.getAddress();
if (handle != 0) glfwRequestWindowAttention(handle);
```

This is useful when a user-requested operation completes while another application is active. The desktop decides how to display the request. The handle is borrowed: do not destroy it or keep using it after shutdown. Avoid replacing callbacks owned by Valthorne, since that can disable its state tracking.

If a worker finishes the operation, hand the window action back through `JGL.runTask(...)` as shown in the [JGL examples](JGL-and-JGLConfiguration#bring-a-background-result-back-to-the-game-loop).

The [Window implementation](https://github.com/tehnewb/Valthorne/blob/main/src/main/java/valthorne/Window.java) contains the native calls behind these examples.

[← JGL and JGLConfiguration](JGL-and-JGLConfiguration) · [Mouse and Keyboard →](Mouse-and-Keyboard)

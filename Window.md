`Window` controls Valthorne's active desktop window: its size, position, presentation, framebuffer clearing, and shared projection. Use `JGLConfiguration` to choose startup settings, then use `Window` when those settings need to change while your application runs.

This reference covers every method declared by `Window` in **Valthorne 1.0.0.0**, including internal lifecycle helpers and the behavior of its dimensional adapter. Start with [JGL and JGLConfiguration](JGL-and-JGLConfiguration) if you have not set up your application lifecycle yet.

## On this page

- [A complete example](#a-complete-example)
- [Lifetime, threads, and coordinates](#lifetime-threads-and-coordinates)
- [Initialization and native access](#initialization-and-native-access)
- [Clearing and projection](#clearing-and-projection)
- [Size, position, and resize events](#size-position-and-resize-events)
- [Fullscreen and window controls](#fullscreen-and-window-controls)
- [Presentation and appearance](#presentation-and-appearance)
- [The dimensional adapter](#the-dimensional-adapter)
- [Internal methods](#internal-methods)

## A complete example

Save this as `WindowExample.java`. Resize the window to see its content dimensions in the title. Closing it lets JGL run normal application cleanup.

```java
import valthorne.Application;
import valthorne.JGL;
import valthorne.JGLConfiguration;
import valthorne.Window;
import valthorne.event.listeners.WindowResizeListener;
import valthorne.graphics.Color;

import static org.lwjgl.glfw.GLFW.GLFW_DONT_CARE;

/**
 * Demonstrates runtime window controls and a retained resize subscription.
 * JGL creates and destroys the native window around this application's lifecycle.
 */
public final class WindowExample implements Application {
    private final WindowResizeListener resizeListener = event -> updateTitle(event.getNewWidth(), event.getNewHeight()); // Retained listener identity.

    /**
     * Starts the example on the main thread.
     *
     * @param args unused command-line arguments
     */
    public static void main(String[] args) {
        /*
         * Configure initial dimensions before entering JGL's blocking loop.
         * Runtime adjustments belong in callbacks after the window exists.
         */
        JGLConfiguration config = JGLConfiguration.defaults()
                .title("Window example")
                .size(960, 540);
        JGL.init(new WindowExample(), config);
    }

    @Override
    public void init() {
        Window.setSizeLimits(640, 360, GLFW_DONT_CARE, GLFW_DONT_CARE);
        Window.addWindowResizeListener(resizeListener);
        updateTitle(Window.getWidth(), Window.getHeight());
    }

    @Override
    public void update(float delta) {
        // Update application state here.
    }

    @Override
    public void render() {
        Window.clear(Color.NAVY);
    }

    @Override
    public void dispose() {
        Window.removeWindowResizeListener(resizeListener);
    }

    /**
     * Displays content dimensions without querying the operating system again.
     *
     * @param width current logical content width
     * @param height current logical content height
     */
    private void updateTitle(int width, int height) {
        Window.setTitle("Window example - " + width + " x " + height);
    }
}
```

Use the build instructions from [Getting Started](Getting-Started), with `WindowExample` as the main class. On macOS, retain the `-XstartOnFirstThread` JVM option.

## Lifetime, threads, and coordinates

All public `Window` methods are static. Its constructor is private, and it represents one process-wide window. JGL creates that window before `Application.init()` and destroys it after `Application.dispose()`. Use window and graphics operations on the application/main thread while the context exists. A worker can enqueue a short operation with `JGL.runTask(...)`.

Some methods quietly return when no window exists; others immediately call native functions. Do not interpret the guarded methods as a general promise that every method is safe before startup or after shutdown.

There are three different coordinate spaces to keep in mind:

| Space | Relevant API | Meaning |
| --- | --- | --- |
| Desktop position | `getX()`, `getY()`, `setPosition(...)` | Window content-area position in desktop screen coordinates. Negative positions can occur in multi-monitor layouts. |
| Logical content | `getWidth()`, `getHeight()` | Window content dimensions in screen-coordinate units, excluding decorations. The default projection uses a bottom-left origin. |
| Framebuffer pixels | `getFramebufferSize()` | Actual drawable pixel dimensions, which can differ from logical dimensions on high-DPI displays. |

The current implementation updates its viewport from the **logical window-size callback**. It does not install a separate framebuffer-size callback. If your rendering requires exact high-DPI pixel viewport handling, query the framebuffer dimensions and manage that viewport deliberately. Setting a projection does not change the viewport. GLFW explains the distinction in its [window and framebuffer sizing guide](https://www.glfw.org/docs/latest/window_guide.html#window_size).

```mermaid
flowchart LR
    A[Native resize callback] --> B[Update cached width and height]
    B --> C[Set viewport from logical size]
    C --> D[Rebuild default projection]
    D --> E[Publish reusable resize event]
    E --> F[Your layout or camera listener]
```

## Initialization and native access

### init(JGLConfiguration config)

**Returns:** `void`.

Creates the native window and desktop OpenGL context, installs callbacks, records graphics capabilities, applies the swap interval, and establishes the initial viewport and projection. It enables ordinary alpha blending with source-alpha/one-minus-source-alpha factors and enables multisampling when the stored sample request is positive.

In normal applications, call `JGL.init(...)` and let JGL call this method. Calling `Window.init(...)` from `Application.init()` attempts to create a second window and throws `IllegalStateException`. Direct use also requires GLFW initialization and appropriate lifecycle ownership; it does not start input, audio, or a game loop.

A null configuration throws `NullPointerException`. An already registered window throws `IllegalStateException`. Non-desktop client APIs are rejected with `UnsupportedOperationException`; failed native creation reports an `IllegalStateException` with attempted versions and native errors. After creation, Valthorne requires its OpenGL 3.3 raster capability baseline.

Normal defaults come from the configuration: a visible, resizable, decorated 1280 × 720 window, VSync, and a desktop OpenGL 3.3 core request. Fullscreen uses the primary monitor. Ordinary non-maximized windowed startup attempts centering; see `center()` for its positioning limits. Automatic context negotiation is explained on the [configuration page](JGL-and-JGLConfiguration#automaticcontext-and-isautomaticcontext).

Initialization also installs position, focus, close, and file-drop callbacks. Position changes refresh the cache. Focus loss cancels mouse buttons and resets keyboard state before publishing a focus event. A close callback sets the close flag. File drops publish paths and cursor coordinates, with the vertical coordinate converted to the content's bottom-left convention.

### getAddress()

**Returns:** `long`; `0` when no window is registered.

Returns the borrowed GLFW window handle. Use it only for native integration that the wrapper does not expose. Do not free it, destroy the window yourself, or retain it beyond the active window's lifetime.

Native changes can bypass Valthorne's caches, and replacing its callbacks can disable resize, input-reset, or close behavior. Prefer wrapper methods when available. Reading a nonzero handle does not make graphics calls safe on an arbitrary thread.

### getGraphicsCapabilities()

**Returns:** `GraphicsCapabilities`; throws `IllegalStateException` when no capability snapshot is available.

Use this to inspect the **actual created context**, especially after automatic context negotiation. The immutable snapshot exposes `vendor()`, `renderer()`, `version()`, `raster()`, and `compute()`. For example, `Window.getGraphicsCapabilities().version()` is suitable for a diagnostics display.

`raster()` indicates support for the built-in raster baseline; `compute()` reports the feature combination used by the compute path. Neither is a performance score or a guarantee that any arbitrary shader will work. The returned snapshot describes this context's creation, not a future replacement.

## Clearing and projection

### clear(Color color)

**Returns:** `void`.

Sets the OpenGL clear color and clears the color buffer of the **currently bound framebuffer**. Call `Window.clear(Color.NAVY)` near the start of ordinary frame rendering, before drawing. If an offscreen framebuffer is bound, that is the target being cleared.

Supply a non-null color. This clears only `GL_COLOR_BUFFER_BIT`: it does not clear depth or stencil, bind the default framebuffer, reset a viewport, or present the frame. Existing OpenGL scissor and write-mask state can affect a clear. JGL performs presentation after `render()` returns.

An installed clear-color filter can replace the supplied color before clearing. The effective color must also be non-null.

### setClearColorFilter(UnaryOperator<Color> filter)

**Returns:** the previous `UnaryOperator<Color>`, or `null`.

Installs a global application-thread color policy for subsequent `Window.clear(...)` calls. Use this when a temporary rendering pass needs to substitute a background without changing the code that asks for the clear. `null` removes the filter. No colors or filters are copied or owned by the window.

Always restore the returned policy in `finally`, with nested scopes restored in reverse order:

```java
UnaryOperator<Color> previous = Window.setClearColorFilter(color -> Color.BLACK);
try {
    Window.clear(Color.NAVY);
} finally {
    Window.setClearColorFilter(previous);
}
```

Import `java.util.function.UnaryOperator` for this fragment. Avoid allocating colors on every clear when reusable values suffice. Exceptions from the filter propagate to the caller. In this release, window reset does **not** clear the filter field, making explicit restoration especially important across application runs.

### getProjectionMatrix()

**Returns:** `float[]`, a shared 16-element column-major upload array.

Reads the engine-managed projection used by shader rendering paths. The default after initialization maps `(0, 0)` through `(width, height)` with a bottom-left origin and depth limits `-1` and `1`.

Treat the returned array as read-only. It is reused and refreshed on projection changes; keeping its reference does not save a historical matrix. Editing it directly can also make the exposed array disagree with the internal matrix. Use `copyProjectionMatrix(...)` to save state and `setProjectionMatrix(...)` to change it.

### setProjectionMatrix(float[] matrixData)

**Returns:** `void`.

Copies column-major matrix values into the engine projection and refreshes its upload array. Use it for a custom camera or temporary rendering coordinate system. The array must contain at least 16 floats; null throws `NullPointerException`, and a shorter array throws `IllegalArgumentException`. The supplied array is not retained as the live upload array.

This does not change the viewport, set a fixed-function matrix stack, or automatically upload uniforms to every custom shader. Renderers must use the shared projection. A positive native window resize rebuilds the default projection before notifying listeners, so reapply your custom camera from an appropriate resize listener if needed.

### copyProjectionMatrix(float[] destination)

**Returns:** `void`.

Copies the internal projection into a caller-owned array with room for 16 floats. Use it when saving a projection for restoration, or when a renderer needs its own stable copy. Null and short arrays have the same exceptions as `setProjectionMatrix(...)`.

Allocate reusable arrays once for frequent rendering work. This example assumes `savedProjection` and `passProjection` are already allocated 16-element arrays and `passProjection` has been populated:

```java
Window.copyProjectionMatrix(savedProjection);
try {
    Window.setProjectionMatrix(passProjection);
    // Draw the pass using a renderer that reads the shared projection.
} finally {
    Window.setProjectionMatrix(savedProjection);
}
```

## Size, position, and resize events

### setTitle(String newTitle)

**Returns:** `void`.

Changes the native title, for example `Window.setTitle("My Game - Paused")`. Use it for a document name, application mode, or occasional diagnostics. Supply a non-null title and an initialized window. This method has no missing-window guard and there is no matching `Window.getTitle()` cache. Avoid rebuilding a title every frame when it only needs occasional updates.

### setSize(int width, int height)

**Returns:** `void`.

Requests positive logical content dimensions, for example `Window.setSize(1280, 720)`. Use it to apply a window-size preference. It calls the native size operation directly; it does not immediately assign the width/height cache itself and has no missing-window guard.

The native callback updates the cache, viewport, and projection. Do not assume that an immediate getter after this request has already received the callback on every platform. In fullscreen, changing size participates in video-mode selection. A non-resizable user window does not prohibit programmatic requests.

### getWidth() and getHeight()

**Each returns:** `int`; cached logical content width or height.

Use these values for content layout and the default projection's coordinate range. They are initialized from a native size query and subsequently updated by positive size callbacks. Zero or negative callback sizes are ignored, so minimizing does not necessarily change the cache to zero.

These calls do not query framebuffer pixels or native state each time. Before initialization and after normal reset, both return `0`.

### getFramebufferSize()

**Returns:** a new `int[]` containing `{pixelWidth, pixelHeight}`.

Queries the native drawable size. Use it for pixel-sized render targets, screenshots, or a deliberate pixel viewport on high-DPI displays. Call only with an active window. Do not substitute logical dimensions when exact framebuffer pixels matter.

Every call allocates the returned array. Query when needed, retain the values for the work being performed, and handle non-drawable/zero-sized states before allocating targets or dividing by dimensions. A framebuffer's pixel scale can change independently of a logical resize, so a logical resize notification alone is not a complete high-DPI change detector.

### setPosition(int x, int y)

**Returns:** `void`.

Requests a desktop position for the content area's upper-left corner. Use it when restoring a saved window placement. With no window it returns without doing anything; otherwise it updates cached coordinates immediately after making the native request, and later position callbacks can refresh them.

This moves the desktop window; it does not move objects inside the game. The platform/window manager may restrict positioning. Because the cache is assigned the request, immediate getters are not independent proof that a native move was accepted.

### getX() and getY()

**Each returns:** `int`; cached desktop X or Y position.

Use them when saving placement or adjusting one axis. They return `0` before initialization and after reset. Values are maintained by Valthorne's position operations and native callbacks, rather than queried on demand. Initialization does not unconditionally query the actual position for every startup mode, so treat the cache accordingly for maximized/fullscreen startup.

### center()

**Returns:** `void`.

Centers using the primary monitor's video-mode width/height and the cached window content dimensions. Call it when offering a “Center window” action. It updates cached X/Y and requests a native move. No active window or an unavailable primary video mode makes it return without action.

The calculation is `(monitorDimension - contentDimension) / 2`. It does not account for monitor work areas, taskbars, decoration extents, another monitor's origin, or the monitor currently containing the window. A preceding `setSize(...)` may not yet have updated cached dimensions; center after the resize has taken effect if the new size matters.

### setSizeLimits(int minW, int minH, int maxW, int maxH)

**Returns:** `void`.

Sets native content-size bounds for a resizable window. Use it to keep a layout above its minimum usable size. Pass `GLFW_DONT_CARE` independently for each unrestricted bound:

```java
Window.setSizeLimits(640, 360, GLFW_DONT_CARE, GLFW_DONT_CARE);
```

Import the constant as in the complete example. To remove every limit, pass it for all four arguments. Supply valid nonnegative bounds or that sentinel, with each specified maximum at least its minimum. The wrapper does not validate the combination and has no getter for stored limits. It returns without action when there is no window.

### addWindowResizeListener(WindowResizeListener listener)

**Returns:** `void`.

Registers a listener on `EventTypes.WINDOW_RESIZE` at priority `0`. Use it to recalculate layout or camera state after a resize. Register in application initialization and retain the exact listener for removal, as in the complete example.

Native resize processing updates the cached dimensions, viewport, and default projection **before** listeners run. The event exposes old and new dimensions. Valthorne reuses one resize event: copy values you need to retain instead of storing the event as a historical snapshot. Registering a listener does not immediately send an initial-size event; initialize your layout from the getters too.

### addWindowResizeListener(WindowResizeListener listener, int priority)

**Returns:** `void`.

Registers the listener with explicit ordering. Higher priorities run first, and equal priorities use registration order. Use this when one layout stage must precede another. Both overloads reject null with `NullPointerException`.

The same listener instance cannot be registered twice on this route. Re-adding it with a new priority does not change the existing priority; remove it first. Consuming a resize event prevents later listeners from receiving that publication, which can interrupt other layout updates. Handler failures propagate through dispatch.

### removeWindowResizeListener(WindowResizeListener listener)

**Returns:** `void`.

Unsubscribes the exact instance from the resize route. Use it when its owning screen/tool is released, or during application cleanup. A new lambda with identical code is not the original registration. Null throws `NullPointerException`; removing an absent registration is harmless.

The underlying dispatcher uses snapshots, so removal does not cancel a dispatch already using the old snapshot. Normal native resize callbacks run on the application's event-processing thread. Manually publishing a resize event through JGL is only event delivery: it does not itself resize the window or update Window's cache.

## Fullscreen and window controls

### setFullscreen(boolean fullscreen)

**Returns:** `void`.

`Window.setFullscreen(true)` switches to the primary monitor using its **current** video-mode dimensions and refresh rate. `false` detaches the monitor and requests a windowed rectangle using the currently cached X, Y, width, and height. Use this for a fullscreen preference applied while running.

The method returns immediately if no window exists. Otherwise it queries the primary video mode even when leaving fullscreen and throws `RuntimeException` if that query fails. It stores the fullscreen flag before making the native switch; it does not query the result afterward.

**Windowed bounds are not saved separately.** Fullscreen callbacks can overwrite the same size and position cache. If you want to restore a specific previous windowed rectangle, save its four values before entering and explicitly request them after leaving. Do not assume `setFullscreen(false)` restores the original rectangle automatically. This wrapper also does not accept a monitor selection.

### toggleFullscreen()

**Returns:** `void`.

Calls `setFullscreen(!fullscreen)` using the cached flag. Use it for a single fullscreen action, such as a menu item or an input press event. Avoid invoking it every update while a key remains held. It inherits the monitor selection, failure behavior, and bounds-restoration limitations above.

### isFullscreen()

**Returns:** `boolean`; initially/reset `false`.

Reads the cached fullscreen flag, initialized from configuration and changed by the wrapper's fullscreen setter. Use it for an application-controlled fullscreen toggle or menu state. It is not a native monitor query and may disagree after external native changes or platform-driven transitions.

### setBorderless(boolean borderless) and isBorderless()

**Setter returns:** `void`. **Getter returns:** `boolean`; initially/reset `false`.

`Window.setBorderless(true)` removes decorations through the native decorated attribute; `false` requests normal decorations. Use it for custom window chrome. It does not attach a monitor, resize to desktop dimensions, or set the fullscreen flag.

The setter returns if no window exists; otherwise it stores the flag and makes the native request. The getter returns that cache, initialized to the inverse of `JGLConfiguration.isDecorated()`. A borderless application may need its own movement and close controls.

### setResizable(boolean resizable) and isResizable()

**Setter returns:** `void`. **Getter returns:** `boolean`; initially/reset `true`.

`Window.setResizable(false)` requests that users cannot resize through ordinary window controls. Use it for a fixed-layout window; re-enable it when the layout supports resizing. It does not prevent `setSize(...)` from requesting a change.

The setter does nothing without a window. Otherwise it caches the choice and updates the native attribute. The getter returns the cache, not a fresh native query. Fullscreen and decoration behavior can affect whether user resizing is meaningful.

### minimize(), maximize(), and restore()

**Each returns:** `void` and does nothing without an active window.

| Method | How and why to use it |
| --- | --- |
| `minimize()` | Requests iconification, useful for a custom minimize button. JGL does not automatically pause its update loop because you called this. |
| `maximize()` | Requests maximization for a window that should use the desktop's available windowed area. This is separate from fullscreen. |
| `restore()` | Requests restoration from minimized/maximized state. It is not a saved-layout restore or a fullscreen toggle. |

Window does not expose corresponding minimized/maximized state getters. Native behavior depends on the platform and window mode.

### focus()

**Returns:** `void`.

Requests input focus for the active window; without a window it does nothing. Use it for an explicit user action that brings the application forward. A focus request is subject to operating-system policy and is not a guarantee. It does not return focus state, and repeated calls every frame can interfere with users switching applications.

### requestClose()

**Returns:** `void`.

Sets the native should-close flag. Use this for an Exit action or a finished automated run. JGL observes the flag at a loop boundary, exits, calls the original application's cleanup, and releases runtime resources. The current frame can continue after this call.

It does not immediately destroy the window or call `System.exit`. With no active window it does nothing. Prefer it to manually destroying the borrowed native handle.

## Presentation and appearance

### setSwapInterval(SwapInterval type)

**Returns:** `void`; a null argument is ignored.

Updates the cached preference and immediately applies its native interval to the current context. Call `Window.setSwapInterval(SwapInterval.VSYNC)` to change presentation while running. Unlike most guarded window setters, it does not check whether a window exists; use it with the correct current context on the application thread.

| Value | Requested behavior |
| --- | --- |
| `OFF` | Interval `0`, without refresh synchronization. |
| `VSYNC` | Interval `1`, once per refresh. |
| `HALF` | Interval `2`, every second refresh. |
| `TRIPLE` | Interval `3`, every third refresh; this does not mean triple buffering. |
| `ADAPTIVE` | Interval `-1`, requiring suitable native/driver support. |

Use VSync for ordinary synchronized presentation or deliberately choose another mode for your pacing needs. Actual timing depends on rendering and driver behavior; these are not guaranteed frame rates. See [GLFW buffer swapping](https://www.glfw.org/docs/latest/window_guide.html#buffer_swap).

### getSwapInterval()

**Returns:** `SwapInterval`.

Reads the cached setting for a graphics-options display. Before initialization and after reset it is `OFF`; normal default initialization changes it to `VSYNC`. The value tracks configuration and wrapper calls, not a verified driver-enforced interval. Direct GLFW calls can leave it out of sync.

### setAlwaysOnTop(boolean value)

**Returns:** `void`.

Requests the native floating attribute: `true` keeps a window above ordinary windows where supported; `false` restores ordinary stacking behavior. Use it for an optional utility overlay. It does nothing before creation and has no matching Window getter. This does not imply keyboard focus or universal precedence over every other system window.

### setOpacity(float opacity)

**Returns:** `void`.

Sets whole-window opacity where supported. For example, `Window.setOpacity(0.8f)` requests partial opacity, and `1f` restores full opacity. Ordinary out-of-range values are clamped to `[0, 1]`; pass a finite value, since the clamp does not sanitize `NaN`. No active window means no action.

This differs from per-pixel framebuffer alpha configured through `transparentFramebuffer(...)`. Choose the appropriate mechanism deliberately; GLFW does not define combining whole-window opacity with framebuffer transparency. See its [transparency guidance](https://www.glfw.org/docs/latest/window_guide.html#window_transparency).

### setIcon(TextureData texture)

**Returns:** `void`.

Supplies one icon image from CPU-side texture pixels. Use it to give the desktop window your application's identity. With an active window, null throws `NullPointerException`; with no window, the method returns before validating the argument.

Provide valid dimensions and native-readable RGBA pixels. The wrapper passes the buffer directly without conversion. For a file loaded with Valthorne, disable vertical flipping for icon-oriented image rows:

```java
TextureData icon = TextureData.load("icon.png", false);
try {
    Window.setIcon(icon);
} finally {
    icon.dispose();
}
```

Import `valthorne.graphics.texture.TextureData`. The image must exist at a path accepted by the loader. GLFW copies the image during the call, so this example releases its newly loaded data afterward. Do not dispose shared image data still owned elsewhere. Window does not take ownership of your `TextureData`. Desktop icon support varies by platform; see [GLFW window icons](https://www.glfw.org/docs/latest/window_guide.html#window_icon).

## The dimensional adapter

### getDimensional()

**Returns:** the shared `Dimensional` adapter.

Use it when a layout or geometry API accepts a `Dimensional` and should see the window's content dimensions. It is live and shared, not a newly allocated rectangle or an independent snapshot.

The adapter deliberately mixes **content-origin getters** with **desktop-position setters**:

| Adapter method | Exact behavior |
| --- | --- |
| `getX()`, `getY()` | Always return `0f`, the content origin. They do not return desktop position. |
| `getWidth()`, `getHeight()` | Return Window's cached content dimensions as floats. |
| `setX(float x)` | Truncates X to an integer and moves the desktop window, preserving cached desktop Y. |
| `setY(float y)` | Truncates Y and moves the window, preserving cached desktop X. |
| `setPosition(float x, float y)` | Truncates both values and delegates to `Window.setPosition(...)`. |
| `setWidth(float width)` | Truncates width and requests a native resize, retaining cached height. |
| `setHeight(float height)` | Truncates height and requests a native resize, retaining cached width. |
| `setSize(float width, float height)` | Truncates both dimensions and delegates to `Window.setSize(...)`. |

Consequently, setting adapter X to `100` will not make its `getX()` return `100`. Treat it as a content bounds provider unless your caller intentionally controls the native window. Float-to-int conversion truncates rather than rounds; use sensible finite coordinates and positive sizes. Size setters inherit asynchronous callback/cache behavior, so use `setSize(...)` for a combined change rather than assuming separate width/height requests immediately update each other's cache.

## Internal methods

These helpers are private or package-private. They explain lifecycle behavior when reading the source; they are not application-facing controls.

| Method | Responsibility |
| --- | --- |
| `Window()` | Private constructor preventing instances of the global utility. |
| `updateDefaultProjectionMatrix()` | Rebuilds the bottom-left orthographic projection from cached content size and refreshes the column-major upload array. |
| `shouldClose()` | Returns true if the handle is zero or the native close flag is set. JGL uses it as its loop condition. |
| `dispose()` | Attempts immediate-renderer cleanup, detaches/frees owned callbacks, clears context capabilities, destroys the native window, resets state, and propagates accumulated cleanup failures. |
| `resetState()` | Clears cached size/position and several callback references, resets flags and swap interval, and restores an identity projection. It performs no native destruction itself and does not clear the clear-color filter. |
| `runSafe(Runnable action)` | Captures a cleanup failure so subsequent cleanup actions can still run. |
| `appendSuppressed(Throwable primary, Throwable next)` | Preserves the first cleanup failure and attaches later ones as suppressed exceptions. |
| `rethrowUnchecked(Throwable throwable)` | Rethrows runtime exceptions/errors directly and wraps other failures. |

Read the [Window implementation](https://github.com/tehnewb/Valthorne/blob/main/src/main/java/valthorne/Window.java), [resize listener](https://github.com/tehnewb/Valthorne/blob/main/src/main/java/valthorne/event/listeners/WindowResizeListener.java), and [graphics capability snapshot](https://github.com/tehnewb/Valthorne/blob/main/src/main/java/valthorne/graphics/GraphicsCapabilities.java) for implementation details.

[← JGL and JGLConfiguration](JGL-and-JGLConfiguration) · [Introduction](Home)

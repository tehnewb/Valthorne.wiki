`JGL` runs your application. `JGLConfiguration` describes the window and runtime you want it to create. You normally build one configuration, pass it to `JGL.init(...)`, and put your game logic in the `Application` callbacks.

This page covers every public method declared by both classes in **Valthorne 1.0.0.0**, including both `init` overloads, both `subscribe` overloads, and every configuration getter. The published sources match the implementation described here. If you have not added Valthorne to your project yet, start with [Getting Started](Getting-Started).

## On this page

- [A complete example](#a-complete-example)
- [What happens during startup and each frame](#what-happens-during-startup-and-each-frame)
- [JGL method reference](#jgl-method-reference)
- [Working with JGLConfiguration](#working-with-jglconfiguration)
- [Window settings](#window-settings)
- [Rendering and audio settings](#rendering-and-audio-settings)
- [OpenGL context settings](#opengl-context-settings)
- [Platform settings and extra hints](#platform-settings-and-extra-hints)
- [Internal methods](#internal-methods)

## A complete example

Save this as `ConfiguredGame.java`. It creates a resizable window, uses VSync, and listens for window focus changes. The focus listener is kept in a field so the same instance can be unsubscribed during cleanup.

```java
import valthorne.Application;
import valthorne.JGL;
import valthorne.JGLConfiguration;
import valthorne.SwapInterval;
import valthorne.Window;
import valthorne.graphics.Color;
import valthorne.event.EventHandler;
import valthorne.event.EventTypes;
import valthorne.event.events.WindowFocusEvent;

/**
 * Opens a configured window and changes its background when focus is lost.
 * JGL owns the runtime; this application owns its event subscription.
 */
public final class ConfiguredGame implements Application {
    private boolean focused = true; // Most recently reported window focus state.
    private final EventHandler<WindowFocusEvent> focusHandler = event -> focused = event.isFocused(); // Retained subscription identity.

    /**
     * Starts the application on the process main thread.
     *
     * @param args unused command-line arguments
     */
    public static void main(String[] args) {
        /*
         * Finish configuring the window before entering the blocking runtime loop.
         * VSync requests presentation in step with the display refresh.
         */
        JGLConfiguration config = JGLConfiguration.defaults()
                .title("Configured Valthorne Game")
                .size(1280, 720)
                .resizable(true)
                .swapInterval(SwapInterval.VSYNC);

        JGL.init(new ConfiguredGame(), config);
    }

    @Override
    public void init() {
        JGL.subscribe(EventTypes.WINDOW_FOCUS, focusHandler);
    }

    @Override
    public void update(float delta) {
        // Update game state here. Delta is measured in seconds.
    }

    @Override
    public void render() {
        Window.clear(focused ? Color.NAVY : Color.BLACK);
    }

    @Override
    public void dispose() {
        JGL.unsubscribe(EventTypes.WINDOW_FOCUS, focusHandler);
    }
}
```

Run this class using the same build and JVM setup as [Getting Started](Getting-Started). On macOS, keep `-XstartOnFirstThread` in the JVM options.

## What happens during startup and each frame

```mermaid
flowchart TD
    A[Build JGLConfiguration] --> B[JGL.init]
    B --> C[Create window and OpenGL context]
    C --> D[Initialize enabled audio and input]
    D --> E[Application.init]
    E --> F{Window closing?}
    F -->|No| G[Run queued tasks]
    G --> H[Measure delta and poll native events]
    H --> I[Active application update]
    I --> J[Active application render]
    J --> K[Update FPS count, swap buffers, reset scroll]
    K --> F
    F -->|Yes| L[Original application dispose]
    L --> M[Release runtime resources and return]
```

`JGL.init(...)` blocks until the application closes or fails. Code after that call runs after shutdown. Initialization, normal input callbacks, queued tasks, `update`, `render`, and application cleanup run on the calling thread. Start JGL from `main` and keep graphics work on that thread.

There is one global JGL runtime and one active window. The loop calls `update` once and `render` once per iteration; it does not provide a fixed simulation timestep. VSync can make buffer swapping wait, but it is not a fixed update scheduler.

Call `Window.requestClose()` when your application wants to exit. The close flag is checked at the next loop boundary, so requesting closure partway through a frame does not immediately interrupt that frame.

## JGL method reference

All methods below are static. Although Java exposes a default `JGL()` constructor, constructing an instance creates no separate runtime and serves no purpose for normal application code.

### init(Application application, String title, int width, int height)

**Returns:** `void`.

Use this overload for a straightforward window with the default settings:

```java
JGL.init(new ConfiguredGame(), "My Game", 1280, 720);
```

`application` receives the lifecycle callbacks, `title` labels the window, and `width`/`height` specify its initial content size. Internally, this creates a fresh default configuration and applies `title(...)` and `size(...)`. All other settings use the defaults listed below.

Use a non-null application and title, and positive dimensions. This overload has the same blocking behavior, lifecycle, and failure handling as the configuration overload.

### init(Application application, JGLConfiguration config)

**Returns:** `void`.

Use this overload whenever you want to choose options such as fullscreen, multisampling, VSync, or audio initialization. Finish configuring `config` before passing it in.

JGL initializes GLFW, the window and graphics context, optional audio, mouse, and keyboard, then calls the original application's `init()`. After successful initialization it enters the loop shown above. On exit, it calls that original application's `dispose()` while runtime resources are still available, then attempts keyboard, mouse, window, audio, and GLFW cleanup and resets its state.

- A null application or configuration throws `NullPointerException`.
- Starting JGL while it is already running throws `IllegalStateException`. This check does not make concurrent startup supported.
- Native initialization or window creation can fail; unsupported graphics options can fail before your application's `init()` is reached.
- An exception from application callbacks or queued work leaves the loop and triggers cleanup. Cleanup failures are attached to an existing failure as suppressed exceptions where applicable.
- If your application's `init()` throws, its `dispose()` is **not** called. Release any partially created application resources in your own initialization failure handling.

After shutdown, queued tasks and subscriptions are cleared and the cached timing values are reset. A later run can start again, but simultaneous runtimes are unsupported.

### runTask(Runnable task)

**Returns:** `void`.

Queues work for execution on the application thread, before the next delta measurement and event polling. Use it to hand a small completed result from a worker thread back to code that owns graphics or application state:

```java
JGL.runTask(() -> Window.setTitle("Loading complete"));
```

This does not launch a worker or run the task immediately, even when called from the application thread. Tasks are queued in FIFO order. A null task throws `NullPointerException`; there is no returned future, cancellation handle, or result value.

The queue is drained until empty. Tasks submitted while it is being drained may run during the same pass, and continually enqueueing more work can delay the rest of the frame. Keep tasks short; do slow file access or computation elsewhere. An uncaught task exception propagates out of the runtime loop.

There is no running-state check: work submitted before startup waits for a drain, and shutdown clears pending work. Coordinate worker lifetimes with your application instead of assuming a task submitted during shutdown will execute. `getDeltaTime()` inside a queued task still reports the previous measurement because the next measurement has not happened yet.

### subscribe(EventType<T> type, EventHandler<? super T> handler)

**Returns:** `void`; `T` must extend `Event`.

Registers a handler at priority `0`. Use this for ordinary input and window listeners, usually from `Application.init()`. Select the exact route from `EventTypes`; subscribing to a base event route does not also subscribe to its subclasses.

```java
JGL.subscribe(EventTypes.WINDOW_FOCUS, focusHandler);
```

Keep the handler instance if it will need to be removed. Registering the same instance twice on the same route does not create a second subscription. Different lambda instances are different listeners, even if their code looks identical.

### subscribe(EventType<T> type, int priority, EventHandler<? super T> handler)

**Returns:** `void`; `T` must extend `Event`.

Use this overload when ordering matters, such as an input layer that should receive an event before gameplay:

```java
JGL.subscribe(EventTypes.WINDOW_FOCUS, 100, focusHandler);
```

Higher priorities run first; equal priorities run in registration order. A handler can consume an event to stop later handlers for that publication. Re-registering the same handler with a different priority does not update its existing registration: unsubscribe it first.

Both subscription overloads reject null routes and handlers. The global publisher has a fixed route table sized for the built-in event registry; arbitrary new route IDs are not automatically registered or accommodated.

### unsubscribe(EventType<T> type, EventHandler<? super T> handler)

**Returns:** `void`; `T` must extend `Event`.

Removes the exact handler instance from the specified route. Use it when a screen, tool, or application no longer owns that subscription:

```java
JGL.unsubscribe(EventTypes.WINDOW_FOCUS, focusHandler);
```

Passing a new lambda or a newly evaluated method reference is not a reliable way to identify the original handler. Removing an absent handler is harmless. Null arguments are rejected. A publication already using an older listener snapshot may still invoke a removed handler; unsubscription does not cancel work already in progress.

### publish(Event event)

**Returns:** `void`.

Delivers an event immediately to its registered route on the **calling thread**. Use it when your code is the producer of a notification. It is not an asynchronous queue, and publishing a window event does not itself change the native window.

Consumption is reset at the start of publication. Handlers run in priority order until the event is consumed or the route ends. Handler exceptions propagate to the caller, and null is rejected. Use a valid event type from the publisher's registry.

The dispatcher supports concurrent publication and subscription changes, but your handlers and mutable event objects are not automatically thread-safe. Never publish the same event instance concurrently. If a worker needs listeners to run on the application thread, queue the publication through `runTask(...)` and keep the event alive and unchanged until execution. Native input producers can reuse event objects, so copy needed values instead of retaining an input event indefinitely.

### getTime()

**Returns:** `float`, in seconds.

Reads GLFW's timer. Use it for an elapsed-time checkpoint while the runtime is initialized, for example `float startedAt = JGL.getTime();`, then subtract that value from a later reading. It is not a calendar timestamp or a per-frame duration.

Call it during the active runtime; it depends on GLFW being initialized. Conversion to `float` loses fine precision over long sessions, so use an appropriate higher-precision clock for long-duration measurements or profiling.

### getDeltaTime()

**Returns:** `float`, in seconds; initially and after shutdown `0`.

Returns the most recently measured frame interval. During `update(float delta)` it is the same value as the callback argument. Prefer that argument when it is already available; use the getter from other application-thread code that needs frame timing.

For a speed expressed in units per second, a typical update is `position += speed * delta;`. The interval is measured between consecutive frame time samples, so it includes work and waiting between them. The first sample is taken after application initialization. Delta is neither clamped nor fixed: a slow frame or pause can produce a large value. Queued tasks run before the next measurement and therefore see the preceding delta.

### getFramesPerSecond()

**Returns:** `short`; initially and after shutdown `0`.

Returns the latest completed frame-count sample. Use it for a simple diagnostics display. JGL accumulates frame deltas until at least one second has elapsed, stores that interval's frame count, and starts a new sample. The value stays unchanged between samples.

This is an approximate count, not an instantaneous rate or a precise benchmark: the actual sampling interval can exceed one second and the count is not divided by that interval. The `short` counter can also overflow at extreme rates above 32,767 frames in a sample.

### getFrameApplication()

**Returns:** `Application`, normally `null` outside an active run.

Returns the object currently receiving `update` and `render`. Use it when integrating an application wrapper or inspecting which callback target is active. During normal startup it is assigned before the original application's `init()`; during shutdown it is cleared before `dispose()`.

This is a reference to the actual object, not a copy. It reports the frame callback target, which can differ from the original lifecycle owner after `setFrameApplication(...)`.

### setFrameApplication(Application application)

**Returns:** `void`.

Changes the object receiving subsequent `update` and `render` calls. This is intended for deliberate callback wrapping or routing. Call it on the application thread, and supply a non-null application.

It does **not** call the new object's `init()`, dispose the previous object, or transfer shutdown ownership. The object originally passed to `JGL.init(...)` still receives the final `dispose()`. Any wrapper or replacement must have its initialization and resources managed explicitly.

The loop reads the target separately for update and render. A change made during update can therefore send render to the new object in that same frame. A change outside an active run is only a stored reference and is overwritten on normal startup. Avoid using this as an automatic screen lifecycle manager.

## Working with JGLConfiguration

### JGLConfiguration() and defaults()

`new JGLConfiguration()` creates a fresh configuration with the defaults below. The static `JGLConfiguration.defaults()` method returns the same kind of fresh instance; it does not return a shared singleton or reset another object.

Every setting method returns **the same `JGLConfiguration` instance** after changing its stored value. There is no `build()` step. Keep a configuration local to startup and finish editing it before calling JGL.

Configuration getters read **requested settings**, not the live window or the actual graphics format chosen by the driver. Changing this object after creation does not resize the window or change its swap interval. Use the corresponding runtime `Window` methods when you need to change an existing window; for example, `Window.setSwapInterval(SwapInterval.OFF)` changes the active setting.

Most setters simply store their argument, without checking native validity. `samples(...)` is the exception that clamps negative values. Invalid dimensions, constants, unsupported combinations, or a null swap interval may fail later during startup. Setters are not a capability test.

The following reference pairs each setter with **all its getters**. Boolean getters return the stored flag; numeric getters return the stored number or GLFW constant. Use getters to inspect, display, or validate your startup choices before running.

## Window settings

| Method and matching getters | Default | How and why to use it |
| --- | --- | --- |
| `title(String title)` → `getTitle(): String` | `"Valthorne"` | Set the window caption, for example `.title("My Game")`. Supply a non-null title. The getter returns the requested text. |
| `size(int width, int height)` → `getWidth(): int`, `getHeight(): int` | `1280`, `720` | Set the initial content dimensions with `.size(1280, 720)`. Both must be positive. These are window screen coordinates; framebuffer pixels may differ on high-DPI displays. Fullscreen uses the dimensions when selecting a video mode. The getters remain startup values after a user resize. |
| `visible(boolean visible)` → `isVisible(): boolean` | `true` | `.visible(false)` requests an initially hidden window, useful for controlled startup or automated checks. It still creates a real graphics context and runs the loop; it is not a headless backend. |
| `resizable(boolean resizable)` → `isResizable(): boolean` | `true` | `.resizable(false)` requests a fixed user-resizable window size for a fixed-layout application. This is a window-manager setting, not a restriction on programmatic resizing. |
| `fullscreen(boolean fullscreen)` → `isFullscreen(): boolean` | `false` | `.fullscreen(true)` makes Valthorne create the window on the primary monitor. Pair it with `size(...)` and optionally `refreshRate(...)`. This API does not choose an arbitrary monitor. |
| `maximized(boolean maximized)` → `isMaximized(): boolean` | `false` | `.maximized(true)` starts with the window maximized while retaining the windowed workflow. Valthorne also requests maximization after creation. Prefer this over fullscreen when users should keep their desktop window controls. |
| `focused(boolean focused)` → `isFocused(): boolean` | `true` | `.focused(false)` requests that window creation not take input focus. Useful for secondary tools. Also consider `focusOnShow(false)`, since Valthorne explicitly shows a visible window. |
| `focusOnShow(boolean focusOnShow)` → `isFocusOnShow(): boolean` | `true` | `.focusOnShow(false)` requests that showing the window not take focus. This controls showing behavior separately from the creation-time `focused(...)` request. |
| `decorated(boolean decorated)` → `isDecorated(): boolean` | `true` | `.decorated(false)` removes standard window borders and controls. Use it when implementing your own window chrome; provide your own usable movement and closing interactions as needed. It does not itself make the window fullscreen. |
| `floating(boolean floating)` → `isFloating(): boolean` | `false` | `.floating(true)` requests a window above ordinary windows, useful for a small utility or overlay. Leave it off for a normal game window. |
| `transparentFramebuffer(boolean transparentFramebuffer)` → `isTransparentFramebuffer(): boolean` | `false` | `.transparentFramebuffer(true)` requests desktop compositing through framebuffer alpha. Use it for transparent overlays; your rendering must actually preserve/write suitable alpha values. It does not automatically make an opaque background transparent. |
| `scaleToMonitor(boolean scaleToMonitor)` → `isScaleToMonitor(): boolean` | `false` | `.scaleToMonitor(true)` requests monitor-aware window scaling. Use it when designing for displays with different content scales, and test your layout on the target platform. This setting does not replace your own layout or projection handling. |

Native hints are requests subject to platform behavior. In particular, visibility, focus, decorations, and several other windowed settings do not apply the same way to fullscreen windows. See GLFW's [window hints](https://www.glfw.org/docs/latest/window_guide.html#window_hints_wnd) and [window size versus framebuffer size](https://www.glfw.org/docs/latest/window_guide.html#window_size).

## Rendering and audio settings

### samples(int samples) and getSamples()

**Default:** `0`. **Getter returns:** `int`.

Requests multisample anti-aliasing for the window framebuffer. `.samples(4)` is a common starting point for smoothing geometric edges. More samples can increase rendering and memory costs, so choose based on what your game draws and the hardware you support.

Negative inputs are stored as `0`. The getter reports the request, not the sample count actually granted. Valthorne enables `GL_MULTISAMPLE` when the stored sample count is positive. This does not automatically add multisampling to every offscreen render target or fix texture filtering artifacts.

### doubleBuffer(boolean doubleBuffer) and isDoubleBuffer()

**Default:** `true`. **Getter returns:** `boolean`.

Requests a double-buffered window so rendering can be presented with a buffer swap. Leave it enabled for the normal JGL loop, which calls swap-buffers after rendering. `.doubleBuffer(false)` is an advanced single-buffer request, not a performance switch or a way to disable VSync.

### swapInterval(SwapInterval swapInterval) and getSwapInterval()

**Default:** `SwapInterval.VSYNC`. **Getter returns:** `SwapInterval`.

Chooses the interval supplied to native buffer swapping after context creation. Use `.swapInterval(SwapInterval.VSYNC)` for ordinary synchronized presentation, or `OFF` when deliberately measuring uncapped rendering or choosing another pacing strategy. Supply a non-null enum value.

| Value | Native interval | Intended behavior |
| --- | --- | --- |
| `OFF` | `0` | Requests no refresh synchronization; tearing and higher power use are possible. |
| `VSYNC` | `1` | Requests a swap each display refresh. |
| `HALF` | `2` | Requests a swap every second refresh; about 30 presentations per second on a 60 Hz display when rendering keeps up. |
| `TRIPLE` | `3` | Requests a swap every third refresh; about 20 per second at 60 Hz. This name does not mean triple buffering. |
| `ADAPTIVE` | `-1` | Requests adaptive synchronization; support depends on native swap-control extensions and the driver. |

These values are requests, not guaranteed FPS caps. Rendering time and driver settings still matter. Check platform support before choosing adaptive mode. GLFW explains the native behavior in its [buffer swapping reference](https://www.glfw.org/docs/latest/window_guide.html#buffer_swap).

### refreshRate(int refreshRate) and getRefreshRate()

**Default:** `GLFW_DONT_CARE`. **Getter returns:** `int`.

Requests a fullscreen video-mode refresh rate in hertz, for example `.fullscreen(true).refreshRate(144)` within a fluent configuration. Use it when a particular fullscreen display mode matters. It does not make a windowed application run at that FPS and is separate from swap interval. Pass `GLFW_DONT_CARE` to remove the preference. The getter is not a monitor query.

### audioEnabled(boolean enabled) and isAudioEnabled()

**Default:** `true`. **Getter returns:** `boolean`.

Controls whether JGL initializes audio before calling your application's `init()`. Use `.audioEnabled(false)` for a silent tool or a graphics-only test that does not call the audio API. This skips initialization; it is not an audio mute or a runtime volume control.

### srgbCapable(boolean srgbCapable) and isSrgbCapable()

**Default:** `true`. **Getter returns:** `boolean`.

Requests an sRGB-capable default framebuffer. Valthorne's text rendering can use that capability for blending text edges in linear light. Keep it enabled for the normal rendering path; `.srgbCapable(false)` can be useful when deliberately checking the legacy blending path.

Requesting capability does not globally enable sRGB writes for every draw or convert all your textures. The getter reports the request, not whether the chosen framebuffer provides it.

### Framebuffer precision methods

All values in this table default to **`GLFW_DONT_CARE`**, which means no preference for that attribute. It does not mean zero bits. Use nonnegative requested counts or the sentinel; the configuration does not validate them.

| Setter | Getters, each returning `int` | How and why to use it |
| --- | --- | --- |
| `colorBits(int redBits, int greenBits, int blueBits, int alphaBits)` | `getRedBits()`, `getGreenBits()`, `getBlueBits()`, `getAlphaBits()` | `.colorBits(8, 8, 8, 8)` requests eight bits per color/alpha channel. Use explicit values when a framebuffer format matters. Each getter returns its individual channel request. |
| `depthBits(int depthBits)` | `getDepthBits()` | `.depthBits(24)` requests depth storage for rendering that actually uses depth testing. This allocates a requested framebuffer attribute; it does not enable depth testing or establish drawing order. |
| `stencilBits(int stencilBits)` | `getStencilBits()` | `.stencilBits(8)` requests stencil storage when a masking technique needs it. Drawing code must still configure and use stencil operations. |
| `accumBits(int redBits, int greenBits, int blueBits, int alphaBits)` | `getAccumRedBits()`, `getAccumGreenBits()`, `getAccumBlueBits()`, `getAccumAlphaBits()` | Stores separate legacy accumulation-buffer channel requests. Normal Valthorne applications should leave these alone; they are not a modern post-processing or temporal-accumulation API. |
| `auxBuffers(int auxBuffers)` | `getAuxBuffers()` | Stores a legacy auxiliary-buffer count. Leave it at the default for the standard renderer. It does not create Valthorne render targets. |

The getters are useful for logging your requested format; they cannot establish the actual framebuffer format. Accumulation and auxiliary buffers are legacy facilities unavailable in the normal core-profile rendering path.

## OpenGL context settings

Most games can keep the default **desktop OpenGL 3.3 core** request. Change these settings when you have a concrete graphics requirement, need diagnostics, or want Valthorne to negotiate among its supported desktop context targets.

The examples use GLFW constants through imports, for example:

```java
import static org.lwjgl.glfw.GLFW.GLFW_OPENGL_CORE_PROFILE;
```

### contextVersion(int major, int minor)

**Defaults:** `3`, `3`. **Getters:** `getContextVersionMajor(): int`, `getContextVersionMinor(): int`.

`.contextVersion(4, 3)` requests a context meeting that version requirement. Use it if your application explicitly requires newer graphics features. Unsupported requirements can make startup fail; this does not upgrade a user's driver.

Calling it switches off automatic context negotiation. Both getters report the stored explicit request, not the created context version. Avoid requesting a version below the renderer's requirements merely to make context creation succeed; Valthorne also validates raster capabilities after creation.

### automaticContext() and isAutomaticContext()

**Default:** disabled. **Getter returns:** `boolean`.

`.automaticContext()` enables creation attempts in this order: **OpenGL 4.3, then 4.1, then 3.3**. The first successful native window creation is selected. Use it to prefer a newer desktop context while retaining a 3.3 fallback for machines that cannot create the newer requests.

The method sets the stored client API to desktop OpenGL and the stored profile to core. Each creation attempt also reapplies its version, core profile, and desktop client API, overriding conflicting raw hints for those particular attributes. Other configuration remains in effect.

The version getters still report the stored explicit version, usually `3.3`, even when negotiation obtains a newer context. The method is not a query for the highest supported version. It retries failed window creation, not arbitrary failures later in renderer initialization. Call `contextVersion(...)` afterward to restore explicit-version creation.

### openglProfile(int openglProfile) and getOpenglProfile()

**Default:** `GLFW_OPENGL_CORE_PROFILE`. **Getter returns:** `int`.

Selects the OpenGL profile request. GLFW also defines `GLFW_OPENGL_COMPAT_PROFILE` and `GLFW_OPENGL_ANY_PROFILE`; availability depends on the version and platform. Keep core for ordinary Valthorne applications. Compatibility-profile experiments need a specific legacy integration reason and supported hardware. Automatic context negotiation uses core regardless of a conflicting profile hint.

### openglForwardCompat(boolean value) and getOpenglForwardCompat()

**Default:** `GLFW_TRUE` on macOS, otherwise `GLFW_FALSE`. **Getter returns:** `int`, not `boolean`.

Requests a context with deprecated functionality removed. `.openglForwardCompat(true)` stores `GLFW_TRUE`; `false` stores `GLFW_FALSE`. Preserve the macOS default for the normal core context. Use the getter when inspecting the exact native hint value.

### openglDebugContext(boolean value) and getOpenglDebugContext()

**Default:** `GLFW_FALSE`. **Getter returns:** `int`, not `boolean`.

`.openglDebugContext(true)` requests a debug context for graphics development. It can support driver diagnostics when your graphics debugging setup installs the appropriate callback. The configuration flag does not itself install a logging callback. Turn it on deliberately for debugging and check the behavior of the target driver.

### contextNoError(boolean contextNoError) and isContextNoError()

**Default:** `false`. **Getter returns:** `boolean`.

Requests no-error context behavior with `.contextNoError(true)`. This is an advanced option for a graphics path already known to be correct; invalid graphics commands may lose useful error reporting and have undefined consequences. Leave it disabled while developing or debugging. Do not combine it casually with debug or robustness requests; native support and compatibility restrictions apply.

### openglRobustness(int openglRobustness) and getOpenglRobustness()

**Default:** `GLFW_NO_ROBUSTNESS`. **Getter returns:** `int`.

Selects the requested reset-notification strategy. GLFW provides `GLFW_NO_RESET_NOTIFICATION` and `GLFW_LOSE_CONTEXT_ON_RESET` in addition to the default. Use a non-default strategy only when your application has a deliberate graphics-reset policy. Requesting robustness does not make JGL rebuild the window or recover your graphics resources after a reset.

### contextReleaseBehavior(int contextReleaseBehavior) and getContextReleaseBehavior()

**Default:** `GLFW_ANY_RELEASE_BEHAVIOR`. **Getter returns:** `int`.

Controls the requested flushing behavior when releasing a current context. Choices include `GLFW_RELEASE_BEHAVIOR_FLUSH` and `GLFW_RELEASE_BEHAVIOR_NONE`. Leave the default for the usual single-threaded JGL rendering loop. This is relevant to advanced context handoff work where synchronization and flush behavior are managed explicitly.

### contextCreationApi(int contextCreationApi) and getContextCreationApi()

**Default:** `GLFW_NATIVE_CONTEXT_API`. **Getter returns:** `int`.

Chooses how GLFW should create the context. GLFW also exposes `GLFW_EGL_CONTEXT_API` and `GLFW_OSMESA_CONTEXT_API`, but availability depends on the platform and build. Keep the native API for the standard desktop setup. An alternative needs explicit validation with Valthorne's desktop bindings and renderer; changing this value is not a supported headless-mode switch.

### clientApi(int clientApi) and getClientApi()

**Default:** `GLFW_OPENGL_API`. **Getter returns:** `int`.

Stores the requested graphics client API. Although the setter accepts a raw constant, Valthorne's current window initialization rejects values other than desktop `GLFW_OPENGL_API`. `GLFW_OPENGL_ES_API` and `GLFW_NO_API` require another backend and throw `UnsupportedOperationException` in the standard path. Use the getter to inspect the desktop request; do not use this setter to select Vulkan or OpenGL ES.

These methods expose native context requests, not promises that the renderer supports every combination. Consult GLFW's [context hints](https://www.glfw.org/docs/latest/window_guide.html#window_hints_ctx) and [context guide](https://www.glfw.org/docs/latest/context_guide.html) when working beyond the defaults.

## Platform settings and extra hints

### cocoaRetinaFramebuffer(boolean cocoaRetinaFramebuffer) and isCocoaRetinaFramebuffer()

**Default:** `true`. **Getter returns:** `boolean`.

Controls the Cocoa Retina framebuffer request. Keep it enabled for high-resolution rendering on macOS; `.cocoaRetinaFramebuffer(false)` requests the alternative behavior when testing a deliberately lower-resolution setup. It is platform-specific and does not implement your UI scaling. The stored flag can still be read on other platforms, where it has no Cocoa effect.

### cocoaFrameName(String cocoaFrameName) and getCocoaFrameName()

**Default:** `null`. **Getter returns:** `String` or `null`.

Sets the macOS frame autosave name, for example `.cocoaFrameName("MyGameWindow")`. Use a stable name when integrating with Cocoa's frame naming behavior. A null value means Valthorne skips this string hint. Valthorne also performs its own initial centering for ordinary non-maximized windowed windows, so this option alone should not be treated as a complete window-placement persistence system.

### x11ClassName(String x11ClassName) and getX11ClassName()

**Default:** `null`. **Getter returns:** `String` or `null`.

Sets the X11 window class name, for example `.x11ClassName("MyGame")`. Use it when Linux desktop/window-manager rules need to identify your application class. Null skips this hint. It does not select an X11 backend or configure Wayland application identity.

### x11InstanceName(String x11InstanceName) and getX11InstanceName()

**Default:** `null`. **Getter returns:** `String` or `null`.

Sets the X11 instance name, for example `.x11InstanceName("my-game")`. Use it to identify a particular application instance role in window-manager matching. The class and instance names are separate properties. Null skips the hint; other platforms do not acquire X11 behavior from it.

### hint(int hint, int value)

**Returns:** this configuration. **Default:** no extra entries.

Adds or replaces a raw integer GLFW window hint. Use it only when a dedicated setter does not cover your need, for example requesting fullscreen auto-iconification behavior with `hint(GLFW_AUTO_ICONIFY, GLFW_FALSE)` after importing those constants.

Extra hints are applied in insertion order after the built-in hints, so an entry can override the corresponding native request. It does **not** update the matching configuration field. For example, overriding `GLFW_SAMPLES` does not change `getSamples()` or the initialization branch that reads that getter. Prefer the dedicated setter whenever one exists.

There are later exceptions to simple override ordering: automatic context creation reapplies version/profile/client-API hints, and window initialization separately uses fields for showing, maximizing, audio, multisample enabling, and swap interval. Raw overrides can therefore disagree with higher-level behavior. An unsupported client API selected through raw hints is also rejected.

### getExtraHints()

**Returns:** `Map<Integer, Integer>`, initially empty.

Returns the **live mutable backing map**, not a copy or an unmodifiable view. Use `config.getExtraHints().remove(hintConstant)` to remove one override or `.clear()` to remove all extra entries before startup. Removing an override lets the ordinary configured/default hint apply again.

Changes through this map affect later hint application. They do not modify an existing window, and null keys or values are not valid native hints. Do not mutate the configuration or this map concurrently with initialization. String hints use the named Cocoa/X11 methods above; `hint(...)` only accepts integer values.

## Internal methods

The public methods above are the application-facing API. For readers following the implementation, these are the remaining methods declared in the two classes. They are private or package-private and should not be called by application code.

| Class and method | Responsibility |
| --- | --- |
| `JGL.disposeApplication(Application)` | Calls the original lifecycle owner's cleanup and captures a thrown failure so runtime cleanup can continue. |
| `JGL.dispose()` | Attempts subsystem cleanup, accumulates failures, and resets runtime state. |
| `JGL.resetState()` | Clears tasks and subscriptions, zeros cached timing, and releases the running-state flag. |
| `JGL.drainTasks()` | Polls and executes queued work until the queue is empty. |
| `JGL.runSafe(Runnable)` | Runs one cleanup operation and returns its failure rather than aborting the remaining cleanup sequence. |
| `JGL.appendSuppressed(Throwable, Throwable)` | Preserves the first failure and attaches later cleanup failures to it. |
| `JGL.rethrowUnchecked(Throwable)` | Rethrows runtime exceptions/errors, wrapping another throwable if necessary. |
| `JGLConfiguration.isMacOS()` | Chooses the platform-dependent forward-compatibility default from the operating-system name. |
| `JGLConfiguration.applyWindowHints()` | Resets GLFW hints, applies stored built-in and non-null string hints, then applies the extra integer map. It prepares creation; it does not create a window. |

For exact implementation details, see [JGL](https://github.com/tehnewb/Valthorne/blob/main/src/main/java/valthorne/JGL.java), [JGLConfiguration](https://github.com/tehnewb/Valthorne/blob/main/src/main/java/valthorne/JGLConfiguration.java), [Window](https://github.com/tehnewb/Valthorne/blob/main/src/main/java/valthorne/Window.java), and [EventPublisher](https://github.com/tehnewb/Valthorne/blob/main/src/main/java/valthorne/event/EventPublisher.java).

[← Getting Started](Getting-Started) · [Introduction](Home)

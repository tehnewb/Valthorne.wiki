`JGL` runs your application; `JGLConfiguration` chooses how it starts. Here are practical ways to use them: opening different kinds of windows, choosing graphics settings, handling events, measuring time, and bringing background results into the game loop.

Examples target **Valthorne 1.0.0.0**. Follow [Getting Started](Getting-Started) for dependencies and launch instructions. Start with the complete class below. Each later example explains which part to replace or extend.

## Start with a working window

Save this as `ConfiguredGame.java` and use `ConfiguredGame` as Gradle's `mainClass` or the class name in the Java launch command. It opens a window and clears the background every frame.

```java
import valthorne.Application;
import valthorne.JGL;
import valthorne.JGLConfiguration;
import valthorne.SwapInterval;
import valthorne.Window;
import valthorne.graphics.Color;

/**
 * A starting application with a configured window and a plain background.
 * Drawing happens in render; application resources belong between init and dispose.
 */
public final class ConfiguredGame implements Application {
    /**
     * Runs the application until the window closes.
     *
     * @param args unused command-line arguments
     */
    public static void main(String[] args) {
        /*
         * Choose startup settings before entering JGL's blocking loop.
         * Application callbacks run after the runtime creates the window.
         */
        JGLConfiguration config = JGLConfiguration.defaults()
                .title("My Game")
                .size(1280, 720)
                .swapInterval(SwapInterval.VSYNC);
        JGL.init(new ConfiguredGame(), config);
    }

    @Override
    public void init() {
        // Create resources and register listeners here.
    }

    @Override
    public void update(float delta) {
        // Advance game state here. Delta is in seconds.
    }

    @Override
    public void render() {
        Window.clear(Color.NAVY);
        // Draw your game after clearing the previous frame.
    }

    @Override
    public void dispose() {
        // Release resources and remove listeners owned by this application.
    }
}
```

Start JGL on the main thread. On macOS, retain the `-XstartOnFirstThread` JVM option. `JGL.init(...)` blocks until the game closes; code after it runs after runtime cleanup.

```mermaid
flowchart LR
    A[Choose settings] --> B[JGL creates the runtime]
    B --> C[Your init]
    C --> D[Input, update, render]
    D --> D
    D -->|Close requested| E[Your dispose]
    E --> F[Runtime cleanup]
```

## Open a quick prototype

Replace the configuration declaration and startup call in `main` with:

```java
JGL.init(new ConfiguredGame(), "Quick Prototype", 960, 540);
```

Use this when you only need a title and size. Everything else uses the normal defaults, including a resizable window, VSync, and audio initialization.

## Give a fixed-layout game a fixed window

Replace the `config` declaration in `main`, keeping the call to `JGL.init(new ConfiguredGame(), config)`:

```java
JGLConfiguration config = JGLConfiguration.defaults()
        .title("Puzzle Game")
        .size(960, 540)
        .resizable(false);
```

This fits a puzzle game or small tool designed around a known content size. It prevents ordinary user resizing; it does not prohibit your code from resizing later. Dimensions refer to the content area, excluding window decorations.

## Give an editor more room

For a map editor or desktop tool, start maximized with normal window controls:

```java
JGLConfiguration config = JGLConfiguration.defaults()
        .title("Map Editor")
        .size(1280, 720)
        .resizable(true)
        .maximized(true);
```

Use this when the interface benefits from the available desktop space. Maximization remains a windowed workflow; it is separate from fullscreen.

## Start fullscreen at a preferred resolution

```java
JGLConfiguration config = JGLConfiguration.defaults()
        .title("My Game")
        .fullscreen(true)
        .size(1920, 1080)
        .refreshRate(144)
        .swapInterval(SwapInterval.VSYNC);
```

This requests a fullscreen mode on the primary monitor. The resolution and refresh rate depend on supported display modes. Omit `refreshRate(144)` when there is no specific refresh preference. Refresh rate selects a fullscreen display mode; VSync controls presentation synchronization. Neither provides a fixed simulation timestep.

To change an existing window, use [Window](Window). Editing the configuration after startup does not change the live window.

## Choose a rendering preset

For synchronized presentation with multisampling to smooth geometric edges:

```java
JGLConfiguration config = JGLConfiguration.defaults()
        .title("My Game")
        .samples(4)
        .swapInterval(SwapInterval.VSYNC);
```

More samples can cost memory and rendering time. The driver chooses the actual supported framebuffer format; multisampling does not automatically apply to every offscreen target.

For a utility that can present less frequently:

```java
JGLConfiguration config = JGLConfiguration.defaults()
        .title("Preview Tool")
        .samples(0)
        .swapInterval(SwapInterval.HALF);
```

`HALF` requests a swap every second refresh, so it is not a universal 30 FPS setting. For an uncapped rendering experiment:

```java
JGLConfiguration config = JGLConfiguration.defaults()
        .title("Rendering Experiment")
        .swapInterval(SwapInterval.OFF);
```

`OFF` may allow tearing and increase power use. Actual presentation timing depends on rendering work and driver behavior. Keep default double buffering for these normal JGL loops.

<a id="automaticcontext-and-isautomaticcontext"></a>

## Prefer a newer graphics context with a fallback

```java
JGLConfiguration config = JGLConfiguration.defaults()
        .title("Graphics Demo")
        .automaticContext();
```

Use this when newer graphics features are optional. Valthorne tries desktop OpenGL 4.3, then 4.1, then 3.3 until native creation succeeds. Inspect the actual created context inside `init()`:

```java
@Override
public void init() {
    System.out.println("OpenGL: " + Window.getGraphicsCapabilities().version());
    System.out.println("Compute available: " + Window.getGraphicsCapabilities().compute());
}
```

Choose your optional rendering path from actual capabilities. Configuration version getters describe the stored explicit request, not the negotiated result. Automatic negotiation selects desktop core contexts, not OpenGL ES or Vulkan.

## Require a specific graphics baseline

For an application that genuinely requires OpenGL 4.3 and has no fallback:

```java
JGLConfiguration config = JGLConfiguration.defaults()
        .title("OpenGL 4.3 Demo")
        .contextVersion(4, 3);
```

Unsupported machines can fail at startup. Calling `contextVersion(...)` after `automaticContext()` disables negotiation. Ordinary applications using the built-in raster path can keep the default 3.3 request.

## Request graphics diagnostics during development

```java
JGLConfiguration config = JGLConfiguration.defaults()
        .title("My Game - Development")
        .openglDebugContext(true);
```

Use this with a debugging setup that installs the appropriate OpenGL debug callback. This option requests a debug context; it does not install a logger itself. Keep error checking enabled while diagnosing graphics problems.

## Create a silent utility

```java
JGLConfiguration config = JGLConfiguration.defaults()
        .title("Image Viewer")
        .audioEnabled(false);
```

This skips audio initialization, useful for a graphics-only tool or test that never calls the audio API. It is not a mute control for an application that still uses audio resources.

## Run a short check with a hidden window

Replace the configuration in `main`:

```java
JGLConfiguration config = JGLConfiguration.defaults()
        .title("Graphics Check")
        .size(320, 180)
        .visible(false)
        .audioEnabled(false)
        .swapInterval(SwapInterval.OFF);
```

Add this field and replace `update()`:

```java
private int frames; // Number of update callbacks completed by the check.

@Override
public void update(float delta) {
    if (++frames == 3) Window.requestClose();
}
```

This runs a few frames and exits through normal cleanup. A real native graphics context is still required; a hidden window is not a headless backend. The close request is checked at a loop boundary, so the current frame may still render.

## Open a utility without taking focus

```java
JGLConfiguration config = JGLConfiguration.defaults()
        .title("Reference Palette")
        .size(360, 480)
        .focused(false)
        .focusOnShow(false)
        .floating(true)
        .audioEnabled(false);
```

Use this for a reference tool users consult while working elsewhere. `focused(false)` covers creation; `focusOnShow(false)` covers showing the window. Floating requests placement above ordinary windows. All remain subject to window-manager behavior. Leave floating disabled if normal desktop stacking is preferable.

## Request a transparent overlay

```java
JGLConfiguration config = JGLConfiguration.defaults()
        .title("Overlay")
        .size(640, 360)
        .decorated(false)
        .transparentFramebuffer(true)
        .floating(true)
        .audioEnabled(false);
```

An overlay must also render transparent background pixels. Add these imports:

```java
import static org.lwjgl.opengl.GL11.GL_COLOR_BUFFER_BIT;
import static org.lwjgl.opengl.GL11.glClear;
import static org.lwjgl.opengl.GL11.glClearColor;
```

Replace `render()`:

```java
@Override
public void render() {
    glClearColor(0f, 0f, 0f, 0f);
    glClear(GL_COLOR_BUFFER_BIT);
    // Draw the visible parts of your overlay here.
}
```

An opaque clear would cover the transparency. Support depends on desktop compositing, and the configuration does not make the window click-through. Removing decorations also removes standard controls, so provide a way to close the application. See GLFW's [transparency guidance](https://www.glfw.org/docs/latest/window_guide.html#window_transparency).

## Reserve storage for stencil-based masks

```java
JGLConfiguration config = JGLConfiguration.defaults()
        .title("Masked Drawing Demo")
        .stencilBits(8);
```

Use this when your rendering technique actually uses stencil masking. The renderer must configure stencil operations and clear the stencil buffer as needed; requesting storage does not enable clipping. Similarly, request `.depthBits(24)` when a technique needs depth storage. `Window.clear(...)` clears color only.

## Add a native option without a dedicated setter

For a fullscreen display that should request not automatically iconifying on focus loss, add these imports:

```java
import static org.lwjgl.glfw.GLFW.GLFW_AUTO_ICONIFY;
import static org.lwjgl.glfw.GLFW.GLFW_FALSE;
```

Then use:

```java
JGLConfiguration config = JGLConfiguration.defaults()
        .title("Fullscreen Display")
        .fullscreen(true)
        .hint(GLFW_AUTO_ICONIFY, GLFW_FALSE);
```

Prefer dedicated configuration setters when available. Raw hints can override native requests without updating the configuration's stored fields. Automatic context creation also reapplies its own context version, profile, and client API. See GLFW's [fullscreen guide](https://www.glfw.org/docs/latest/window_guide.html#window_full_screen) for the native option.

## Move at the same speed across different frame rates

Add a position field and replace `update()`:

```java
private float playerX; // Horizontal position in world units.

@Override
public void update(float delta) {
    float speed = 120f;
    playerX += speed * delta;
}
```

The position advances 120 units per second, rather than per frame. Draw using `playerX` in your renderer. Use the supplied `delta` when it is already available; another application-thread method can read the cached value through `JGL.getDeltaTime()`.

Delta is neither fixed nor clamped. Long stalls produce large values, so a simulation needing fixed steps should maintain its own accumulator and catch-up policy.

## Show FPS without rebuilding the title every frame

Add this field and replace `update()`:

```java
private float titleTimer; // Time since the last diagnostics title refresh.

@Override
public void update(float delta) {
    titleTimer += delta;
    if (titleTimer < 1f) return;
    titleTimer %= 1f;
    Window.setTitle("My Game - " + JGL.getFramesPerSecond() + " FPS");
}
```

This makes a lightweight development display. The cached FPS sample updates roughly once a second and starts at zero. It is not a precise benchmark, and its `short` counter can overflow at extreme frame rates.

## Time a short in-game activity

Add these members, then call them from your own challenge start and finish actions while JGL is running:

```java
private float challengeStartedAt; // Runtime timer reading at the start of a challenge.

/**
 * Begins measuring a challenge during the active runtime.
 */
private void beginChallenge() {
    challengeStartedAt = JGL.getTime();
}

/**
 * Reads elapsed challenge time without changing the starting point.
 *
 * @return elapsed seconds
 */
private float challengeSeconds() {
    return JGL.getTime() - challengeStartedAt;
}
```

This is elapsed runtime timing, not calendar time. `getTime()` depends on initialized GLFW and returns a float, whose fine precision decreases over long sessions. Use a higher-precision clock for profiling or long-duration timing.

## Pause gameplay when the window loses focus

Add these imports:

```java
import valthorne.event.EventHandler;
import valthorne.event.EventTypes;
import valthorne.event.events.WindowFocusEvent;
```

Add these fields and replace `init`, `update`, and `dispose`. Keep the starter's `render()`:

```java
private boolean paused; // Whether focus loss suspends gameplay updates.
private final EventHandler<WindowFocusEvent> focusHandler = event -> paused = !event.isFocused(); // Retained subscription identity.

@Override
public void init() {
    JGL.subscribe(EventTypes.WINDOW_FOCUS, focusHandler);
}

@Override
public void update(float delta) {
    if (paused) return;
    // Advance gameplay here.
}

@Override
public void dispose() {
    JGL.unsubscribe(EventTypes.WINDOW_FOCUS, focusHandler);
}
```

Rendering and event processing continue while gameplay is paused. This does not pause audio or unrelated systems automatically. Retain the handler instance: a new lambda in `dispose()` would not identify the original subscription.

## Let a dialog handle Escape before gameplay

Add these imports:

```java
import valthorne.Keyboard;
import valthorne.event.EventHandler;
import valthorne.event.EventTypes;
import valthorne.event.events.KeyReleaseEvent;
```

Add these fields and replace `init()` and `dispose()`:

```java
private boolean dialogOpen = true; // Whether the modal dialog is visible.
private final EventHandler<KeyReleaseEvent> dialogKeys = event -> {
    if (event.getKey() == Keyboard.ESCAPE && dialogOpen) {
        dialogOpen = false;
        event.consume();
    }
}; // Handles the dialog before gameplay receives the event.
private final EventHandler<KeyReleaseEvent> gameKeys = event -> {
    if (event.getKey() == Keyboard.ESCAPE) Window.requestClose();
}; // Handles an Escape release not consumed by the dialog.

@Override
public void init() {
    JGL.subscribe(EventTypes.KEY_RELEASE, 100, dialogKeys);
    JGL.subscribe(EventTypes.KEY_RELEASE, gameKeys);
}

@Override
public void dispose() {
    JGL.unsubscribe(EventTypes.KEY_RELEASE, dialogKeys);
    JGL.unsubscribe(EventTypes.KEY_RELEASE, gameKeys);
}
```

The first Escape release closes the dialog; the next closes the application. Higher priorities run first, and consuming the event stops later handlers. Release events avoid the native key repeats delivered through Valthorne's press-event route.

Consumption does not change cached keyboard state. Gameplay that also polls held keys needs its own modal-input gating.

## Bring a background result back to the game loop

A level preview can read a local text file while its window remains responsive. Create `assets/level.txt` in your working directory, containing a few lines describing your level. Save this complete alternative application as `LevelPreview.java` and set it as your main class:

```java
import valthorne.Application;
import valthorne.JGL;
import valthorne.JGLConfiguration;
import valthorne.Window;
import valthorne.graphics.Color;

import java.io.IOException;
import java.io.UncheckedIOException;
import java.nio.charset.StandardCharsets;
import java.nio.file.Files;
import java.nio.file.Path;
import java.util.concurrent.CompletableFuture;
import java.util.concurrent.CompletionException;
import java.util.concurrent.ExecutorService;
import java.util.concurrent.Executors;

/**
 * Reads a small level file on an owned worker while the preview window remains
 * responsive. Only a short title update is handed to JGL's application thread.
 * Closing waits for this local read; network or unbounded jobs need a separate
 * bounded shutdown policy. The application owns no native loading results.
 */
public final class LevelPreview implements Application {
    private final ExecutorService worker = Executors.newSingleThreadExecutor(); // Owned local-file worker.
    private CompletableFuture<String> levelLoading; // Result retained for failure reporting and shutdown.
    private boolean acceptingResults; // Application-thread gate for queued title changes.

    /**
     * Opens a silent preview tool and starts its lifecycle.
     *
     * @param args unused command-line arguments
     */
    public static void main(String[] args) {
        /*
         * Configure the native window on the process main thread; the worker
         * is reserved for CPU-side file access after initialization.
         */
        JGLConfiguration config = JGLConfiguration.defaults()
                .title("Level Preview - loading")
                .size(960, 540)
                .audioEnabled(false);
        JGL.init(new LevelPreview(), config);
    }

    @Override
    public void init() {
        acceptingResults = true;
        levelLoading = CompletableFuture.supplyAsync(this::readLevel, worker);
        levelLoading.whenComplete((text, failure) -> JGL.runTask(() -> {
            if (!acceptingResults) return;
            if (failure != null) {
                Window.setTitle("Level Preview - unable to read level");
                return;
            }
            Window.setTitle("Level Preview - " + text.lines().count() + " lines loaded");
        }));
    }

    @Override
    public void update(float delta) {
        // Advance preview animation here while the file is loading.
    }

    @Override
    public void render() {
        Window.clear(Color.NAVY);
    }

    @Override
    public void dispose() {
        acceptingResults = false;
        worker.close();
        if (levelLoading == null) return;
        try {
            levelLoading.join();
        } catch (CompletionException failure) {
            System.err.println("Level read failed: " + failure.getCause());
        }
    }

    /**
     * Reads the example level on the worker and preserves I/O failure details.
     *
     * @return UTF-8 level contents
     * @throws UncheckedIOException if the level cannot be read
     */
    private String readLevel() {
        try {
            return Files.readString(Path.of("assets/level.txt"), StandardCharsets.UTF_8);
        } catch (IOException failure) {
            throw new UncheckedIOException("Unable to read assets/level.txt", failure);
        }
    }
}
```

The worker performs file I/O; `JGL.runTask(...)` hands the title change back to the application thread. A completion handler can run on the worker, or immediately on the registering thread if its future is already complete. Always make the handoff explicit before changing the window or gameplay state.

Failure changes the title and remains available in the retained future. Shutdown observes that future and prints its original cause even if the queued title update never runs. `ExecutorService.close()` waits for this small local read to finish and for its completion callback to enqueue the handoff, so submissions cannot arrive after JGL's final queue reset. Waiting can delay closing; unbounded/network work needs deliberate cancellation and bounded termination instead.

`acceptingResults` is read and written only on the application thread. It gates queued work during disposal; it is not a cross-thread publication flag. The completion action owns no GPU allocation that would depend on the queued task executing for cleanup.

`runTask` queues a short operation; it does not launch a worker. JGL drains its queue before measuring delta and polling events. An uncaught task exception can end the loop, so perform expensive or fallible preparation on the worker and deliver a small result. Here `text.lines().count()` is a one-time title summary, not per-frame work.

## Combine the examples into your application

When combining recipes, merge their callback bodies into the single implementation of each callback. Keep all fields together at the top of the class, create application resources and subscriptions in `init()`, and release them in `dispose()`.

For ordinary screens and pause states, one application can route its own updates. `JGL.setFrameApplication(...)` is available for carefully managed callback wrappers, but it does not initialize the replacement or transfer shutdown ownership. The original object passed to `JGL.init(...)` still receives final disposal.

If application initialization throws, JGL does not call that application's `dispose()`. Clean up partially created resources in the initialization failure path. After successful startup, `Window.requestClose()` provides the normal route through application and runtime cleanup.

The [JGL source](https://github.com/tehnewb/Valthorne/blob/main/src/main/java/valthorne/JGL.java) and [JGLConfiguration source](https://github.com/tehnewb/Valthorne/blob/main/src/main/java/valthorne/JGLConfiguration.java) contain the underlying implementation.

[← Getting Started](Getting-Started) · [Window →](Window)

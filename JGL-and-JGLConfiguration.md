[← Getting Started](Getting-Started) · [Events →](Events)

`JGL` runs your application. `JGLConfiguration` describes the window and native systems to create. These examples use **1.2.0.3** and the `MyGame` skeleton from [Getting Started](Getting-Started). Merge snippets into that class; do not create another application for each task.

For event handlers, priorities, custom events, and listener cleanup, see the [Events guide](Events).

## Choose the starting window

Import `valthorne.JGLConfiguration`. Replace the starter's `JGL.init` line in `main`:

```java
JGLConfiguration config = JGLConfiguration.defaults()
        .title("My Game")
        .size(1280, 720)
        .resizable(true);
JGL.init(new MyGame(), config);
```

Change the configuration before passing it to JGL. `JGL.init` creates native resources, calls your callbacks, and returns after shutdown. Keep it on the process main thread; macOS also needs the launch option shown in Getting Started.

For a fixed-size game, replace `.resizable(true)` with `.resizable(false)`. For an editor, choose a larger `.size(1600, 900)`. For fullscreen, add `.fullscreen(true)`; your requested dimensions are subject to the monitor's supported modes.

Other useful starting choices, each added to the same chain:

| Task | Configuration |
| --- | --- |
| Graphics-only utility | `.audioEnabled(false)` skips eager audio startup. It does not mute later audio calls. |
| Hidden graphics check | `.visible(false)`; you still need a native display/context and a close condition. |
| Reference tool | `.focused(false).focusOnShow(false).floating(true)` requests a window that stays above others without taking focus. |
| Borderless overlay | `.decorated(false).transparentFramebuffer(true)`; render transparent background pixels and provide a close action. |
| Stencil/depth technique | `.stencilBits(8).depthBits(24)` reserves storage; your renderer still configures/clears it. |

These compact fragments show which options to add. Format the completed configuration vertically like the first example. Desktop focus, transparency, and stacking depend on the window manager.

## Move using elapsed time

Add a field, then put the statement in `update(float delta)`:

```java
private float playerX; // Horizontal position in world units.
```

```java
playerX += 120f * delta;
```

`delta` is seconds, so this moves 120 units per second. Draw using `playerX` in your renderer. Delta is variable and not clamped; fixed-step simulation needs its own accumulator. `JGL.getDeltaTime()` exposes the cached value elsewhere on the application thread.

To time an activity, store `JGL.getTime()` when it starts and subtract it when it ends. This is elapsed runtime time, not calendar time; use a higher-precision clock for long sessions or profiling.

For an optional FPS display, add `private float titleTimer; // Seconds since the last title refresh.` and put this in `update`:

```java
titleTimer += delta;
if (titleTimer >= 1f) {
    titleTimer = 0f;
    Window.setTitle("My Game - " + JGL.getFramesPerSecond() + " FPS");
}
```

The cached sample updates roughly once a second, starts at zero, and is not a precise benchmark. A hidden test can instead count a few updates and call `Window.requestClose()`.

## Pause gameplay on focus loss

Import `EventHandler`, `EventTypes`, and `WindowFocusEvent` from `valthorne.event` / `valthorne.event.events`. Add these fields:

```java
private boolean paused; // Whether focus loss suspends gameplay.
private final EventHandler<WindowFocusEvent> focusHandler = event -> paused = !event.isFocused(); // Retained listener.
```

In `init`:

```java
JGL.subscribe(EventTypes.WINDOW_FOCUS, focusHandler);
```

At the start of `update`, use `if (paused) return;`. In `dispose`:

```java
JGL.unsubscribe(EventTypes.WINDOW_FOCUS, focusHandler);
```

Rendering and event processing continue. This does not pause audio automatically. Keep the same handler instance so cleanup removes the original subscription.

## Let a dialog receive Escape first

Use release events for actions that happen once. Add `Keyboard` and `KeyReleaseEvent` imports and these fields:

```java
private boolean dialogOpen = true; // Whether the dialog owns Escape.
private final EventHandler<KeyReleaseEvent> dialogKeys = event -> {
    if (event.getKey() == Keyboard.ESCAPE && dialogOpen) {
        dialogOpen = false;
        event.consume();
    }
}; // Closes the dialog before gameplay handles the event.
private final EventHandler<KeyReleaseEvent> gameKeys = event -> {
    if (event.getKey() == Keyboard.ESCAPE) Window.requestClose();
}; // Closes the application after the dialog is gone.
```

In `init`, subscribe with the dialog at a higher priority:

```java
JGL.subscribe(EventTypes.KEY_RELEASE, 100, dialogKeys);
JGL.subscribe(EventTypes.KEY_RELEASE, gameKeys);
```

Unsubscribe both in `dispose`, following the focus example. Consuming stops later handlers but does not change polled key state; gate gameplay polling while a dialog/text field is active.

## Deliver a worker result to the application

After a worker has prepared plain data, enqueue only the short application-thread change:

```java
JGL.runTask(() -> Window.setTitle("Level ready"));
```

`runTask` queues work; it does not start a worker. Do file/network work elsewhere and handle its failure there. An uncaught queued exception can end the loop. See [Assets](Assets) for an actual background-loading workflow. Stop/settle your workers before shutdown so late results do not target a closed application.

## Advanced graphics choices

During configuration, `.automaticContext()` tries desktop OpenGL 4.3, 4.1, then 3.3. In `init`, inspect what was actually created:

```java
System.out.println(Window.getGraphicsCapabilities().version());
boolean computeAvailable = Window.getGraphicsCapabilities().compute();
```

Keep the default raster path for ordinary 2D drawing. Compute-dependent rendering must verify actual support. An explicit `.contextVersion(4, 3)` disables automatic fallback and can fail on unsupported machines. `.openglDebugContext(true)` requests debug support but does not install a logging callback.

For a native option without a dedicated setter, use `.hint(key, value)` with GLFW constants. Prefer dedicated setters when available: raw hints can differ from configuration getters, and context negotiation reapplies its own context hints. See the [configuration source](https://github.com/tehnewb/Valthorne/blob/main/src/main/java/valthorne/JGLConfiguration.java) for the available options.

For transparent overlays, replace the clear in `render` with `glClearColor(0f, 0f, 0f, 0f)` followed by `glClear(GL_COLOR_BUFFER_BIT)` (static imports from `GL11`). `Window.clear` is intended for an opaque background and clears color only.

## Ownership and shutdown

Create native resources in `init`, not the constructor. Dispose what your application owns in `dispose`. If `init` throws, clean up resources created before that failure; the application does not receive normal `dispose` after failed initialization.

Changing `JGL.setFrameApplication` changes callbacks without initializing the replacement or transferring final disposal: the original application still owns shutdown. Ordinary games can keep one application and route their own screen state.

[JGL source](https://github.com/tehnewb/Valthorne/blob/main/src/main/java/valthorne/JGL.java) · [Configuration source](https://github.com/tehnewb/Valthorne/blob/main/src/main/java/valthorne/JGLConfiguration.java)

[← Getting Started](Getting-Started) · [Events →](Events)

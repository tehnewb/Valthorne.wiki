[← JGL and configuration](JGL-and-JGLConfiguration) · [Window →](Window)

Events let your application react when something happens: a key is released, the window resizes, or a file is dropped. These examples use the JGL event system and target **1.3.0.0**. Add the snippets to the shared application from [Getting Started](Getting-Started); there is no second demo application to set up.

Use events for individual actions and polling for held state. [Mouse and Keyboard](Mouse-and-Keyboard) covers movement, clicking, dragging, and text-entry recipes.

## Subscribe to an action

Import `EventHandler` and `EventTypes` from `valthorne.event`, `KeyReleaseEvent` from `valthorne.event.events`, and `valthorne.Keyboard`. Add these fields:

```java
private boolean paused; // Whether gameplay updates are paused.
private final EventHandler<KeyReleaseEvent> pauseKey = event -> {
    if (event.getKey() == Keyboard.P) paused = !paused;
}; // Retained handler for one toggle per P release.
```

In `init`:

```java
JGL.subscribe(EventTypes.KEY_RELEASE, pauseKey);
```

At the start of gameplay `update`, use `if (paused) return;`. Rendering and event processing continue. In `dispose`:

```java
JGL.unsubscribe(EventTypes.KEY_RELEASE, pauseKey);
```

Keep the original handler instance. A new lambda or method-reference object in cleanup does not identify the old subscription. Subscribing the same instance twice to one route does not duplicate it or change its priority; unsubscribe and subscribe again to change priority.

`KEY_PRESS` includes native key repeats in this release, so release events are a simple choice for toggles ([#11](https://github.com/tehnewb/Valthorne/issues/11)). Polling held keys remains appropriate for continuous movement.

## Choose the event for the job

Built-in payload classes are in `valthorne.event.events`; their route constants are in `EventTypes`.

| Task | Route | Useful payload |
| --- | --- | --- |
| Physical key command | `KEY_PRESS` / `KEY_RELEASE` | `getKey()` and event modifier flags. |
| Text entry | `TEXT_INPUT` | `getText()`; committed Unicode text, separate from physical keys. |
| Pointer button action | `MOUSE_PRESS` / `MOUSE_RELEASE` | `getButton()`, coordinates, modifiers. |
| Hover or captured drag | `MOUSE_MOVE` / `MOUSE_DRAG` | Move destination or drag deltas. |
| Wheel/trackpad action | `MOUSE_SCROLL` | `preciseXOffset()` / `preciseYOffset()` preserve fractions. |
| Layout change | `WINDOW_RESIZE` | Old/new logical content dimensions. |
| Pause/cancel capture on focus loss | `WINDOW_FOCUS` | `isFocused()`. |
| Import dropped files | `FILE_DROP` | Immutable `getPaths()` and bottom-origin window coordinates. |

Mouse coordinates use logical window units and a bottom-left origin. Convert them through the active [Viewport](Viewport) before a world-space action. Resize events describe logical dimensions; framebuffer pixels need the separate high-DPI setup on that page.

Native pointer motion uses drag routes while buttons are held, so subscribe to both move and drag if your tool needs all motion.

`THEME_DATA_CHANGE` carries `ThemeDataChangeEvent` from `valthorne.ui.theme` when theme data changes. Subscribe to it only when your own subsystem needs that notification.

Inheritance does **not** route events: subscribing to `EventTypes.KEY` does not receive key presses/releases, and `MOUSE` does not receive specialized mouse events. Those base routes apply only to explicit base-event publications. Subscribe to the concrete routes you need.

## React to a dropped file

Import `FileDropEvent`, `java.nio.file.Path`, and `java.util.List`. Add:

```java
private List<Path> pendingFiles = List.of(); // Dropped paths awaiting an application import action.
private final EventHandler<FileDropEvent> fileDrop = event -> {
    pendingFiles = event.getPaths();
}; // Retains owned immutable paths, without reading files inside the callback.
```

Subscribe to `EventTypes.FILE_DROP` in `init` and unsubscribe in `dispose`, using the earlier pattern. This stores the latest drop; process it from your import workflow and reset `pendingFiles` when handled. Validate external paths/content and perform expensive file reading on a worker. The event's path list is owned and immutable, so it can be retained after the native callback returns.

Other input/window events may be reused and changed by their producer. Copy the values you need before deferring work instead of retaining the event reference.

## Let a dialog handle Escape first

Add a dialog flag and two release handlers:

```java
private boolean dialogOpen = true; // Whether the dialog currently owns Escape.
private final EventHandler<KeyReleaseEvent> dialogKeys = event -> {
    if (event.getKey() == Keyboard.ESCAPE && dialogOpen) {
        dialogOpen = false;
        event.consume();
    }
}; // Stops this Escape release from reaching gameplay.
private final EventHandler<KeyReleaseEvent> gameKeys = event -> {
    if (event.getKey() == Keyboard.ESCAPE) Window.requestClose();
}; // Handles Escape after the dialog is gone.
```

In `init`:

```java
JGL.subscribe(EventTypes.KEY_RELEASE, 100, dialogKeys);
JGL.subscribe(EventTypes.KEY_RELEASE, gameKeys);
```

In `dispose`:

```java
JGL.unsubscribe(EventTypes.KEY_RELEASE, dialogKeys);
JGL.unsubscribe(EventTypes.KEY_RELEASE, gameKeys);
```

Larger priorities execute first. Normal priority is zero; equal priorities execute in registration order. `consume()` stops remaining handlers for that publication. It does not undo earlier handlers, cancel a native operation, or change polled keyboard/mouse state. Gate gameplay polling while a modal dialog or text field is active.

## Use a listener interface when it fits

For one route, a typed `EventHandler` lambda is usually shortest. `WindowResizeListener` and `MouseScrollListener` are specialized functional interfaces from `valthorne.event.listeners`. For example, add:

```java
private float scrollAmount; // Fractional scroll accumulated for the current screen.
private final MouseScrollListener scrolling = event -> scrollAmount += event.preciseYOffset(); // Retained scroll listener.
```

In `init` and `dispose`, respectively:

```java
JGL.subscribe(EventTypes.MOUSE_SCROLL, scrolling);
```

```java
JGL.unsubscribe(EventTypes.MOUSE_SCROLL, scrolling);
```

Use the accumulated value in your scrolling workflow and reset it when consumed. `Mouse.addScrollListener` / `removeScrollListener`, and Window's resize-listener helpers, are convenience routes to the same JGL event system; choose one registration path per owner.

`KeyListener` groups press/release callbacks; `MouseListener` groups move/drag/press/release. `KeyAdapter` and `MouseAdapter` provide no-op callbacks so a focused class can override only what it uses. Put a named implementation in its own source file. For a `KeyListener` instance named `keys`, explicitly subscribe it to both concrete JGL routes:

```java
JGL.subscribe(EventTypes.KEY_PRESS, keys);
JGL.subscribe(EventTypes.KEY_RELEASE, keys);
```

Unsubscribe from both during cleanup. MouseListener needs four routes and does not include scrolling. On a publisher your application owns, the listener's `register(publisher)` / `unregister(publisher)` helpers handle its supported routes together. JGL does not expose its private publisher for those helpers.

## Publish a notification yourself

To dispatch a built-in key-release payload from an application-thread test/action:

```java
JGL.publish(new KeyReleaseEvent(Keyboard.P, 0));
```

Handlers run immediately before `publish` returns. This tests the pause handler; it does not simulate physical input or update `Keyboard.isKeyDown`. Constructed built-in events likewise do not resize/focus the window or perform other native side effects.

Delivery runs on the **publishing thread**. Native JGL callbacks normally publish on the application thread. Publishing directly from a worker executes your handlers on that worker, which is wrong for handlers touching the window or graphics context. From a worker, hand off a short action:

```java
JGL.runTask(() -> JGL.publish(new KeyReleaseEvent(Keyboard.P, 0)));
```

This queues application-thread delivery rather than starting another worker. Use an application-lifetime gate and stop/settle producers before shutdown so late tasks do not target a closed screen. For actual game notifications, use a dedicated event instead of disguising them as keyboard input.

## Advanced: custom game events

JGL's publisher has a fixed built-in route table. It cannot accept an added application route beyond that table. Create a separately sized `EventPublisher` for your game notifications.

Save this small payload in its own `LevelLoadedEvent.java`:

```java
import valthorne.event.Event;
import valthorne.event.EventType;
import java.util.Objects;

/**
 * Announces a level name on the application's separate event publisher.
 */
public final class LevelLoadedEvent extends Event {
    /*
     * Route zero belongs to this custom publisher, not to JGL's event table.
     */
    public static final EventType<LevelLoadedEvent> TYPE = new EventType<>(0, "level-loaded");
    private final String levelName; // Immutable level identifier copied by handlers when needed.

    /**
     * Stores the name of a successfully loaded level.
     *
     * @param levelName non-null level identifier
     */
    public LevelLoadedEvent(String levelName) {
        super(TYPE);
        this.levelName = Objects.requireNonNull(levelName);
    }

    /**
     * Returns the level identifier.
     *
     * @return immutable level name
     */
    public String levelName() {
        return levelName;
    }
}
```

Import `EventPublisher` into the application and add:

```java
private final EventPublisher levelEvents = new EventPublisher(1); // One route: ID zero.
private String activeLevel; // Most recently announced level name, or null before loading.
private final EventHandler<LevelLoadedEvent> levelReady = event -> activeLevel = event.levelName(); // Retained game handler.
```

In `init`:

```java
levelEvents.register(LevelLoadedEvent.TYPE, levelReady);
```

After a level has successfully loaded, publish on the application thread:

```java
levelEvents.publish(new LevelLoadedEvent("forest"));
```

In `dispose`:

```java
levelEvents.unregister(LevelLoadedEvent.TYPE, levelReady);
```

With a private publisher whose complete lifecycle you own, `clear()` can remove all registrations at shutdown. Shared publishers require removing only your owner's handlers.

Each route ID must be unique within its publisher and lower than its constructor's route count. `EventType` names are diagnostic; matching names do not create routing, and different names with the same ID still collide. There is no global ID allocator or superclass dispatch. Never send this custom event to JGL: its ID zero would collide with JGL's built-in key route.

## Advanced: lifecycle and failure rules

- Register once when the owner becomes active; remove handlers when it leaves. Subscription retains the handler and anything it captures. JGL clears its own registry during runtime teardown, but a scene must not wait for global teardown to release listeners.
- Registration changes use snapshots. Registering/removing a handler during a publication affects later publications; the already captured handler list can still run. An in-flight publication can invoke a listener after it was unregistered.
- The publisher supports concurrent operations, but does not serialize handler execution. Concurrent publications can enter the same handler simultaneously. Keep game/UI delivery on the application thread unless your handlers deliberately handle concurrency.
- Events are mutable dispatch state, not thread-safe messages. Do not concurrently publish or recursively republish the same event instance. Consumption resets at the start of each publication, so calling `consume` before publishing does not cancel delivery.
- Handler exceptions stop remaining delivery and propagate to the publishing caller. Handle expected failures inside the responsible handler, preserving/reporting their cause. The bus does not automatically isolate failing handlers or retry them.
- Keep handlers short. Do file decoding/network work outside dispatch, then deliver a small result. Register/unregister changes allocate routing snapshots; do them on lifecycle changes, not every update.

For the underlying behavior, see [event sources](https://github.com/tehnewb/Valthorne/tree/main/src/main/java/valthorne/event) and [JGL dispatch methods](https://github.com/tehnewb/Valthorne/blob/main/src/main/java/valthorne/JGL.java).

[← JGL and configuration](JGL-and-JGLConfiguration) · [Window →](Window)

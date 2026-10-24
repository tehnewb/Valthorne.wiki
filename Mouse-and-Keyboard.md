[← Window](Window) · [Assets →](Assets)

Use **polling** for held actions such as movement. Use **events** for actions such as clicking, toggling, or entering text. These **1.3.1.1** snippets extend the [Getting Started](Getting-Started) application; import `valthorne.Keyboard` and `valthorne.Mouse` as needed.

## Move while a key is held

Add position fields:

```java
private float playerX; // Horizontal position drawn by your renderer.
private float playerY; // Vertical position drawn by your renderer.
```

Put this in `update(float delta)`:

```java
float dx = (Keyboard.isKeyDown(Keyboard.D) ? 1f : 0f) - (Keyboard.isKeyDown(Keyboard.A) ? 1f : 0f);
float dy = (Keyboard.isKeyDown(Keyboard.W) ? 1f : 0f) - (Keyboard.isKeyDown(Keyboard.S) ? 1f : 0f);
if (dx != 0f && dy != 0f) {
    dx *= 0.70710677f;
    dy *= 0.70710677f;
}
float speed = Keyboard.isShiftDown() ? 240f : 120f;
playerX += dx * speed * delta;
playerY += dy * speed * delta;
```

The diagonal adjustment keeps movement speed consistent. Multiplying by `delta` makes speed use seconds instead of frames. Draw using the updated position; input itself draws nothing.

For continuous mouse actions, poll `Mouse.isButtonDown(Mouse.LEFT)` in `update`. A firing action also needs an application-owned cooldown; otherwise it fires once per frame.

## Toggle once with a release event

Import `EventHandler` and `EventTypes` from `valthorne.event`, plus `KeyReleaseEvent` from `valthorne.event.events`. Add:

```java
private boolean paused; // Whether gameplay is paused.
private final EventHandler<KeyReleaseEvent> pauseKey = event -> {
    if (event.getKey() == Keyboard.P) paused = !paused;
}; // Retained handler for one toggle per release.
```

In `init`:

```java
JGL.subscribe(EventTypes.KEY_RELEASE, pauseKey);
```

In `dispose`:

```java
JGL.unsubscribe(EventTypes.KEY_RELEASE, pauseKey);
```

Keep this same subscribe/unsubscribe pattern for the handlers below, using their matching event type. Recreating a lambda during cleanup will not remove the original listener. A paused gameplay update can return early; rendering and input still continue.

Press events include native key repeats in this release. Release events are simplest for toggles. For a jump on initial press, keep a `spaceHeld` flag, set it on the first `KEY_PRESS`, and clear it on `KEY_RELEASE` and focus loss; ignore presses while already held.

## Handle a shortcut

Add `private boolean saveRequested; // Pending save handled by your application.` and a release handler:

```java
private final EventHandler<KeyReleaseEvent> saveKey = event -> {
    if (event.getKey() == Keyboard.S && (event.isCtrlDown() || event.isSuperDown())) {
        saveRequested = true;
        event.consume();
    }
}; // Accepts Ctrl-S or Super-S while the modifier remains held.
```

Subscribe to `KEY_RELEASE`. Process the request in your application's save workflow. `consume()` stops later event handlers; it does not change `Keyboard.isKeyDown` results. Gate polling when a dialog/text field owns input.

## Receive text

Use `TextInputEvent`, not a guessed conversion from key codes. Add:

```java
private final StringBuilder text = new StringBuilder(); // Text for the active field.
private boolean textFieldActive = true; // Whether this field currently owns text input.
private final EventHandler<TextInputEvent> typing = event -> {
    if (!textFieldActive) return;
    text.append(event.getText());
    event.consume();
}; // Accepts committed Unicode text.
```

Subscribe to `EventTypes.TEXT_INPUT`, and unsubscribe in `dispose`. At the start of gameplay `update`, return while `textFieldActive` to prevent typed movement keys also moving the player. Native text callbacks supply committed characters, not a complete editor/IME composition system.

To delete on Backspace, put this in a `KEY_RELEASE` handler when the field is active:

```java
if (event.getKey() == Keyboard.BACKSPACE && text.length() > 0) {
    int end = text.length();
    text.delete(text.offsetByCodePoints(end, -1), end);
}
```

This removes a Unicode code point without splitting a surrogate pair; full grapheme-cluster editing needs additional handling.

## Click and hover

Add `private boolean clicked; // Whether the logical button was activated.` and a `MousePressEvent` handler:

```java
private final EventHandler<MousePressEvent> button = event -> {
    if (event.getButton() != Mouse.LEFT) return;
    if (event.getX() >= 40 && event.getX() < 200 && event.getY() >= 30 && event.getY() < 80) {
        clicked = true;
        event.consume();
    }
}; // Hit-tests a 160 by 50 logical-unit rectangle.
```

Subscribe to `MOUSE_PRESS`. Mouse coordinates use logical window units with a **bottom-left origin**. To alter selection, read `event.isShiftDown()` inside the button handler. For hover, subscribe a `MouseMoveEvent` handler to `MOUSE_MOVE` and test `event.getToX()` / `event.getToY()` against the same rectangle.

With a camera or letterboxed view, convert the pointer first; see [Camera](Camera) and [Viewport](Viewport).

## Drag without snapping the object

After a hit-tested left press starts capture, add movement deltas to the object's position. Add fields:

```java
private boolean dragging; // Whether this application owns the current drag.
private float boxX = 100f; // Left edge of the drawn box.
private float boxY = 100f; // Bottom edge of the drawn box.
```

In your `MOUSE_PRESS` handler, set `dragging` only when the press hits the box. In a `MOUSE_DRAG` handler:

```java
if (dragging && event.getButton() == Mouse.LEFT) {
    boxX += event.getDeltaX();
    boxY += event.getDeltaY();
}
```

In `MOUSE_RELEASE`, clear it for the left button. Also clear it on `WINDOW_FOCUS` when `!event.isFocused()`. This preserves the grab offset and avoids retaining capture after focus loss. The matching event classes are `MousePressEvent`, `MouseDragEvent`, `MouseReleaseEvent`, and `WindowFocusEvent`.

## Use smooth scrolling

Import `valthorne.event.listeners.MouseScrollListener`. Add:

```java
private float zoom = 1f; // Zoom applied by your renderer or camera.
private final MouseScrollListener scroll = event -> {
    float factor = (float) Math.pow(1.1, event.preciseYOffset());
    zoom = Math.max(0.25f, Math.min(4f, zoom * factor));
}; // Preserves fractional wheel/trackpad movement.
```

Call `Mouse.addScrollListener(scroll)` in `init` and `Mouse.removeScrollListener(scroll)` in `dispose`. Apply `zoom` to your camera; see [Camera](Camera). Use `preciseYOffset` for trackpads instead of integer offsets.

For a scrolling panel, accumulate each offset in a `pendingScroll` field. In `update`, add `pendingScroll * 24f` to the panel's offset and reset `pendingScroll` to zero. This keeps multiple events from being lost between updates.

## Choose a cursor

In a tool-selection callback:

```java
Mouse.setCursor(Mouse.CURSOR_CROSSHAIR);
```

Use `CURSOR_IBEAM` for text and `CURSOR_ARROW` for ordinary pointing. To center the pointer, call `Mouse.setCursorPosition(Window.getWidth() / 2.0, Window.getHeight() / 2.0)`; cursor warps use GLFW's top-left coordinates.

For a custom cursor, import `TextureData` and put this in `init`:

```java
TextureData image = TextureData.load("assets/cursor.png", false);
try {
    Mouse.setCursor(image, 0, image.height() - 1);
} finally {
    image.dispose();
}
```

The native call copies pixels; the temporary decoded image is released afterward. The hotspot uses native image coordinates; this example chooses the image's top-left after accounting for the loader's layout.

## Advanced: temporary overrides and captured motion

Keep an `Object cursorOwner` field for a resize handle. On entering the handle, call `Mouse.overrideCursor(cursorOwner, Mouse.CURSOR_HRESIZE)`; on leaving, call `Mouse.clearCursorOverride(cursorOwner)`. The identity avoids clearing someone else's override. Release it during owner cleanup.

To hide the pointer, use `Mouse.setCursorMode(Mouse.CURSOR_HIDDEN)`. For relative-motion gameplay, activate capture in a deliberate user action:

```java
Mouse.setCursorMode(Mouse.CURSOR_DISABLED);
Mouse.setRawMouseMotion(true);
```

On leaving that mode, disable raw motion and restore `Mouse.CURSOR_NORMAL`. Platform support varies. Movement/delta caches are integer-based, even though precise scroll preserves fractions; do not assume subpixel pointer precision. Cursor warps may also generate movement events.

Release-specific limits: pointer positions narrow to shorts and can wrap ([#8](https://github.com/tehnewb/Valthorne/issues/8)); polled scroll loses fractions/earlier callbacks ([#7](https://github.com/tehnewb/Valthorne/issues/7)); invalid button indexes alias bits ([#9](https://github.com/tehnewb/Valthorne/issues/9)). Use valid button constants, precise scroll events, and event modifiers rather than inaccessible static Mouse modifier helpers ([#6](https://github.com/tehnewb/Valthorne/issues/6)). Key press repeats lack a repeat flag ([#11](https://github.com/tehnewb/Valthorne/issues/11)), and Caps Lock/key-to-character approximation has focus/repeat problems ([#10](https://github.com/tehnewb/Valthorne/issues/10)); use text events for actual text.

[Mouse source](https://github.com/tehnewb/Valthorne/blob/main/src/main/java/valthorne/Mouse.java) · [Keyboard source](https://github.com/tehnewb/Valthorne/blob/main/src/main/java/valthorne/Keyboard.java) · [Event package](https://github.com/tehnewb/Valthorne/tree/main/src/main/java/valthorne/event)

[← Window](Window) · [Assets →](Assets)

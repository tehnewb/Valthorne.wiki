Use `Keyboard` and `Mouse` to connect player actions to your game: movement while a key is held, a command on a key release, a click on a button, a drag across a canvas, or text entered into a field. Both are initialized by JGL before your application's `init()`.

These examples target **Valthorne 1.0.0.0**. They use polling for continuous actions and listeners for individual events. Start with the complete application below, then add the recipes you need. When combining recipes, merge their `init`, `update`, and `dispose` bodies instead of declaring duplicate callbacks.

## Start with a small input playground

Save this as `InputExample.java`. Hold the left mouse button to change the background, click to show coordinates in the title, and release Escape to close.

```java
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

/**
 * Demonstrates held-button polling and individual key/click events.
 * The application retains its subscriptions and removes them during cleanup.
 */
public final class InputExample implements Application {
    private final EventHandler<KeyReleaseEvent> exitHandler = event -> {
        if (event.getKey() == Keyboard.ESCAPE) Window.requestClose();
    }; // Exit action triggered on release, without key-repeat ambiguity.
    private final EventHandler<MousePressEvent> clickHandler = event -> {
        if (event.getButton() == Mouse.LEFT)
            Window.setTitle("Click: " + event.getX() + ", " + event.getY());
    }; // Displays the coordinates copied from each left-button press.

    /**
     * Starts the input playground on the process main thread.
     *
     * @param args unused command-line arguments
     */
    public static void main(String[] args) {
        /*
         * JGL installs the native input callbacks before application initialization.
         * Keep window and input interaction on this application thread.
         */
        JGLConfiguration config = JGLConfiguration.defaults()
                .title("Input Playground")
                .size(960, 540);
        JGL.init(new InputExample(), config);
    }

    @Override
    public void init() {
        JGL.subscribe(EventTypes.KEY_RELEASE, exitHandler);
        JGL.subscribe(EventTypes.MOUSE_PRESS, clickHandler);
    }

    @Override
    public void update(float delta) {
        // Add continuous movement or other simulation here.
    }

    @Override
    public void render() {
        Window.clear(Mouse.isButtonDown(Mouse.LEFT) ? Color.BLACK : Color.NAVY);
    }

    @Override
    public void dispose() {
        JGL.unsubscribe(EventTypes.KEY_RELEASE, exitHandler);
        JGL.unsubscribe(EventTypes.MOUSE_PRESS, clickHandler);
    }
}
```

Use [Getting Started](Getting-Started) to build and launch with `InputExample` as the main class. Keep `-XstartOnFirstThread` on macOS. Do not call the package-private input initialization or disposal methods yourself.

## Choose polling or events for the action

| Situation | Approach |
| --- | --- |
| Walk while W is held | Poll `Keyboard.isKeyDown(...)` in `update`. |
| Charge an action while a mouse button is held | Poll `Mouse.isButtonDown(...)`. |
| Activate a command once on release | Subscribe to `KEY_RELEASE` or `MOUSE_RELEASE`. |
| Capture every click, including a quick press/release between updates | Subscribe to mouse events. |
| Enter text | Subscribe to `TEXT_INPUT`. |
| Scroll or zoom with a trackpad | Use a scroll listener and precise offsets. |

Polling reads the current cache. A quick press and release processed before your next update can leave it false, so use events when each transition matters. Native callbacks update state before delivering their events; consuming an event does not undo the cached state.

```mermaid
flowchart LR
    A[JGL polls native events] --> B[Keyboard and Mouse update cached state]
    B --> C[Listeners handle individual events]
    C --> D[Application update polls held input]
    D --> E[Render and present]
    E --> F[Mouse scroll polling values reset]
```

Normal native events run on the application thread. These global caches are not a cross-thread input snapshot. Copy values if background work needs them, and never retain reusable key/mouse event objects as history.

## Try movement and dragging in a complete scene

For an example that draws the state it updates, save a square PNG at `assets/player.png` in your working directory. Save the following as `MovementExample.java` and select it as your main class. This is a separate application, not extra callbacks to paste into `InputExample`:

```java
import valthorne.Application;
import valthorne.JGL;
import valthorne.JGLConfiguration;
import valthorne.Keyboard;
import valthorne.Mouse;
import valthorne.Window;
import valthorne.event.EventHandler;
import valthorne.event.EventTypes;
import valthorne.event.events.KeyReleaseEvent;
import valthorne.event.events.MouseDragEvent;
import valthorne.event.events.MousePressEvent;
import valthorne.event.events.MouseReleaseEvent;
import valthorne.event.events.WindowFocusEvent;
import valthorne.graphics.Color;
import valthorne.graphics.texture.Texture;
import valthorne.graphics.texture.TextureBatch;

/**
 * Displays a sprite controlled by held WASD keys or left-button dragging.
 * Movement uses logical window units and seconds. Mouse deltas preserve the
 * grab offset. Focus loss cancels this application's drag state. The batch and
 * texture are allocated once after context creation and released on that thread.
 * Requires a local assets/player.png; normal frames create no Java draw objects.
 */
public final class MovementExample implements Application {
    private TextureBatch batch; // Reusable application-owned rendering batch.
    private Texture player; // Owned texture and decoded pixels loaded in init.
    private float playerX = 100f; // Left edge of the 64-unit player sprite.
    private float playerY = 100f; // Bottom edge of the player sprite.
    private boolean dragging; // Whether this application captured a left-button drag.
    private boolean focused = true; // Whether gameplay input is accepted.
    private final EventHandler<KeyReleaseEvent> exitHandler = event -> {
        if (event.getKey() == Keyboard.ESCAPE) Window.requestClose();
    }; // One exit action per Escape release.
    private final EventHandler<MousePressEvent> dragStart = event -> {
        if (event.getButton() != Mouse.LEFT) return;
        dragging = event.getX() >= playerX && event.getX() < playerX + 64f
                && event.getY() >= playerY && event.getY() < playerY + 64f;
    }; // Captures only a press inside the drawn sprite.
    private final EventHandler<MouseDragEvent> dragMove = event -> {
        if (!dragging || event.getButton() != Mouse.LEFT) return;
        playerX += event.getDeltaX();
        playerY += event.getDeltaY();
        clampPlayer();
    }; // Applies one matching drag route without snapping to the pointer.
    private final EventHandler<MouseReleaseEvent> dragEnd = event -> {
        if (event.getButton() == Mouse.LEFT) dragging = false;
    }; // Releases application capture independently of native button state.
    private final EventHandler<WindowFocusEvent> focusHandler = event -> {
        focused = event.isFocused();
        if (!focused) dragging = false;
    }; // Cancels custom capture when activation changes.

    /**
     * Opens the interactive sprite example on the process main thread.
     *
     * @param args unused command-line arguments
     */
    public static void main(String[] args) {
        /*
         * Create graphics resources only after JGL establishes the context.
         * Audio is unnecessary for this sprite interaction example.
         */
        JGLConfiguration config = JGLConfiguration.defaults()
                .title("WASD or drag the sprite - Shift to sprint - Escape to exit")
                .size(960, 540)
                .audioEnabled(false);
        JGL.init(new MovementExample(), config);
    }

    @Override
    public void init() {
        player = new Texture("assets/player.png");
        try {
            batch = new TextureBatch(16);
            JGL.subscribe(EventTypes.KEY_RELEASE, exitHandler);
            JGL.subscribe(EventTypes.MOUSE_PRESS, dragStart);
            JGL.subscribe(EventTypes.MOUSE_DRAG, dragMove);
            JGL.subscribe(EventTypes.MOUSE_RELEASE, dragEnd);
            JGL.subscribe(EventTypes.WINDOW_FOCUS, focusHandler);
        } catch (RuntimeException | Error failure) {
            try {
                if (batch != null) batch.dispose();
            } finally {
                player.dispose();
            }
            throw failure;
        }
    }

    @Override
    public void update(float delta) {
        if (!focused || dragging) return;
        float horizontal = (Keyboard.isKeyDown(Keyboard.D) ? 1f : 0f) - (Keyboard.isKeyDown(Keyboard.A) ? 1f : 0f);
        float vertical = (Keyboard.isKeyDown(Keyboard.W) ? 1f : 0f) - (Keyboard.isKeyDown(Keyboard.S) ? 1f : 0f);
        if (horizontal != 0f && vertical != 0f) {
            horizontal *= 0.70710677f;
            vertical *= 0.70710677f;
        }
        float speed = Keyboard.isShiftDown() ? 240f : 120f;
        playerX += horizontal * speed * delta;
        playerY += vertical * speed * delta;
        clampPlayer();
    }

    @Override
    public void render() {
        Window.clear(Color.NAVY);
        if (Window.getWidth() <= 0 || Window.getHeight() <= 0) return;
        batch.begin();
        batch.draw(player, playerX, playerY, 64f, 64f);
        batch.end();
    }

    @Override
    public void dispose() {
        JGL.unsubscribe(EventTypes.KEY_RELEASE, exitHandler);
        JGL.unsubscribe(EventTypes.MOUSE_PRESS, dragStart);
        JGL.unsubscribe(EventTypes.MOUSE_DRAG, dragMove);
        JGL.unsubscribe(EventTypes.MOUSE_RELEASE, dragEnd);
        JGL.unsubscribe(EventTypes.WINDOW_FOCUS, focusHandler);
        try {
            batch.dispose();
        } finally {
            player.dispose();
        }
    }

    /**
     * Keeps the sprite's lower-left corner within the current content area.
     * A window smaller than the sprite places that corner at the origin.
     */
    private void clampPlayer() {
        playerX = Math.max(0f, Math.min(Math.max(0, Window.getWidth() - 64), playerX));
        playerY = Math.max(0f, Math.min(Math.max(0, Window.getHeight() - 64), playerY));
    }
}
```

Hold WASD to move, hold Shift to sprint, or press inside the sprite and drag it. Dragging suspends keyboard movement until release, and focus loss cancels application capture. Escape closes on release, avoiding the native repeats sent through `KEY_PRESS` in this release.

`Texture(String)` owns its decoded pixels as well as its GPU texture. Both it and `TextureBatch` belong to this application's lifetime. Graphics creation happens in `init()`; the catch block releases successfully created resources if later initialization fails, since JGL will not call application `dispose()` after a failed `init()`.

Positions and drag deltas share the default bottom-left logical-coordinate drawing space. Multiplication by delta gives units per second; multiplying both diagonal components by `1 / sqrt(2)` prevents faster diagonal movement. Clamping keeps a full sprite visible when the window is at least 64 units wide/high. A smaller window clips it. For camera/viewport scaling, transform pointer coordinates and deltas into the same space as your renderer.

The first mouse-position cache is not initialized from the device in 1.0.0.0; move the pointer into the window before the first drag. Large virtual cursor coordinates also overflow this release's `short` storage. This scene demonstrates ordinary small-window interaction, not unlimited relative mouse motion. The relevant release issues remain documented below.
## Move with WASD without faster diagonal motion

Add these fields and replace `update()`:

```java
private float playerX; // Horizontal world position used by your renderer.
private float playerY; // Vertical world position used by your renderer.

@Override
public void update(float delta) {
    float horizontal = (Keyboard.isKeyDown(Keyboard.D) ? 1f : 0f) - (Keyboard.isKeyDown(Keyboard.A) ? 1f : 0f);
    float vertical = (Keyboard.isKeyDown(Keyboard.W) ? 1f : 0f) - (Keyboard.isKeyDown(Keyboard.S) ? 1f : 0f);
    if (horizontal != 0f && vertical != 0f) {
        horizontal *= 0.70710677f;
        vertical *= 0.70710677f;
    }
    float speed = Keyboard.isShiftDown() ? 240f : 120f;
    playerX += horizontal * speed * delta;
    playerY += vertical * speed * delta;
}
```

Draw your player using `playerX` and `playerY`. Multiplying by delta keeps movement in units per second. The diagonal factor is `1 / sqrt(2)`, so two held directions do not increase total speed. Shift acts as a sprint modifier.

Use the named key constants such as `W`, `UP`, `SPACE`, `LEFT_CONTROL`, and `F1`. Number-row keys are `KEY_0` through `KEY_9`; keypad keys are `KP_0` through `KP_9`. These are key identities, not text characters or layout-aware labels.

## Toggle a mode once per key release

Add this field and handler, register `pauseHandler` on `EventTypes.KEY_RELEASE` in `init()`, and unsubscribe it in `dispose()`:

```java
private boolean paused; // Whether gameplay updates are suspended.
private final EventHandler<KeyReleaseEvent> pauseHandler = event -> {
    if (event.getKey() == Keyboard.P) paused = !paused;
}; // One toggle for each P release.
```

At the beginning of gameplay update, return when `paused` is true. Rendering and event processing should continue so the next release can unpause.

This uses release intentionally: in this version, `KEY_PRESS` includes native repeat notifications without an exposed repeat flag. A simple press-event toggle can flip repeatedly while the key is held. The API improvement is tracked in [issue #11](https://github.com/tehnewb/Valthorne/issues/11).

## Trigger on the initial press while ignoring repeats

When the action should happen immediately, use a latch cleared on release and focus loss. Add these imports:

```java
import valthorne.event.events.KeyPressEvent;
import valthorne.event.events.WindowFocusEvent;
```

Add these members and merge the callback bodies with your application:

```java
private boolean spaceHeld; // Whether this application already handled the current press.
private int jumpRequests; // Example action counter for your gameplay system.
private final EventHandler<KeyPressEvent> jumpPress = event -> {
    if (event.getKey() != Keyboard.SPACE || spaceHeld) return;
    spaceHeld = true;
    jumpRequests++;
}; // Ignores repeat notifications until released.
private final EventHandler<KeyReleaseEvent> jumpRelease = event -> {
    if (event.getKey() == Keyboard.SPACE) spaceHeld = false;
}; // Rearms the next physical press.
private final EventHandler<WindowFocusEvent> jumpFocus = event -> {
    if (!event.isFocused()) spaceHeld = false;
}; // Cancels application-owned state when activation changes.

@Override
public void init() {
    JGL.subscribe(EventTypes.KEY_PRESS, jumpPress);
    JGL.subscribe(EventTypes.KEY_RELEASE, jumpRelease);
    JGL.subscribe(EventTypes.WINDOW_FOCUS, jumpFocus);
}

@Override
public void dispose() {
    JGL.unsubscribe(EventTypes.KEY_PRESS, jumpPress);
    JGL.unsubscribe(EventTypes.KEY_RELEASE, jumpRelease);
    JGL.unsubscribe(EventTypes.WINDOW_FOCUS, jumpFocus);
}
```

Use your own jump-request method instead of the counter. Application-owned latches need explicit cancellation when focus is lost; resetting the engine's held-key cache cannot reset your fields.

## Handle a modifier shortcut

For a save action triggered on S release, add this handler:

```java
private final EventHandler<KeyReleaseEvent> saveShortcut = event -> {
    if (event.getKey() != Keyboard.S) return;
    if (!event.isCtrlDown() && !event.isSuperDown()) return;
    Window.setTitle("Save requested");
    event.consume();
}; // Demonstrates a Ctrl-or-Super shortcut while the modifier remains held.
```

Subscribe it to `KEY_RELEASE` and unsubscribe on cleanup. Replace the title update with your save action. This intentionally accepts either Control or Super; choose the modifier appropriate to your product/platform policy if you need a stricter shortcut. Because it activates on release, the modifier must still be held when S is released.

Use the event's modifier flags for that event. For continuous behavior in `update()`, `Keyboard.isShiftDown()`, `isCtrlDown()`, `isAltDown()`, and `isSuperDown()` read the keyboard's cached modifier state.

## Receive actual text rather than guessing from keys

Add this import:

```java
import valthorne.event.events.TextInputEvent;
```

Add these fields and callbacks for a basic text buffer:

```java
private final StringBuilder inputText = new StringBuilder(); // Text accumulated while the field is active.
private boolean textFieldActive = true; // Your UI controls which field accepts text.
private final EventHandler<TextInputEvent> textHandler = event -> {
    if (!textFieldActive) return;
    inputText.append(event.getText());
    event.consume();
}; // Accepts committed Unicode text from the native character callback.

@Override
public void init() {
    JGL.subscribe(EventTypes.TEXT_INPUT, textHandler);
}

@Override
public void dispose() {
    JGL.unsubscribe(EventTypes.TEXT_INPUT, textHandler);
}
```

Use this path for names, chat, and editable text. One native Unicode code point can occupy two Java UTF-16 characters; do not assume every event string has length one. This is committed text, not a complete text editor or an IME composition UI.

`Keyboard.getKeyChar(...)` uses a limited US-style mapping based on cached Shift/Caps Lock. It is suitable only for a deliberate simple key-character approximation, not international text input. Caps Lock tracking also has known repeat/focus issues in this release: [issue #10](https://github.com/tehnewb/Valthorne/issues/10). GLFW explains why [key input and text input are separate](https://www.glfw.org/docs/latest/input_guide.html#input_char).

## Delete the last Unicode code point with Backspace

With the text buffer above, add this handler and subscribe/unsubscribe it on `KEY_RELEASE`:

```java
private final EventHandler<KeyReleaseEvent> backspaceHandler = event -> {
    if (!textFieldActive || event.getKey() != Keyboard.BACKSPACE) return;
    int end = inputText.length();
    if (end > 0) {
        int start = inputText.offsetByCodePoints(end, -1);
        inputText.delete(start, end);
    }
    event.consume();
}; // Removes one code point without splitting a surrogate pair.
```

This is a small buffer example, not full editor behavior: a visible grapheme can contain multiple code points, and selection, caret movement, undo, and repeat timing need their own rules. Using release gives one deletion per release; a text editor may deliberately implement held-backspace repetition.

## Stop gameplay from responding while a text field is active

Event consumption stops later listeners, but it does not make `Keyboard.isKeyDown(...)` return false. Gate the gameplay polling path explicitly:

```java
@Override
public void update(float delta) {
    if (textFieldActive) return;
    // Poll movement keys and advance gameplay here.
}
```

Use the `textFieldActive` field from the text recipe. For event-based commands, subscribe the UI at a higher priority with `JGL.subscribe(EventTypes.KEY_RELEASE, 100, handler)` and consume only actions the UI owns. Avoid consuming releases needed to clear another system's held-state latch.

## Fire continuously while a mouse button is held

Add these fields and replace `update()`:

```java
private float shotCooldown; // Seconds until another shot is allowed.
private int shotsFired; // Example counter to replace with your firing action.

@Override
public void update(float delta) {
    shotCooldown = Math.max(0f, shotCooldown - delta);
    if (!Mouse.isButtonDown(Mouse.LEFT) || shotCooldown > 0f) return;
    shotsFired++;
    shotCooldown = 0.15f;
}
```

This allows at most one shot per update, with a 0.15-second cooldown. It deliberately does not catch up missed shots after a long frame. A weapon simulation needing exact scheduled fire should choose a separate catch-up policy.

Pass a valid button constant: `LEFT`, `RIGHT`, `MIDDLE`, or `BUTTON_3` through `BUTTON_7`. Invalid indexes currently alias bits instead of being rejected; see [issue #9](https://github.com/tehnewb/Valthorne/issues/9).

## React to a click inside a rectangle

Add this handler and register it on `MOUSE_PRESS`:

```java
private final EventHandler<MousePressEvent> buttonClick = event -> {
    if (event.getButton() != Mouse.LEFT) return;
    boolean inside = event.getX() >= 40 && event.getX() < 200
            && event.getY() >= 30 && event.getY() < 80;
    if (!inside) return;
    Window.setTitle("Button activated");
    event.consume();
}; // Activates a 160 by 50 logical-unit rectangle on press.
```

Unsubscribe the same instance on cleanup. This example activates on press. For a conventional click-on-release button, remember the pressed target and activate only if the matching release is still inside it; clear that capture on focus loss.

Mouse event coordinates use a bottom-left origin in logical window coordinates. If drawing uses a camera or scaled UI, transform the event coordinates into that drawing space before hit-testing. Native press events use the latest cached cursor position, which is initially unset until a cursor callback updates it; do not treat the initial cache as a queried physical position.

## Drag an object without snapping its center to the pointer

Add these imports:

```java
import valthorne.event.events.MouseDragEvent;
import valthorne.event.events.MouseReleaseEvent;
import valthorne.event.events.WindowFocusEvent;
```

Add these members and merge their subscriptions with your application:

```java
private float boxX = 100f; // Left edge of a 100 by 60 box drawn by your renderer.
private float boxY = 100f; // Bottom edge of the box.
private boolean dragging; // Whether this application owns the active left-button drag.
private final EventHandler<MousePressEvent> dragStart = event -> {
    if (event.getButton() != Mouse.LEFT) return;
    dragging = event.getX() >= boxX && event.getX() < boxX + 100f
            && event.getY() >= boxY && event.getY() < boxY + 60f;
}; // Starts only when the press hits the box.
private final EventHandler<MouseDragEvent> dragMove = event -> {
    if (!dragging || event.getButton() != Mouse.LEFT) return;
    boxX += event.getDeltaX();
    boxY += event.getDeltaY();
}; // Applies movement deltas, preserving the original grab offset.
private final EventHandler<MouseReleaseEvent> dragEnd = event -> {
    if (event.getButton() == Mouse.LEFT) dragging = false;
}; // Ends capture for the matching button.
private final EventHandler<WindowFocusEvent> dragFocus = event -> {
    if (!event.isFocused()) dragging = false;
}; // Cancels capture when the window loses focus.

@Override
public void init() {
    JGL.subscribe(EventTypes.MOUSE_PRESS, dragStart);
    JGL.subscribe(EventTypes.MOUSE_DRAG, dragMove);
    JGL.subscribe(EventTypes.MOUSE_RELEASE, dragEnd);
    JGL.subscribe(EventTypes.WINDOW_FOCUS, dragFocus);
}

@Override
public void dispose() {
    JGL.unsubscribe(EventTypes.MOUSE_PRESS, dragStart);
    JGL.unsubscribe(EventTypes.MOUSE_DRAG, dragMove);
    JGL.unsubscribe(EventTypes.MOUSE_RELEASE, dragEnd);
    JGL.unsubscribe(EventTypes.WINDOW_FOCUS, dragFocus);
}
```

Draw your box at the stored position. These deltas match a one-to-one logical-coordinate drawing space; convert them for another camera scale. A cursor movement with buttons held produces drag events, one for each held button, rather than an ordinary move event. Filter by button so a second held button does not move the object twice.

Coordinates currently narrow to `short` inside Mouse, losing fractions and wrapping for large virtual positions. Ordinary small-window dragging can use this API, but unlimited relative-camera motion needs the precision issue addressed: [issue #8](https://github.com/tehnewb/Valthorne/issues/8).

## Track hover while no button is held

Add `import valthorne.event.events.MouseMoveEvent;` and this handler:

```java
private boolean hovered; // Whether the pointer is over a logical button rectangle.
private final EventHandler<MouseMoveEvent> hoverHandler = event -> {
    hovered = event.getToX() >= 40 && event.getToX() < 200
            && event.getToY() >= 30 && event.getToY() < 80;
}; // Reads the movement destination rather than its previous position.
```

Register/unregister it on `MOUSE_MOVE`. Use `getToX()` and `getToY()` for the movement destination. A move event's inherited X/Y describe its starting position. If you need hover while dragging, also handle drag destinations; the ordinary move route does not fire for held-button movement.

For a simple update-time position read, `Mouse.getX()` and `Mouse.getY()` expose the latest cached bottom-left coordinates. They do not query the device immediately, and this release returns `short` values.

## Zoom smoothly with wheel or trackpad input

Add `import valthorne.event.listeners.MouseScrollListener;` and these members:

```java
private float zoom = 1f; // Zoom factor applied by your camera or content renderer.
private final MouseScrollListener zoomListener = event -> {
    float factor = (float) Math.pow(1.1, event.preciseYOffset());
    zoom = Math.max(0.25f, Math.min(4f, zoom * factor));
}; // Keeps fractional scroll steps instead of truncating them.

@Override
public void init() {
    Mouse.addScrollListener(zoomListener);
}

@Override
public void dispose() {
    Mouse.removeScrollListener(zoomListener);
}
```

Feed `zoom` into your camera. The exponential factor lets fractional trackpad steps produce smaller changes naturally. Use `preciseXOffset()` for horizontal scrolling.

Prefer these event offsets to `Mouse.getScrollX()`/`getScrollY()`: those byte getters keep only the latest narrowed callback value, losing fractional steps and earlier events within the frame. The polling improvement is tracked in [issue #7](https://github.com/tehnewb/Valthorne/issues/7).

## Collect scrolling for processing once per update

For a scrollable panel whose layout is updated in one place, accumulate precise event values yourself:

```java
private float pendingScroll; // Scroll events collected since the last application update.
private float panelOffset; // Panel offset applied by your layout system.
private final MouseScrollListener panelScroll = event -> pendingScroll += event.preciseYOffset(); // Accumulates every delivered offset.

@Override
public void init() {
    Mouse.addScrollListener(panelScroll);
}

@Override
public void update(float delta) {
    panelOffset += pendingScroll * 24f;
    pendingScroll = 0f;
}

@Override
public void dispose() {
    Mouse.removeScrollListener(panelScroll);
}
```

Import `MouseScrollListener` as above. Clamp the panel offset to your content bounds in real layout code. Scroll offsets are input amounts, so this example does not multiply them by delta again. Clear application-owned pending input when changing screens or canceling a gesture as appropriate.

## Use Shift to alter a mouse action

For example, make a Shift-click request an additive selection:

```java
private final EventHandler<MousePressEvent> selectionHandler = event -> {
    if (event.getButton() != Mouse.LEFT) return;
    Window.setTitle(event.isShiftDown() ? "Add to selection" : "Replace selection");
}; // Reads modifiers captured with the button event.
```

Register/unregister on `MOUSE_PRESS`. For modifier changes during a drag, poll `Keyboard.isShiftDown()` from the application-thread drag handler; Mouse currently reuses its last button-callback modifier mask for movement events.

Do not use `Mouse.isShiftDown()` as a static call in this release. Its four modifier helpers were declared as instance methods even though Mouse cannot normally be instantiated. The API and stale movement-mask problems are tracked in [issue #6](https://github.com/tehnewb/Valthorne/issues/6).

## Choose a cursor for the active tool

When a text tool becomes active:

```java
Mouse.setCursor(Mouse.CURSOR_IBEAM);
```

When a drawing tool becomes active:

```java
Mouse.setCursor(Mouse.CURSOR_CROSSHAIR);
```

For ordinary navigation:

```java
Mouse.setCursor(Mouse.CURSOR_ARROW);
```

These are separate tool-selection actions. Other shapes include `CURSOR_HAND`, `CURSOR_HRESIZE`, `CURSOR_VRESIZE`, `CURSOR_RESIZE_NWSE`, and `CURSOR_RESIZE_NESW`, subject to native support. Changing the application cursor recreates its native cursor, so do it on state transitions rather than every frame. `getCursorShape()` reports the selected standard shape, or zero for a custom image cursor, including a currently active override.

## Temporarily show a resize cursor without losing the tool cursor

Add a stable owner token and call these methods from your handle enter/leave logic:

```java
private final Object resizeCursorOwner = new Object(); // Identity owning this temporary cursor override.

/**
 * Displays a horizontal resize cursor while the handle owns hover/capture.
 */
private void enterResizeHandle() {
    Mouse.overrideCursor(resizeCursorOwner, Mouse.CURSOR_HRESIZE);
}

/**
 * Releases this handle's override without clearing another owner's newer override.
 */
private void leaveResizeHandle() {
    Mouse.clearCursorOverride(resizeCursorOwner);
}
```

Release the override when the handle is hidden/disposed as well. The override retains the application's latest standard or custom cursor for restoration. Ownership uses object identity; create the token once. This is one active override, not a stack: a newer owner replaces the previous owner, and a stale release does nothing.

## Use a custom image cursor

Add `import valthorne.graphics.texture.TextureData;` and run this during initialization or a tool change:

```java
TextureData cursorImage = TextureData.load("cursor.png", false);
try {
    Mouse.setCursor(cursorImage, 0, cursorImage.height() - 1);
} finally {
    cursorImage.dispose();
}
```

This requests a hotspot at the image's top-left. The wrapper accepts hotspot Y using its bottom-origin convention, then converts it for GLFW. Loading without vertical flipping keeps the pixel rows suitable for a native cursor. Hotspots are clamped to image bounds; use valid nonempty RGBA image data.

The native cursor copies the image data, so this locally loaded buffer can be released afterward. Do not dispose data shared with another owner. An active UI override remains visible until its owner releases it. Native cursor creation can fail; this release replaces/destroys the previous application cursor before completing replacement, so failure is not a transactional restore of the old cursor.

## Hide the pointer or capture relative motion

For an application-drawn pointer, hide the native cursor over the window:

```java
Mouse.setCursorMode(Mouse.CURSOR_HIDDEN);
```

For a camera mode needing unconstrained relative motion:

```java
Mouse.setCursorMode(Mouse.CURSOR_DISABLED);
Mouse.setRawMouseMotion(true);
```

Restore ordinary interaction on leaving that mode:

```java
Mouse.setRawMouseMotion(false);
Mouse.setCursorMode(Mouse.CURSOR_NORMAL);
```

Call these on mode transitions, not every frame. Hidden and disabled are different: hidden keeps ordinary positioning, while disabled uses GLFW's virtual cursor behavior. Raw motion is applied where supported while disabled; unsupported backends ignore the request.

The mode controls work independently of the coordinate-storage limitation in [issue #8](https://github.com/tehnewb/Valthorne/issues/8). Do not build an unlimited camera from this release's short-based mouse positions without addressing that limitation. GLFW describes [cursor modes and raw motion](https://www.glfw.org/docs/latest/input_guide.html#cursor_mode).

## Place the cursor in the center of the window

For an explicit user-driven recenter action:

```java
Mouse.setCursorPosition(Window.getWidth() * 0.5, Window.getHeight() * 0.5);
```

Unlike Mouse's position getters and events, the setter accepts GLFW's **top-left-origin** coordinates. For a target expressed in bottom-left logical coordinates:

```java
double targetX = 100.0;
double targetY = 80.0;
Mouse.setCursorPosition(targetX, Window.getHeight() - targetY);
```

This may generate movement callbacks and is subject to native focus/platform behavior. The cache changes through callbacks, not by immediate assignment inside the setter. Avoid forcing cursor positions during ordinary UI interaction; use disabled mode for a relative camera instead of repeatedly warping to the center.

## Keep listener ownership clear

The examples subscribe directly to the specific route they need. If you prefer one listener object for several actions, `Keyboard.addKeyListener(...)` accepts a `KeyListener` implementing **both** `keyPressed` and `keyReleased`. `Mouse.addMouseListener(...)` accepts a `MouseListener` implementing press, release, move, and drag callbacks. Neither interface is a single-method lambda target in this release.

Use `removeKeyListener(...)` or `removeMouseListener(...)` with the same instance when that owner is released. Mouse scrolling is separate: add/remove a `MouseScrollListener`. Higher-priority direct JGL subscriptions can order UI before gameplay, but removal does not cancel an already captured dispatch snapshot.

On focus loss, Valthorne clears held keys and mouse buttons. Clear your own drag targets, press latches, and pending actions too. Never assume engine cache cancellation will clean up application-owned state. For input recording, copy keys, coordinates, modifiers, and offsets during the callback rather than keeping a reused event reference.

Sources: [Keyboard](https://github.com/tehnewb/Valthorne/blob/main/src/main/java/valthorne/Keyboard.java), [Mouse](https://github.com/tehnewb/Valthorne/blob/main/src/main/java/valthorne/Mouse.java), and [event routes](https://github.com/tehnewb/Valthorne/blob/main/src/main/java/valthorne/event/EventTypes.java).

[← Window](Window) · [Assets →](Assets)

[← JGL and configuration](JGL-and-JGLConfiguration) · [Mouse and Keyboard →](Mouse-and-Keyboard)

`Window` controls the single native window created by JGL. These examples target **1.0.0.0** and extend the [Getting Started](Getting-Started) application. Call window operations on the application thread after startup.

## Clear the frame

Keep this at the beginning of `render`, before drawing:

```java
Window.clear(Color.NAVY);
```

Import `valthorne.graphics.Color`. For a pause state, use `Window.clear(paused ? Color.BLACK : Color.NAVY)`, where your application owns the `paused` boolean. The clear affects color, not depth or stencil buffers.

## Change the title or size

In a settings/menu callback, use:

```java
Window.setTitle("Map Editor - forest.map");
Window.setSize(1280, 720);
```

Size means content dimensions in logical window units. Resize notifications update cached dimensions; getters need not reflect a requested size immediately. Call these on changes rather than each frame.

To impose a minimum editor size, import `GLFW_DONT_CARE` statically from GLFW and run this once in `init`:

```java
Window.setSizeLimits(640, 360, GLFW_DONT_CARE, GLFW_DONT_CARE);
```

Use `GLFW_DONT_CARE` for all four arguments to remove limits.

## Recalculate layout after resizing

Import `valthorne.event.events.WindowResizeEvent` only if you name its type, and `valthorne.event.listeners.WindowResizeListener` for the listener. Add these fields:

```java
private float centerX; // Horizontal layout anchor.
private float centerY; // Vertical layout anchor.
private final WindowResizeListener layout = event -> {
    centerX = event.getNewWidth() * 0.5f;
    centerY = event.getNewHeight() * 0.5f;
}; // Retained resize subscription.
```

In `init`:

```java
centerX = Window.getWidth() * 0.5f;
centerY = Window.getHeight() * 0.5f;
Window.addWindowResizeListener(layout);
```

In `dispose`, call `Window.removeWindowResizeListener(layout)`. Your renderer can position content at `centerX`/`centerY`. For centering the native window, call `Window.center()`; after requesting a new size, wait for its resize notification before centering so the cached size is current.

## Switch fullscreen and keep the windowed rectangle

Add these fields:

```java
private int savedX; // Windowed desktop position before fullscreen.
private int savedY; // Windowed desktop position before fullscreen.
private int savedWidth; // Windowed content width before fullscreen.
private int savedHeight; // Windowed content height before fullscreen.
```

Put this in your fullscreen-button callback:

```java
if (Window.isFullscreen()) {
    Window.setFullscreen(false);
    Window.setSize(savedWidth, savedHeight);
    Window.setPosition(savedX, savedY);
} else {
    savedX = Window.getX();
    savedY = Window.getY();
    savedWidth = Window.getWidth();
    savedHeight = Window.getHeight();
    Window.setFullscreen(true);
}
```

This recipe starts windowed and stores that rectangle before entering fullscreen. Save those values in your own preferences if you also want to restore them on the next launch. Display modes and placement remain subject to the monitor/window manager.

## Connect window controls

Each line below belongs in the matching button/menu action; they are independent examples:

```java
Window.minimize();
Window.maximize();
Window.restore();
Window.setBorderless(true);
Window.requestClose();
```

Use `requestClose` for normal shutdown. JGL finishes the current loop boundary, disposes the application, then releases native systems. Restore the normal frame with `setBorderless(false)` when desired.

Import `valthorne.SwapInterval` and apply a VSync preference with:

```java
Window.setSwapInterval(SwapInterval.VSYNC);
```

Use `SwapInterval.OFF` for unsynchronized swaps. This is a presentation preference, not a fixed simulation timestep.

For a reference tool, `Window.setAlwaysOnTop(true)` requests floating placement, `Window.focus()` requests focus, and `Window.setOpacity(0.85f)` requests partial opacity. These are separate choices and depend on the desktop environment.

## Set an icon

Import `valthorne.graphics.texture.TextureData`. Supply an RGBA image at the working-directory path and put this in `init`:

```java
TextureData icon = TextureData.load("assets/icon.png", false);
try {
    Window.setIcon(icon);
} finally {
    icon.dispose();
}
```

The native setter copies pixels during the call; release the temporary decoded image afterward. Icon behavior varies by platform.

## Advanced: framebuffer pixels and projection

Logical window sizes and actual framebuffer pixels can differ on high-DPI displays. **1.0.0.0** initializes a native viewport using logical dimensions ([#4](https://github.com/tehnewb/Valthorne/issues/4)). Use [Viewport](Viewport)'s physical-pixel setup for drawing and picking.

For a direct full-frame renderer, import `org.lwjgl.BufferUtils` and `java.nio.IntBuffer`; statically import `glfwGetFramebufferSize` from `org.lwjgl.glfw.GLFW` and `glViewport` from `org.lwjgl.opengl.GL11`. Add reusable fields:

```java
private final IntBuffer framebufferWidth = BufferUtils.createIntBuffer(1); // Physical width output.
private final IntBuffer framebufferHeight = BufferUtils.createIntBuffer(1); // Physical height output.
```

At the start of `render`:

```java
glfwGetFramebufferSize(Window.getAddress(), framebufferWidth, framebufferHeight);
int width = framebufferWidth.get(0);
int height = framebufferHeight.get(0);
if (width <= 0 || height <= 0) return;
glViewport(0, 0, width, height);
Window.clear(Color.NAVY);
```

The native viewport chooses pixel coverage; your projection still chooses world coordinates. [Camera](Camera) shows fixed-world-height projections and separate HUD rendering without editing matrices by hand.

For a custom renderer, save shared projection before a temporary pass. Add reusable `float[16]` fields named `savedProjection` and `hudProjection`, prepare the latter using your own matrix, and use:

```java
Window.copyProjectionMatrix(savedProjection);
try {
    Window.setProjectionMatrix(hudProjection);
    // Draw and flush the HUD here.
} finally {
    Window.setProjectionMatrix(savedProjection);
}
```

Finish pending batched draws before changing/restoring projection. Prefer the scoped camera/viewport recipes for ordinary drawing.

## Advanced: temporary policies and native access

Import `java.util.function.UnaryOperator` for a temporary clear-color policy:

```java
UnaryOperator<Color> previous = Window.setClearColorFilter(color -> Color.BLACK);
try {
    Window.clear(Color.NAVY);
} finally {
    Window.setClearColorFilter(previous);
}
```

For diagnostics, inspect `Window.getGraphicsCapabilities()` in `init`; it reports vendor, renderer, version, and feature support for the actual context. `Window.getDimensional()` exposes logical content bounds through the geometry interface for layout.

When a native feature has no wrapper, use `Window.getAddress()` after startup. For example, statically import `glfwRequestWindowAttention` and call `glfwRequestWindowAttention(Window.getAddress())` from a notification action. Do not retain a handle past shutdown.

[Window source](https://github.com/tehnewb/Valthorne/blob/main/src/main/java/valthorne/Window.java) · [GLFW window guide](https://www.glfw.org/docs/latest/window_guide.html)

[← JGL and configuration](JGL-and-JGLConfiguration) · [Mouse and Keyboard →](Mouse-and-Keyboard)

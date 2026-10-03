[← Assets](Assets) · [Viewport →](Viewport)

A camera selects which part of the world you see. A viewport selects where and how that view fits the window. These **1.0.0.0** snippets use the [Getting Started](Getting-Started) application with the fixed-world setup from [Viewport](Viewport).

## Follow a player

Import `valthorne.camera.OrthographicCamera`, add a camera and player-position fields:

```java
private final OrthographicCamera camera = new OrthographicCamera(); // Centered, Y-up world view.
private float playerX = 160f; // Player's world X coordinate.
private float playerY = 90f; // Player's world Y coordinate.
```

In `init`, attach the camera to your actual viewport:

```java
camera.setCenter(playerX, playerY);
viewport.setCamera(camera);
```

After moving the player in `update`:

```java
camera.setCenter(playerX, playerY);
```

Render through the viewport's bind/unbind scope as shown on [Viewport](Viewport). That scope rebuilds and applies the camera projection. Merely changing the camera does not change an unrelated renderer's projection. Cameras contain reusable Java state and need no native disposal.

## Zoom in or out

In a menu/button action:

```java
camera.setZoom(2f);
```

At zoom 2, the visible world span is half its normal width/height. Zoom 0.5 shows twice as much. Set 1 to reset. For a user-selected value, validate it is finite and choose a useful bounded range (for example 0.5–4); the library's 0.001 floor is not a suitable gameplay range, and NaN/infinity are not reliably rejected ([#22](https://github.com/tehnewb/Valthorne/issues/22)).

For a mouse wheel, [input](Mouse-and-Keyboard)'s `preciseYOffset()` recipe calculates a multiplicative factor; apply the resulting bounded zoom to this camera.

![Native output showing the same world at zoom one, zoom two, and a moved camera center.](https://raw.githubusercontent.com/wiki/tehnewb/Valthorne/images/camera-comparison.png)

Captured with Valthorne 1.0.0.0 using a [320 × 180 test image](https://raw.githubusercontent.com/wiki/tehnewb/Valthorne/images/example-world.png). The first two panels keep the camera centered at (160, 90); the last moves it to (230, 90). Zooming enlarges the scene; moving the center changes which part is visible.

## Follow smoothly

Import `org.joml.Vector2f`. Replace the exact-follow statement in `update` with:

```java
float blend = (float) -Math.expm1(-8.0 * delta);
Vector2f center = camera.getCenter();
camera.setCenter(center.x + (playerX - center.x) * blend, center.y + (playerY - center.y) * blend);
```

The camera catches up rather than snapping. The exponential blend keeps the response similar across frame rates. Initialize it at the player's position so the first view is immediate. `getCenter` returns camera-owned mutable state; prefer setters to update it.

## Stop at a level edge

For a level from `(0, 0)` to `(960, 540)`, put this after following/panning in `update`:

```java
float halfWidth = viewport.getWorldWidth() * 0.5f / camera.getZoom();
float halfHeight = viewport.getWorldHeight() * 0.5f / camera.getZoom();
Vector2f center = camera.getCenter();
float x = halfWidth * 2f >= 960f ? 480f : Math.max(halfWidth, Math.min(960f - halfWidth, center.x));
float y = halfHeight * 2f >= 540f ? 270f : Math.max(halfHeight, Math.min(540f - halfHeight, center.y));
camera.setCenter(x, y);
```

This keeps visible edges inside the level. If an axis is smaller than the view, it centers that axis instead. Replace the sample dimensions with your level's actual size, and apply again after zoom changes.

## Pan a map editor

Instead of following a player, use arrow-key direction in `update`. Import `valthorne.Keyboard`:

```java
float dx = (Keyboard.isKeyDown(Keyboard.RIGHT) ? 1f : 0f) - (Keyboard.isKeyDown(Keyboard.LEFT) ? 1f : 0f);
float dy = (Keyboard.isKeyDown(Keyboard.UP) ? 1f : 0f) - (Keyboard.isKeyDown(Keyboard.DOWN) ? 1f : 0f);
if (dx != 0f && dy != 0f) {
    dx *= 0.70710677f;
    dy *= 0.70710677f;
}
float distance = 120f * delta / camera.getZoom();
Vector2f center = camera.getCenter();
camera.setCenter(center.x + dx * distance, center.y + dy * distance);
```

Dividing by zoom keeps perceived panning speed comparable at different scales. Do not also run the follow-player statement, which would overwrite free-camera panning.

## Pick a world position

Use [Viewport](Viewport)'s mouse-to-world snippet after refreshing physical layout. The result includes this camera's center/zoom. Copy `point.x`/`point.y` to your target fields inside the non-null branch.

Mouse input starts with a cached position; move the pointer into the window before testing the first click in this release ([#12](https://github.com/tehnewb/Valthorne/issues/12)). Generic viewport picking assumes a centered Y-up camera and is wrong for UI/custom projections ([#20](https://github.com/tehnewb/Valthorne/issues/20)).

## Draw a stationary HUD

For a full-window top-left HUD, import `UIOrthographicCamera` and add reusable fields:

```java
private final UIOrthographicCamera hudCamera = new UIOrthographicCamera(); // Top-left HUD coordinates.
private final float[] savedProjection = new float[16]; // Shared projection restored after the HUD.
private final float[] hudProjection = new float[16]; // Reused HUD projection values.
```

After finishing and unbinding the world pass in `render`, statically import `glViewport` from `org.lwjgl.opengl.GL11` and use:

```java
if (logo == null || Window.getWidth() <= 0 || Window.getHeight() <= 0) return;
glViewport(0, 0, pixelWidth, pixelHeight);
hudCamera.rebuild(Window.getWidth(), Window.getHeight());
hudCamera.getProjection()
        .get(hudProjection);
Window.copyProjectionMatrix(savedProjection);
try {
    Window.setProjectionMatrix(hudProjection);
    batch.begin();
    try {
        batch.draw(logo, 20f, 20f, 80f, 40f);
    } finally {
        batch.end();
    }
} finally {
    Window.setProjectionMatrix(savedProjection);
}
```

This reuses [Assets](Assets)'s ready `logo`/`batch` and [Viewport](Viewport)'s current physical `pixelWidth`/`pixelHeight`. The full-frame native viewport keeps the HUD correct on high-DPI displays. The HUD's logical origin is top-left; the world camera's origin convention is Y-up.

For a fixed-world-height view without letterboxing, rebuild a world camera using `worldHeight = 100f` and `worldWidth = worldHeight * Window.getWidth() / Window.getHeight()`, then apply its projection as below. Guard positive window dimensions first.

## Advanced: HUD hit-testing and custom renderers

For the default full-window HUD at origin `(0, 0)` and zoom 1, convert a cached mouse position to HUD coordinates with:

```java
float uiX = Mouse.getX();
float uiY = Window.getHeight() - Mouse.getY();
```

Import `valthorne.Mouse`. If the UI camera moves/zooms, use `origin.x + mouseX / zoom` and `origin.y + (windowHeight - mouseY) / zoom`. Validate window size/pointer bounds before hit-testing. Do not use generic viewport picking or camera-unaware scissoring for this UI projection ([#20](https://github.com/tehnewb/Valthorne/issues/20), [#21](https://github.com/tehnewb/Valthorne/issues/21)).

For a renderer without a viewport, add a reusable `float[16] matrixValues` field and apply the camera before drawing:

```java
camera.rebuild(320f, 180f);
camera.getProjection()
        .get(matrixValues);
Window.setProjectionMatrix(matrixValues);
```

The camera dimensions must match the view's intended coordinates. With an attached viewport, let its bind apply the projection instead; it will rebuild from its own world dimensions.

## Advanced: zoom around the pointer

For a free-camera editor, after converting input to valid framebuffer `screenX`/`screenY`, use:

```java
Vector2f point = viewport.screenToWorld(screenX, screenY);
if (point == null) return;
float beforeX = point.x;
float beforeY = point.y;
camera.setZoom(Math.max(0.5f, Math.min(4f, camera.getZoom() * factor)));
point = viewport.screenToWorld(screenX, screenY);
Vector2f center = camera.getCenter();
camera.setCenter(center.x + beforeX - point.x, center.y + beforeY - point.y);
```

Supply a finite positive zoom `factor`, and use a positive, refreshed viewport rectangle. Saving both coordinates before the second conversion matters because the returned vector is reused. The center adjustment keeps the same world point under the pointer. Keep this separate from exact following, which would overwrite it.

[Camera package](https://github.com/tehnewb/Valthorne/tree/main/src/main/java/valthorne/camera) · [Viewport package](https://github.com/tehnewb/Valthorne/tree/main/src/main/java/valthorne/viewport)

[← Assets](Assets) · [Viewport →](Viewport)

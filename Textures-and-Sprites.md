[← Tick](Tick) · [Particles →](Particles)

A **texture** holds an image on the GPU. A **sprite** gives that image a position, size, rotation, and tint. A **texture batch** draws many images together. Start with these three; add a **texture region** when you need part of an image, such as one frame from a sprite sheet.

These examples use Valthorne **1.6.1.0** and the `MyGame` skeleton from [Getting Started](Getting-Started#3-create-the-application). Each snippet says where it belongs. Complete the first recipe before trying the optional changes below.

## Draw your first sprite

Put a PNG at `assets/player.png` in your game project's root folder. This is a filesystem path, relative to the directory where you launch the game. Loading files packaged inside your application uses the separate [Assets](Assets) workflow.

Add these imports to `MyGame.java`:

```java
import valthorne.graphics.Sprite;
import valthorne.graphics.texture.Texture;
import valthorne.graphics.texture.TextureBatch;
```

Add these fields at the top of `MyGame`, before its methods:

```java
private Texture playerTexture; // Image owned by this application.
private Sprite player; // Positioned image borrowing playerTexture.
private TextureBatch batch; // Drawing resources owned by this application.
```

Put this in `init()`:

```java
playerTexture = new Texture("assets/player.png");
player = new Sprite(playerTexture);
player.setPosition(100f, 80f);
player.setSize(64f, 64f);
batch = new TextureBatch(1000);
```

Texture creation uploads the decoded image to the GPU, so do it after the window's OpenGL context exists, inside `init()`. The sprite borrows the texture; it does not create another GPU image. Its size is in drawing units and can differ from the PNG's pixel dimensions.

The batch capacity is the number of sprites it can queue before flushing. A full batch flushes automatically, so `1000` is not a limit on how many sprites your game can draw. Create the batch once and reuse it.

Replace the body of `render()` with:

```java
Window.clear(Color.NAVY);
batch.begin();
player.draw(batch);
batch.end();
```

Keep the skeleton's `Window` and `Color` imports. `begin()` opens the drawing session; `end()` submits the remaining queued images. Draw all your sprites between them, in the order you want them to appear. Later images can cover earlier ones.

With the skeleton's default projection, `(0, 0)` is the bottom-left of the window and Y increases upward. [Camera](Camera) explains moving the view; [Viewport](Viewport) explains fitting a logical game area into the window. Apply their projection and viewport before drawing the batch.

Put this in `dispose()`:

```java
player.dispose();
batch.dispose();
playerTexture.dispose();
```

Dispose your resources while the OpenGL context still exists. The application callback supplies that lifetime. The sprite releases its own references; this borrowing constructor leaves texture disposal to your application. Releasing the batch does not release the textures you draw with it.

## Load textures without blocking the render loop

The [Assets finished-texture example](Assets#load-a-finished-texture-directly) shows worker decoding followed by upload on the active render thread, with availability notes, readiness checks, and failure handling. When Assets owns the texture, your sprite borrows it: after consumers stop drawing, unload its key on the graphics owner thread instead of calling `playerTexture.dispose()`.

## Draw an image without a sprite

When you only need an image at a rectangle, replace `player.draw(batch)` inside the existing drawing session with:

```java
batch.draw(playerTexture, 100f, 80f, 64f, 64f);
```

The arguments are texture, X, Y, width, and height. A sprite is useful when you want to keep those properties and change them over time. Reuse either approach instead of creating textures or sprites every frame.

## Move, rotate, tint, and hide

To move the sprite right at 120 drawing units per second, put this in `update(float delta)`:

```java
player.setPosition(player.getX() + 120f * delta, player.getY());
```

`delta` is elapsed time in seconds. Multiplying by it makes movement follow elapsed time instead of the number of frames.

To enlarge and rotate the sprite, add this after `player.setSize(...)` in `init()`:

```java
player.setScale(1.5f, 1.5f);
player.setRotationOriginCenter();
player.setRotation(30f);
```

Scale multiplies the stored width and height. Set the rotation origin after changing size or scale, so it matches the displayed center. Rotation is in degrees; positive angles turn clockwise with the default Y-up projection. Changing rotation later does not require recalculating the center.

To tint the image and make it partly transparent, add this in `init()`:

```java
player.setColor(new Color(1f, 0.5f, 0.5f, 0.8f));
```

Color components range from zero to one. The tint multiplies the image's channels; the alpha component controls opacity. `setColor` retains the supplied `Color`, so use a dedicated color when you plan to edit it. Avoid allocating a new color every frame.

To face the other direction or hide the sprite, use these calls in the game logic that needs them:

```java
player.setFlipX(true);
player.setVisible(false);
```

Pass `false` to undo the flip, and `true` to show it again. Keep using `player.draw(batch)` so the sprite's visibility is respected. Calling `batch.draw(player)` directly does not check its visibility in 1.6.1.0.

![A sprite before changes, then scaled and rotated, tinted, and horizontally flipped.](https://raw.githubusercontent.com/wiki/tehnewb/Valthorne/images/sprite-comparison.png)

Illustrative output using this [sample player image](https://raw.githubusercontent.com/wiki/tehnewb/Valthorne/images/example-player.png). The panels apply the changes above in order: 64 × 64 size, 1.5 scale with 30-degree rotation, the RGBA tint, then horizontal flipping. Captures are cropped around the sprite; its pixels are not enlarged.

## Use a sprite sheet

A `TextureRegion` describes a rectangle inside an existing texture. It shares that texture and needs no separate GPU upload or disposal.

For example, replace `assets/player.png` with a **64 × 32** sheet containing two **32 × 32** frames side by side. Add these imports:

```java
import valthorne.graphics.texture.TextureRegion;
import valthorne.graphics.texture.TextureUtility;
```

Add this field next to the other fields:

```java
private TextureRegion[][] frames; // Frame views sharing playerTexture.
```

In `init()`, replace `player = new Sprite(playerTexture);` with:

```java
frames = TextureUtility.split(playerTexture, 1, 2);
player = new Sprite(frames[0][0]);
```

The split arguments are **rows, columns**. Access a frame with `frames[row][column]`; row zero is the top row, and column zero is the left column with the default image loading settings. Use a sheet whose dimensions divide evenly by those counts. Split once during initialization, then reuse its regions.

When your game needs the second frame, call:

```java
player.setRegion(frames[0][1]);
```

Changing the region changes the image, but keeps the sprite's position, size, scale, rotation, and tint. It does not automatically resize the sprite. Continue using the first recipe's rendering and cleanup.

Regions are mutable shared views. Prefer switching between prebuilt regions rather than changing a region that several sprites use. Keep the original texture alive until every sprite using it has finished drawing.

### Select a rectangle manually

For an irregular sheet, you can construct a region instead of splitting. As an alternative to the sheet initialization above, select its top-left 32 × 32 frame:

```java
TextureRegion firstFrame = new TextureRegion(playerTexture, 0f, playerTexture.getHeight() - 32f, 32f, 32f);
player = new Sprite(firstFrame);
```

The region arguments are texture, X, Y, width, and height in **image pixels**, not drawing units. Default image loading flips the pixel rows for OpenGL, so region Y is measured from the bottom of the loaded texture. If your image editor gives a top-origin Y coordinate, convert it with `textureHeight - topY - regionHeight`. The formula above selects the top row. Keep the rectangle inside the image with positive dimensions.

`TextureUtility.split` already performs that top-to-bottom row conversion. If you explicitly load pixels with `flipVertically = false`, their orientation changes; the default convention described here no longer applies.

## Choose sharp or smooth scaling

Add this import:

```java
import valthorne.graphics.texture.TextureFilter;
```

For smooth scaling, put this immediately after creating `playerTexture` in `init()`:

```java
playerTexture.setFilter(TextureFilter.LINEAR);
```

The default is `NEAREST`, which preserves hard pixel edges. Integer scaling and aligned positions also help keep pixel art sharp. `LINEAR` blends neighboring pixels, which suits many non-pixel-art images. It can blend adjacent sprite-sheet frames near their edges; leave padding around frames when preparing such a sheet.

For images often drawn much smaller than their source, an alternative is:

```java
playerTexture.setFilter(TextureFilter.LINEAR_MIPMAP_LINEAR);
```

This creates smaller mipmap levels and uses them for minification. It costs additional texture memory. Change filtering during setup, outside an active batch. The setting belongs to the texture, so every region and sprite sharing it uses the same filter.

Textures default to clamping at their edges. Valthorne 1.6.1.0 has no high-level wrap setter or pixel-update method on `Texture`. Repeating UVs and updating GPU pixels require native OpenGL calls and explicit state management; they are unnecessary for ordinary sprites. Editing `TextureData.buffer()` alone does not update the GPU image. Finish any active batch before changing GPU image contents, and regenerate mipmaps after a native pixel update if that texture uses them.

## Know which object owns the image

The first recipe deliberately keeps one texture owner. These construction choices have different cleanup responsibilities:

| Construction | Ownership and cleanup |
| --- | --- |
| `new Texture(path)` or `new Texture(encodedBytes)` | Owns the uploaded GPU texture and decoded pixel data. Dispose the texture. |
| `new Texture(textureData)` | Owns the GPU texture and borrows the caller's pixel data. Dispose the texture, then release the pixel data through its owner when no longer needed. |
| `new Sprite(texture)` or `new Sprite(region)` | Borrows the texture. Dispose the sprite, then dispose the texture through its owner. |
| `new Sprite(path)` or `new Sprite(encodedBytes)` | Creates and owns a texture internally. Dispose the sprite. |
| `new Sprite(textureData)` | Owns its new GPU texture but borrows the caller's pixel data. Dispose the sprite, then release that data through its owner. |

`TextureData` is decoded CPU-side RGBA pixel data. Loading it does not create a GPU texture; converting it to a `Texture` does. The [Assets](Assets) page shows background decoding and uploading on the render thread, along with cache ownership. Follow that workflow when images need to be packaged, shared, or loaded asynchronously.

In 1.6.1.0, avoid replacing an internally owning sprite's region with one from another texture ([issue #40](https://github.com/tehnewb/Valthorne/issues/40)). Its ownership flag stays attached to the sprite, so disposal can delete the replacement texture while leaving the original allocated. Use the borrowing constructors shown here when switching regions or sharing images.

For many separate images, `TextureAtlas` can pack them into one texture, and `TexturePacker` supports manually placed copies. In 1.6.1.0, their generated pixel data has an unresolved [allocation and disposal ownership problem](https://github.com/tehnewb/Valthorne/issues/39), so this guide uses existing image files instead. Framebuffers, custom shaders, and animation timing are separate topics.

Also, `TextureData.dispose()` frees loaded native pixels but retains bookkeeping entries for their buffers ([issue #37](https://github.com/tehnewb/Valthorne/issues/37)). Continue disposing owned resources normally, and reuse loaded images rather than repeatedly loading them in the frame loop.

## If nothing appears

- Check the filesystem path and launch directory. A missing or invalid image fails during loading.
- Create textures and batches in `init()`, and draw between `begin()` and `end()`.
- Check the sprite's position, positive size, visibility, and alpha. Make sure its texture is still alive.
- Draw after applying the intended camera projection and viewport, then clear before drawing.
- Keep loading, splitting, and resource creation out of the frame loop; reuse your initialized objects.

[Texture package](https://github.com/tehnewb/Valthorne/tree/main/src/main/java/valthorne/graphics/texture) · [Sprite source](https://github.com/tehnewb/Valthorne/blob/main/src/main/java/valthorne/graphics/Sprite.java)

[← Tick](Tick) · [Particles →](Particles)

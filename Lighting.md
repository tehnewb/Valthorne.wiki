[← bgfx](BGFX) · [Introduction →](Home)

`Lighting2D` lights scene colors with point lights and 2D occluder shadows. Draw your world between `beginScene()` and `endScene()`, then draw unlit UI afterward.

The canonical checkout version is **1.0.0.3**. These examples were compiled and rendered against the available Maven Central **1.0.0.0** artifact; the thirteen lighting source files match that release. The four-part 1.0.0.3 artifact was unavailable when checked. Extend `MyGame` from [Getting Started](Getting-Started#3-create-the-application).

## Light a room and cast a wall shadow

Download [the original example assets](https://raw.githubusercontent.com/wiki/tehnewb/Valthorne/examples/lighting-examples.zip) and extract the `assets` folder into your game's launch directory. The 512 × 320 room image includes the visible wall. An occluder describes where that wall blocks light; it does not draw the wall for you.

Add imports:

```java
import valthorne.graphics.lighting2d.Lighting2D;
import valthorne.graphics.lighting2d.PointLight2D;
import valthorne.graphics.lighting2d.Occluder2D;
import valthorne.graphics.texture.Texture;
import valthorne.graphics.texture.TextureBatch;
import valthorne.graphics.Sprite;
import valthorne.graphics.lighting2d.SpriteGroundShadow2D;
import valthorne.graphics.lighting2d.GroundShadowRenderer2D;
import valthorne.graphics.lighting2d.SpriteVolumeRenderer2D;
import valthorne.graphics.lighting2d.SpriteOccluder2D;
import java.util.List;
```

Keep the skeleton's `Window` and `Color` imports. Add fields above its methods:

```java
private Texture room; // Owns the example room texture.
private TextureBatch batch; // Owns scene drawing resources.
private Lighting2D lighting; // Owns scene capture, light map, and shadow resources.
private PointLight2D lamp; // Reused warm point light borrowed by lighting.
private Occluder2D wall; // Reused wall boundary borrowed by lighting.
```

Put this in `init()`:

```java
room = new Texture("assets/lighting/room.png");
batch = new TextureBatch(100);
lighting = new Lighting2D(8, 512);
lighting.setAmbient(new Color(0.06f, 0.08f, 0.12f, 1f));
lamp = new PointLight2D()
        .setPosition(160f, 160f)
        .setRadius(240f)
        .setColor(new Color(1f, 0.7f, 0.35f, 1f))
        .setIntensity(2f)
        .setSourceRadius(6f);
wall = Occluder2D.rectangle(248f, 80f, 32f, 160f);
lighting.addLight(lamp);
lighting.addOccluder(wall);
```

The renderer allows eight registered lights and uses 512 angular samples per shadow. The lamp radius and wall bounds are world units; intensity controls light energy. The light uses the color's RGB channels; color alpha does not control its brightness. Ambient light keeps shadowed areas visible. Source radius controls shadow softness, separately from the radius of illumination.

Replace `render()` with:

```java
Window.clear(Color.NAVY);
lighting.beginScene(0f, 0f, Window.getWidth(), Window.getHeight(), Window.getWidth(), Window.getHeight());
try {
    batch.begin();
    batch.draw(room, 0f, 0f, 512f, 320f);
    batch.end();
    lighting.endScene();
} finally {
    lighting.cancelScene();
}
```

`beginScene()` receives the lower world corner, world width/height, then capture width/height in pixels. This recipe uses the default Window projection with one world unit per window unit. Use a 512 × 320 window to reproduce the preview. With a camera, pass the same world rectangle shown by that camera and the intended pixel resolution; the lighting bounds do not automatically change your scene's projection.

Finish batches before beginning or ending capture. `cancelScene()` restores capture state if drawing fails and does nothing after a successful `endScene()`. It does not close a still-open texture batch; handle that separately if your drawing code can fail inside one. Draw HUD/text after the `finally` block to keep it unlit.

![Actual warm light and wall shadow](https://raw.githubusercontent.com/wiki/tehnewb/Valthorne/images/lighting-room.png)

Put this in `dispose()`:

```java
lighting.close();
batch.dispose();
room.dispose();
```

Create and close GPU resources on the original graphics thread with its context current. Lights and ordinary occluders are borrowed Java objects and need no disposal. No per-frame lighting update call is required; changing a light or occluder through its setters updates the next composition.

## Add a cool fill light

Add a field:

```java
private PointLight2D fill; // Reused blue fill light borrowed by lighting.
```

After the original setup in `init()`:

```java
fill = new PointLight2D()
        .setPosition(400f, 210f)
        .setRadius(180f)
        .setColor(new Color(0.3f, 0.55f, 1f, 1f))
        .setIntensity(1.5f);
lighting.addLight(fill);
```

Keep the same render body. Both lights contribute, and the fill illuminates the other side of the wall.

![Actual warm and cool lights](https://raw.githubusercontent.com/wiki/tehnewb/Valthorne/images/lighting-two-lights.png)

## Turn the lamp into a spotlight

Run this once after creating `lamp`, or when the player changes aim:

```java
lamp.setCone(0f, 0.25f, 0.55f);
```

Direction and cone angles are **radians**. Zero points along positive X. The inner and outer values are **half angles**, so this example has a 0.5-radian fully bright cone and a 1.1-radian outer cone. Restore omnidirectional light with both angles equal to `(float) Math.PI`.

To move the lamp from game logic:

```java
lamp.setPosition(180f, 180f);
```

To disable it without removing its registration:

```java
lamp.setEnabled(false);
```

## Choose softness and quality

After initialization:

```java
lamp.setSourceRadius(12f);
lighting.setResolutionScale(1f);
lighting.setExposure(1.1f);
```

The default light-map scale is 0.5. Full scale provides more light-map pixels at greater rendering/storage cost. Exposure changes the final lit composition; it is not a replacement for a light's intensity. Reuse settings until they need to change. Unchanged lighting can reuse its cached light map while the scene is still drawn and composited each frame.

Do not use `BgfxShapeRenderer` inside this capture: its current integration only draws to the window framebuffer, while `Lighting2D` captures into an off-screen framebuffer. Use your supported texture/OpenGL scene renderer during capture.

## Give an upright sprite a ground shadow

The asset bundle includes an original transparent tree sprite. Add fields:

```java
private Sprite tree; // Owns its texture because it is created from a file path.
private SpriteGroundShadow2D treeCard; // Borrows the tree and describes its upright height.
private List<SpriteGroundShadow2D> shadowCards; // Reused ordered ground-shadow cards.
private GroundShadowRenderer2D groundShadows; // Owns the artistic ground-shadow pass.
```

After the main setup in `init()`:

```java
tree = new Sprite("assets/lighting/tree.png");
tree.setPosition(150f, 70f);
treeCard = new SpriteGroundShadow2D(tree)
        .setHeight(56f)
        .setMaxLength(110f)
        .setOpacity(0.5f)
        .setFrameAnchors(0.5f, 0f, 1f);
shadowCards = List.of(treeCard);
groundShadows = new GroundShadowRenderer2D();
lamp.setElevation(100f);
```

Inside the existing open texture batch, **after drawing the room and before `batch.end()`**, add:

```java
groundShadows.draw(batch, lamp, shadowCards);
tree.draw(batch);
```

This draws a finite alpha-textured ground shadow, then the upright tree. It is an artistic overlay from one dominant elevated light, rather than independent physical visibility for every light. Do not stack one black overlay per light.

The anchors are normalized frame coordinates measured bottom-up: the foot is centered at the bottom, and the artwork top is at the top. These fit this deliberately authored tree. For padded animation sheets, use the actual fixed foot and artwork-top positions rather than assuming the image's outer edges.

Add this to `dispose()` before closing the main lighting resources:

```java
groundShadows.close();
tree.dispose();
```

The card and its list borrow the sprite and need no disposal.

The sprite previews use the main lamp settings plus the blue fill light and the elevation set above. Optional spotlight, movement, and quality changes are reset for these captures.

![Actual upright sprite and ground-shadow pass](https://raw.githubusercontent.com/wiki/tehnewb/Valthorne/images/lighting-tree-shadow.png)

This capture uses the original lamp settings plus the blue fill from the earlier recipe; the lamp's elevation is 100 as set above.

## Shade the sprite as a rounded card

As an alternative to the ordinary `tree.draw(batch)` line, add a field:

```java
private SpriteVolumeRenderer2D spriteShading; // Owns the optional stylized sprite-shading pass.
```

Create it in `init()` after the tree-card setup:

```java
spriteShading = new SpriteVolumeRenderer2D();
```

Replace just `tree.draw(batch)` inside the open scene batch with:

```java
spriteShading.draw(batch, treeCard, lamp, null, 1f);
```

This treats the sprite as an authored rounded billboard; it does not generate a real 3D mesh or reconstruct normals. The fourth argument is an optional array of fill lights; `null` uses only the dominant lamp. The final `1f` is full opacity. Add this to `dispose()`:

```java
spriteShading.close();
```

![Actual stylized sprite-shading pass with ground shadow](https://raw.githubusercontent.com/wiki/tehnewb/Valthorne/images/lighting-tree-volume.png)

## Use a sprite silhouette as a planar blocker

For a separate **top-down planar** sprite, `SpriteOccluder2D` can derive its alpha silhouette. It is different from an upright ground-shadow card. To try that mechanism with the example tree, add a field:

```java
private SpriteOccluder2D treeSilhouette; // Borrows the sprite and caches alpha-frame geometry.
```

In `init()`, after creating `tree`:

```java
treeSilhouette = new SpriteOccluder2D(tree);
lighting.addOccluder(treeSilhouette);
```

The sprite must retain readable CPU texture pixels. Use sprite setters for frame, position, scale, and rotation changes so cached geometry tracks them. This registration blocks planar point-light rays; it does not turn the upright tree into a physically correct 3D caster. Choose this or the ground-card approach based on the scene you're representing.

When removing it:

```java
lighting.removeOccluder(treeSilhouette);
```

The silhouette object has no GPU resource to close. Remove it before disposing a sprite that will no longer participate in the scene.

## Limit which objects block a light

Run this once after the wall and lamp are created:

```java
wall.setCategory(1);
lamp.setOcclusionMask(1);
```

Categories and masks are bit fields. A light accepts an occluder when they share at least one bit. This lamp accepts category 1; an object assigned only category 2 would not block it. New lights accept all categories by default.

These examples were rendered on Windows. See the [lighting source package](https://github.com/tehnewb/Valthorne/tree/main/src/main/java/valthorne/graphics/lighting2d) for the underlying APIs.

---

[← bgfx](BGFX) · [Introduction →](Home)

[← Particles](Particles) · [Introduction →](Home)

A shader changes how geometry and images appear when drawn. Start with a built-in sprite effect; write GLSL only when you need a different result. These examples use **Valthorne 1.0.0.0** and extend `MyGame` from [Getting Started](Getting-Started#3-create-the-application).

Shaders need an active OpenGL context. Create them in `init()`, reuse them during rendering, and dispose them in the application's `dispose()` callback. A shader does not own the textures or sprites drawn through it.

## Flash a sprite

Put a PNG at `assets/player.png`, relative to your game's launch directory. Add these imports to `MyGame.java`:

```java
import valthorne.graphics.Sprite;
import valthorne.graphics.shader.FlashShader;
import valthorne.graphics.texture.Texture;
```

Add these fields before the methods:

```java
private Texture playerTexture; // Application-owned image.
private Sprite player; // Sprite borrowing playerTexture.
private FlashShader flash; // Application-owned flash program.
private float effectTime; // Elapsed effect time in seconds.
```

Put this in `init()`:

```java
playerTexture = new Texture("assets/player.png");
player = new Sprite(playerTexture);
player.setPosition(100f, 80f);
player.setSize(64f, 64f);
flash = new FlashShader();
```

Put this in `update(float delta)`:

```java
effectTime += delta;
```

Replace the body of `render()` with:

```java
Window.clear(Color.NAVY);
flash.apply(effectTime, 0.5f, 1f, 0f, 0f, 1f);
try {
    player.draw();
} finally {
    flash.unbind();
}
```

Keep the skeleton's `Window` and `Color` imports. `apply` binds the shader and sets its uniforms; **it does not draw the sprite**. `player.draw()` uses the currently bound shader. Unbinding ends the effect so later immediate draws use normal rendering. It sets the active program to zero; it does not restore an earlier custom shader.

This effect starts red, fades toward the image's normal color, and repeats every half-second. The arguments are elapsed seconds, cycle duration, and RGBA flash color. Use a positive finite duration. The flash changes RGB and preserves the image's alpha, so its final color-alpha argument does not make the sprite translucent.

For a hit effect that runs only once, reset `effectTime` when the hit occurs and apply the effect only while the timer is below its duration; otherwise call `player.draw()` normally. The shader itself does not track a hit or automatically stop repeating.

Put this in `dispose()`:

```java
flash.dispose();
player.dispose();
playerTexture.dispose();
```

The borrowing sprite leaves texture disposal to your application. See [Textures and Sprites](Textures-and-Sprites) for regions, transforms, and image ownership. Apply your [Camera](Camera) projection and [Viewport](Viewport) before drawing.

![Native-rendered original, full-red flash, custom grayscale, and radius-two blur](https://raw.githubusercontent.com/wiki/tehnewb/Valthorne/images/shader-comparison.png)

Actual output from the examples: the same [padded RGB image](https://raw.githubusercontent.com/wiki/tehnewb/Valthorne/images/example-shader.png) at 128 × 128 drawing units, with flash time zero, grayscale mix one, and blur radius two source pixels. Only the labels were added after framebuffer capture.

## Use another built-in effect

Some effect helpers draw for you. For example, add `import valthorne.graphics.shader.BlurShader;` and this field:

```java
private BlurShader blur; // Application-owned blur effect.
```

Create it in `init()`:

```java
blur = new BlurShader();
```

As an alternative to the flash section of `render()`, use:

```java
blur.apply(player, 2f);
```

This binds the blur, draws the sprite, and unbinds the program. Do not add another `player.draw()` unless you want a second normal draw. The radius is measured in source texture pixels. Dispose the effect in `dispose()`:

```java
blur.dispose();
```

Other built-ins follow these two drawing patterns:

| Effect | Use |
| --- | --- |
| `OutlineShader`, `GlowShader` | Their `apply(sprite, ...)` helpers configure, draw, and unbind. Use transparent image space for an outline or glow; the effect remains inside the sprite's quad. |
| `ReflectionShader` | Its `apply(sprite, ...)` helper configures, draws below the sprite, restores its bounds, and unbinds a reflected/rippled image. Use a dedicated full texture in this release; reflecting an atlas region can sample another row. |
| `WaterShader` | Its `apply(sprite, ...)` sets distortion uniforms and binds; follow it with `sprite.draw()` and `unbind()`. |
| `BurnShader` | Its parameterized `bind(...)` sets the effect; follow it with `sprite.draw()` and `unbind()`. |

Do not put these immediate draws inside an open `TextureBatch`. Finish `batch.end()` first. Built-in sprite effects use the **textured-quad** vertex layout; a texture batch uses a different instanced layout. Passing a `FlashShader` or `BlurShader` directly to `batch.setShader` does not make it a compatible batch effect.

Blur, outline, glow, and distortion sample neighboring image pixels. Sprite-sheet neighbors can bleed into the effect unless you prepare suitable padding; a dedicated image is easiest for a first effect.

## Try a specific sprite effect

These optional alternatives reuse the first recipe's `player`. Add their imports:

```java
import valthorne.graphics.shader.OutlineShader;
import valthorne.graphics.shader.GlowShader;
import valthorne.graphics.shader.WaterShader;
import valthorne.graphics.shader.BurnShader;
import valthorne.graphics.shader.ReflectionShader;
```

Add fields for the effects you choose:

```java
private OutlineShader outline; // Selection-edge effect owned by this application.
private GlowShader glow; // Highlight effect owned by this application.
private WaterShader water; // Ripple effect owned by this application.
private BurnShader burn; // Dissolve effect owned by this application.
private ReflectionShader reflection; // Reflection effect owned by this application.
```

Create the chosen effects in `init()`; this block shows all five alternatives:

```java
outline = new OutlineShader();
glow = new GlowShader();
water = new WaterShader();
burn = new BurnShader();
reflection = new ReflectionShader();
```

Replace the first recipe's flash draw section with **one** of the following blocks. Keep clearing the frame before the effect and use immediate drawing outside batch sessions.

For a selected character's yellow outline:

```java
outline.apply(player, 2f, 1f, 1f, 0f, 1f);
```

The thickness is two source texture pixels; the remaining arguments are outline RGBA. Leave transparent padding around the image, since the shader cannot draw outside the quad.

For a highlighted item's orange glow:

```java
glow.apply(player, 3f, 0.8f, 1f, 0.5f, 0f, 1f);
```

The first two values are glow radius in source pixels and intensity; the remainder is glow RGBA. Glow also needs transparent space around the image.

For an animated watery distortion:

```java
water.apply(player, effectTime, 2f, 12f, 2f);
try {
    player.draw();
} finally {
    water.unbind();
}
```

The values after time control displacement amplitude in source pixels, ripple frequency, and animation speed. This `apply` binds/configures without drawing, so the explicit draw is required.

For a dissolving image with an orange burn edge:

```java
burn.bind(effectTime, 0.5f, 1f, 0.3f, 0f, 1f);
try {
    player.draw();
} finally {
    burn.unbind();
}
```

The threshold controls how much of the noise-selected image is removed; the remaining values color the edge. Start with a threshold between zero and one, then vary it in your game logic. Time animates the noise, not the threshold itself.

For a reflected copy below an image, draw the normal sprite first:

```java
player.draw();
reflection.apply(player, effectTime, 0.5f, 0.7f, 0.7f, 0.8f, 1f, 1f, 12f, 2f);
```

After time, the arguments are reflected-height fraction, alpha, RGB tint, ripple amplitude in source pixels, frequency, and speed. This draws the reflection and restores the sprite's original position and size. Use a dedicated full texture: the current implementation reflects global texture coordinates, so a selected atlas region can sample a different row ([issue #44](https://github.com/tehnewb/Valthorne/issues/44)).

Dispose every effect you created in `dispose()`, before releasing the sprite and texture:

```java
outline.dispose();
glow.dispose();
water.dispose();
burn.dispose();
reflection.dispose();
```

If you used only one effect, keep only its field, initialization, draw, and cleanup statements from these alternatives.

## Write a small custom sprite shader

`TexturedQuadShader` supplies the vertex stage that `Sprite.draw()` expects. You can replace just its fragment stage, which calculates the output color for each drawn pixel.

Create `src/main/resources/valthorne/shaders/custom/desaturate.frag` in your game project:

```glsl
#version 330 core
uniform sampler2D u_texture;
uniform float u_mix;
in vec2 v_uv;
in vec4 v_color;
out vec4 fragColor;

void main() {
    vec4 base = texture(u_texture, v_uv) * v_color;
    float gray = dot(base.rgb, vec3(0.299, 0.587, 0.114));
    fragColor = vec4(mix(base.rgb, vec3(gray), u_mix), base.a);
}
```

`u_texture` is the image sampler. `v_uv` locates the image pixel, and `v_color` carries the sprite's tint. The luminance weights turn RGB into a gray value; `u_mix` chooses how much grayscale to apply. Keep the original alpha so transparent pixels remain transparent.

Add these imports:

```java
import valthorne.graphics.shader.ShaderSources;
import valthorne.graphics.shader.TexturedQuadShader;
```

Add this field:

```java
private TexturedQuadShader grayscale; // Application-owned custom sprite program.
```

Create it in `init()`:

```java
grayscale = new TexturedQuadShader(ShaderSources.load("custom/desaturate.frag"));
```

`ShaderSources.load` reads classpath resources under `valthorne/shaders/`, so the filename above matches that prefix. Creating the shader compiles and links GLSL immediately; a missing resource or compile failure reports an exception. Include `src/main/resources` in your application's build.

Replace the flash section of `render()` with:

```java
grayscale.bind();
try {
    grayscale.setUniform1f("u_mix", 1f);
    player.draw();
} finally {
    grayscale.unbind();
}
```

Use zero for the original colors and one for complete grayscale. The immediate sprite renderer supplies its projection and texture sampler, so this fragment-only example needs only the new uniform. Bind the correct shader **before** setting uniforms; setters write to the currently active OpenGL program and do not bind their receiver automatically.

Dispose it in `dispose()`:

```java
grayscale.dispose();
```

## Use a compatible custom batch shader

Use this separate recipe when many sprites need the same custom effect. It reuses the `playerTexture` and `player` setup above, but replaces the immediate effect draw with a batch draw.

Create `src/main/resources/valthorne/shaders/custom/batch-desaturate.glsl`:

```glsl
uniform float u_mix;
out vec4 fragColor;

void main() {
    if (batchClipped()) discard;
    vec4 base = sampleBatchTexture(v_uv) * v_col;
    float gray = dot(base.rgb, vec3(0.299, 0.587, 0.114));
    fragColor = vec4(mix(base.rgb, vec3(gray), u_mix), base.a);
}
```

This is a fragment **body**, without another `#version`. The contract helper prepends the version, varyings, sampler declarations, texture selection, and clipping functions. Keeping `batchClipped()` and `sampleBatchTexture(...)` preserves clipping and the batch's routing among multiple images.

Add these imports:

```java
import valthorne.graphics.shader.Shader;
import valthorne.graphics.texture.TextureBatch;
import valthorne.graphics.texture.TextureBatchContract;
```

Add these fields:

```java
private TextureBatch batch; // Application-owned instanced renderer.
private Shader batchGrayscale; // Custom program borrowed by batch.
```

Put this in `init()`:

```java
batch = new TextureBatch(1000, 2);
String fragment = TextureBatchContract.buildFragmentPreamble(2) + ShaderSources.load("custom/batch-desaturate.glsl");
batchGrayscale = new Shader(TextureBatchContract.defaultVertexShader(), fragment);
TextureBatchContract.bindAttributes(batchGrayscale);
if (!batchGrayscale.reload())
    throw new IllegalStateException("Could not configure the batch shader.");
TextureBatchContract.bindSamplers(batchGrayscale, 2);
```

The two texture slots match the generated shader's two samplers. Keep those counts equal when changing this recipe. Attribute bindings take effect when linked; `reload()` relinks after the contract assigns them. This setup runs once, outside rendering.

Replace the effect draw in `render()` with:

```java
batch.setShader(batchGrayscale);
batch.begin();
try {
    batchGrayscale.setUniform1f("u_mix", 1f);
    player.draw(batch);
} finally {
    batch.end();
    batch.setShader(null);
}
```

Keep `Window.clear(Color.NAVY)` before this block. `begin()` binds the selected program and supplies projection state. `end()` submits remaining draws; `setShader(null)` selects the batch's default shader for later sessions. Changing shaders during a session flushes queued sprites first, but changing a uniform does not.

If two groups need different values of a uniform, flush **before** changing it:

```java
batch.flush();
batchGrayscale.setUniform1f("u_mix", 0f);
player.draw(batch);
```

Put that optional block inside the existing `try`, after the first draw, to draw a second group with normal colors. Uniform values are shared by a draw call; queued sprites do not capture a separate value when submitted. Usually group sprites by effect/value to avoid unnecessary flushes.

Add this cleanup in `dispose()`, before releasing sprites/textures:

```java
batch.setShader(null);
batch.dispose();
batchGrayscale.dispose();
```

The batch owns its default shader and GPU buffers. It borrows your custom shader, so you dispose that shader separately after detaching it. It also borrows the images it draws.

## Uniforms, reloads, and failure checks

Uniform types must match GLSL: use `setUniform1f` for a float, `setUniform1i` for an integer or sampler's texture-unit index, vector setters for corresponding vector sizes, and `setUniformMatrix4` for a 16-float matrix. Uniform locations are cached by name. A misspelled or optimized-out uniform is silently ignored; inspect the GLSL spelling and whether its value actually contributes to output.

Reload at a controlled point outside active rendering. For example, to rebuild the custom sprite shader from its stored source, use:

```java
boolean reloaded = grayscale.reload();
if (!reloaded)
    throw new IllegalStateException("Shader reload failed; see the compiler log.");
```

`reload()` uses the strings already stored in the shader; it does not reread files. The overload accepting new vertex/fragment strings supports changed source. A failed rebuild logs the failure, returns false, and preserves the previous program. A successful rebuild creates a new program and resets uniforms; bind it and set application uniforms again before drawing. Reapply batch sampler bindings after a batch shader reload. Program IDs and native uniform locations can change.

`ShapeShader` is a renderer for shape geometry, and `ComputeShader` dispatches GPU computations; neither is a sprite batch effect. Compute support requires a suitable OpenGL context and must be checked with `ComputeShader.isComputeSupported()` after initialization. Compute buffers, barriers, and shape APIs are separate topics.

If output looks wrong, check that the intended shader is bound, its vertex layout matches the renderer, uniforms are set after binding, and textures are still alive. Keep immediate effects outside batch sessions, preserve the intended projection/blending, and compile resources once instead of creating programs each frame.

[Shader package](https://github.com/tehnewb/Valthorne/tree/main/src/main/java/valthorne/graphics/shader)

[← Particles](Particles) · [Introduction →](Home)

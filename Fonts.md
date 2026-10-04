[← Maps](Maps) · [Animation →](Animation)

Valthorne offers two text renderers. **`Font`** bakes characters into a bitmap texture at a chosen pixel height. **`SlugFont`** stores glyph curves and evaluates their coverage while drawing. Both draw inside a `TextureBatch`; choose bitmap text for a known display size, or Slug when text needs to remain clear across changing sizes and zoom.

These examples target **1.1.0.0** and extend `MyGame` from [Getting Started](Getting-Started#3-create-the-application). Pick either first recipe, then try the optional layout examples. Loading does not supply text shaping or a complete UI layout engine.

## Example font and actual output

The [font example bundle](https://raw.githubusercontent.com/wiki/tehnewb/Valthorne/examples/fonts-example.zip) contains unmodified **ABeeZee Regular** and its SIL Open Font License. Extract its `assets/fonts` folder into your project root. The source is the [Google Fonts ABeeZee package](https://github.com/google/fonts/tree/main/ofl/abeezee); keep the supplied copyright/license when redistributing it. You can use your own supported font file instead.

![Actual bitmap and Slug rendering at normal and enlarged sizes](https://raw.githubusercontent.com/wiki/tehnewb/Valthorne/images/fonts-comparison.png)

This comparison uses the same font and text. The bitmap is baked at 32 pixels and enlarged for the second row; Slug uses corresponding em sizes without rebaking. Baselines and ascender-to-descender sizes are aligned; the two APIs do not assign the same meaning to a numeric size. Only labels were added after native framebuffer capture.

## Draw bitmap text with Font

**Release limitation:** `FontData` currently wraps a JVM-managed atlas buffer in `TextureData`, whose disposal uses STB's allocator ([issue #39](https://github.com/tehnewb/Valthorne/issues/39)). `new Font(path, size)` immediately takes that problematic disposal path. The recipe below uses explicit data and a borrowing renderer. Dispose the renderer's GPU resources, then drop the data reference; do **not** call `FontData.dispose()` on this generated atlas in 1.1.0.0. This is a version workaround, not the intended long-term ownership pattern.

Add these imports to `MyGame.java`:

```java
import valthorne.graphics.font.Font;
import valthorne.graphics.font.FontData;
import valthorne.graphics.texture.TextureBatch;
```

Add fields before the methods:

```java
private FontData bitmapData; // JVM-backed atlas and metrics retained for the font.
private Font bitmap; // Owns its GPU atlas and borrows bitmapData.
private TextureBatch bitmapBatch; // Application-owned drawing resources.
```

Put this in `init()`:

```java
bitmapData = FontData.load("assets/fonts/ABeeZee-Regular.ttf", 32, 32, 95);
bitmap = new Font(bitmapData);
bitmap.setText("Hello, Valthorne!");
bitmap.setPosition(24f, 80f);
bitmapBatch = new TextureBatch(1000);
```

The load arguments are path, baked pixel height, first character, and character count. This range includes the 95 printable ASCII characters, codes 32–126. Select a contiguous range containing your actual text; characters outside it advance using a fallback but are not replaced with a visible substitute glyph.

The path is relative to your launch directory. Data baking is CPU work, while constructing `Font` uploads its atlas and belongs on the OpenGL thread in `init()`. The reusable text assignment builds cached glyph geometry; avoid recreating the font for each label or frame.

Replace the body of `render()` with:

```java
Window.clear(Color.NAVY);
bitmapBatch.begin();
bitmap.draw(bitmapBatch);
bitmapBatch.end();
```

Keep the skeleton's `Window` and `Color` imports. The text uses the current projection and draws in the same coordinate system as sprites. Apply your [Camera](Camera) and [Viewport](Viewport) before opening the batch. A fixed HUD projection is useful when UI text should stay at the same screen position while the world moves.

Bitmap position Y refers to the first line's lower font-metric anchor, not the baseline. At scale one its baseline is `y - bitmapData.descent()`; descent is normally negative. Newlines move following lines downward. See the baseline section below when mixing renderers.

Put this in `dispose()`:

```java
bitmapBatch.dispose();
bitmap.dispose();
bitmapData = null;
```

`bitmap.dispose()` releases its GPU texture. Dropping the final data references lets the JVM-managed backing buffers become eligible for collection; this does not promise immediate reclamation. Do not separately dispose its borrowed atlas pixels through the incorrect allocator in this release.

### Change content, tint, and size

When game state changes, update the retained label:

```java
bitmap.setText("Score: 120");
bitmap.setColor(new Color(1f, 0.8f, 0.2f, 1f));
```

Text layout rebuilds when content changes; drawing reuses it afterward. Set colors during setup or state changes rather than allocating colors every frame.

To enlarge the existing bitmap text during setup:

```java
bitmap.setScale(2f, 2f);
```

The geometry doubles, but the glyph image still comes from the original 32-pixel bake. For consistently large bitmap text, bake the font at the intended size instead. `setWidth`, `setHeight`, and two-argument `setSize` overwrite measured metadata; they do not resize glyph geometry or wrap text.

For a readable HUD label over a varied background, add during setup:

```java
bitmap.setShadow(2f, -2f, new Color(0f, 0f, 0f, 0.7f));
bitmap.setOutline(1, new Color(0f, 0f, 0f, 1f));
```

Shadow and outline submit extra glyph copies, so they cost additional drawing work. Use `disableShadow()` and `disableOutline()` to remove them. `FontStyler` is an optional callback for per-glyph offsets, color, scale, or visibility; configure it once and keep its work cheap if used for animated text.

## Draw curve text with SlugFont

Slug compiles curves and uploads data textures instead of baking a bitmap atlas. This work requires an active OpenGL context. Load once and reuse the font at different sizes.

Add this import, along with `TextureBatch`:

```java
import valthorne.graphics.font.slug.SlugFont;
```

Add fields:

```java
private SlugFont slug; // Application-owned glyph curves and GPU data textures.
private TextureBatch slugBatch; // Application-owned sprite/text renderer.
```

Put this in `init()`:

```java
slug = SlugFont.load("assets/fonts/ABeeZee-Regular.ttf", 32, 95);
slug.setText("Hello, Valthorne!");
slug.setSize(32f);
slug.setPosition(24f, 80f);
slugBatch = new TextureBatch(1000);
```

The character-range arguments are first codepoint and count, matching the ASCII selection above. The one-argument loader defaults to that same printable range. Slug's size is **drawing units per em**, not bitmap pixel height. It draws relative to a **baseline** at the supplied Y coordinate.

Replace the body of `render()` with:

```java
Window.clear(Color.NAVY);
slugBatch.begin();
slug.draw(slugBatch);
slugBatch.end();
```

The batch manages its curve shader and preserves the order of mixed text/sprite draws. Do not bind a sprite effect shader to draw Slug; its text renderer uses a dedicated curve pipeline. Keep the font alive until queued text has been submitted by `end()` or `flush()`.

Put this in `dispose()`:

```java
slugBatch.dispose();
slug.dispose();
```

The batch owns its glyph rendering resources; the font owns its curve/band textures. Runs and labels borrow the font. Dispose only after all batches using it have finished, then stop drawing through that font.

### Draw another label or change size

Inside an existing batch session, draw an independent label with:

```java
slug.draw(slugBatch, "Paused", 24f, 140f, 48f, Color.WHITE);
```

This uses a 48-unit em size and the given baseline without changing retained text or position. The tint is explicit. A `null` tint selects the batch's color; it does not select the font's retained color. To change the convenience label instead, use `setText`, one-argument `setSize`, and `setColor`.

### Reuse a prepared text run

For a stable title or repeated text layout, add `import valthorne.graphics.font.slug.SlugTextRun;` and this field:

```java
private SlugTextRun title; // Reusable layout borrowing slug.
```

After loading `slug` in `init()`:

```java
title = slug.createRun("Inventory", 32f);
```

Inside the existing batch session:

```java
title.draw(slugBatch, 24f, 200f, Color.WHITE);
```

The run stores glyph placement, avoiding repeated layout work while retaining curve rendering. Use `title.rebuild(newText, size)` when its content/size changes. It has no separate GPU disposal method; keep its font alive. Use independent runs for independently retained labels.

## Measure and align text

Widths measure line advances rather than exact ink bounds. Both renderers handle explicit newlines and tabs, and return the widest line for multiline text. Their height measurements are font line boxes, not the visible pixel outline.

For bitmap text centered within a 320-unit-wide area, configure its retained label in setup:

```java
bitmap.setText("Paused");
bitmap.setPosition((320f - bitmap.getWidth()) * 0.5f, 80f);
```

For the Slug alternative:

```java
slug.setText("Paused");
slug.setPosition((320f - slug.getWidth()) * 0.5f, 80f);
```

Measure after selecting the text, scale, or size. For right alignment, subtract the measured width from the intended right edge. Multiline measurement uses the widest line; drawing all lines at one X does not center each individual line. Align lines separately if your layout needs that behavior.

### Align the baseline of both renderers

For scale-one bitmap text and Slug text sharing a baseline at Y=100:

```java
bitmap.setScale(1f, 1f);
bitmap.setPosition(24f, 100f + bitmapData.descent());
slug.setPosition(24f, 100f);
```

Equal numeric sizes are not equal typographic heights: bitmap loading uses pixel-height metrics, while Slug uses em units. For matching ascender-to-descender height, choose Slug size as `bitmapData.fontSize() / (slug.ascent() - slug.descent())` at bitmap scale one. The comparison image uses that conversion.

## Multiline text and wrapping

Add explicit line breaks when content fits a known layout:

```java
bitmap.setText("Inventory\nPotions: 3\nGold: 120");
slug.setText("Inventory\nPotions: 3\nGold: 120");
```

Each recipe can use its corresponding statement independently. Neither font class automatically wraps to a target width or provides a paragraph-alignment API. Build line breaks in your layout code, measure candidate lines, and reuse the resulting string/run when content changes. For substring measurements, their range overloads avoid allocating temporary substrings.

Tabs use fixed advances rather than a full tab-stop layout system. Missing characters still consume fallback advance, so unexpected gaps may mean your compiled range does not contain the text. Neither path provides complex-script shaping, bidirectional layout, ligatures, or full supplementary-Unicode composition; use these examples for supported simple text and validate your target language/font combination.

The default bitmap font draws baked glyph images, while Slug approximates cubic outlines and evaluates compiled curves. Neither should be assumed pixel-identical to a desktop text renderer. Choose based on your required appearance and size changes, then test the font at the intended resolution.

If text is absent, check the font path, character range, active batch, position/projection, size, alpha, and whether the font has been disposed. Keep baking/curve compilation and text rebuilding out of the frame loop when content is stable. See [Assets](Assets) for packaged font bytes and ownership; the bitmap allocator caveat still applies to generated `FontData` in this release.

## Draw several bitmap labels

For independent labels, use this inside an existing bitmap batch session:

```java
bitmap.draw(bitmapBatch, "Lives: 3", 24f, 200f, Color.WHITE);
```

This draws that string at the supplied position without changing retained text or position. It uses the font's current scale and optional styling. Use the cached `setText`/`draw(batch)` path for a stable label drawn repeatedly; use independent Font instances sharing the same `FontData` if each label needs its own retained layout. Each instance owns its GPU atlas and needs its own `dispose()`.

## Highlight a prefix with FontStyler

Configure a cheap per-glyph callback once in `init()`, after creating `bitmap`:

```java
bitmap.disableShadow();
bitmap.disableOutline();
bitmap.setStyler((style, context) -> {
    if (context.charIndex() < 5)
        style.setColor(1f, 0.8f, 0.2f, 1f);
});
```

This highlights the first five UTF-16 character positions in gold and keeps later glyphs in the normal font color. It changes appearance during drawing without rebuilding layout. The context also distinguishes drawable glyph and line indices. The same callback runs for extra shadow/outline passes, so this small color example disables those passes; otherwise a color override can recolor them too. Call `clearStyler()` when the highlight is no longer wanted.

Source packages: [bitmap fonts](https://github.com/tehnewb/Valthorne/tree/main/src/main/java/valthorne/graphics/font) and [Slug fonts](https://github.com/tehnewb/Valthorne/tree/main/src/main/java/valthorne/graphics/font/slug). These links show the current repository; this page tracks the current project version. Automatic version synchronization does not rerun the examples.

[← Maps](Maps) · [Animation →](Animation)

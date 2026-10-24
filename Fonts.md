[← Maps](Maps) · [Animation →](Animation)

Use `AdaptiveFont` for new UI and game text. One loaded font handles small labels, large headings, zooming and rotation. HarfBuzz shapes the text; the renderer selects hinted FreeType coverage for axis-aligned text up to 48 physical pixels per em and MSDF for larger or transformed text. You do not need to switch font objects when the text changes size.

These examples were checked against [source revision 53fa09a](https://github.com/tehnewb/Valthorne/tree/53fa09ad05be430ead52c253e70f9c44e703cfaf), using Java 25. The download includes the exact source used to build and test the examples, including adaptive FontStyler support, so it does not depend on that snapshot being published to Maven Central.

## Run the example

[Download the runnable font example](https://raw.githubusercontent.com/wiki/tehnewb/Valthorne/examples/fonts-example.zip). The project includes the licensed ABeeZee font and a complete application in `examples/FontExample.java`. Use `gradlew.bat run` on Windows or `sh gradlew run` on macOS/Linux, or run `FontExample.main` from your IDE after importing the Gradle project. Its font file is `assets/fonts/ABeeZee-Regular.ttf`; start the application with the project directory as the working directory. The example draws small and large text together, plus rotated text, using one font.

![Adaptive font at several sizes and angles](https://raw.githubusercontent.com/wiki/tehnewb/Valthorne/images/adaptive-font.png)

This is an actual Windows OpenGL capture after background glyph preparation completed. The example was compiled and run on Windows; other platforms were not runtime-tested. The included launch task sets the required macOS first-thread option. ABeeZee is distributed under the included SIL Open Font License; keep that license when redistributing the font.

## Load once, draw at any size

Imports for the short recipes below:

```java
import valthorne.JGL;
import valthorne.asset.Assets;
import valthorne.graphics.Color;
import valthorne.graphics.font.Font;
import valthorne.graphics.font.FontData;
import valthorne.graphics.font.TextFont;
import valthorne.graphics.font.TextRun;
import valthorne.graphics.font.adaptive.AdaptiveFont;
import valthorne.graphics.font.adaptive.AdaptiveFontData;
import valthorne.graphics.font.adaptive.AdaptiveFontParameters;
import valthorne.graphics.font.adaptive.FontHinting;
import valthorne.graphics.texture.TextureBatch;
import valthorne.ui.NanoText;
import valthorne.ui.nodes.nano.NanoLabel;
```

`AdaptiveFontData` contains encoded font bytes and no graphics resources. Its load methods accept a filesystem path or bytes. Use a scalable TTF or OTF file; collections and WOFF are also supported, while WOFF2 and bitmap-only fonts are not. Collections use their first face, and variable fonts use their default axes. Create the rendering font on the graphics thread, after the window has initialized. Store the returned `font` and reuse it across frames.

In an application or scene, declare these fields (only the bitmap section needs the last two):

<!-- fields -->
```java
private AdaptiveFont font; // Owned rendering font, created during init.
private TextureBatch batch; // Owned batch, reused every frame.
private TextRun run; // Retained layout borrowing the adaptive font.
private FontData bitmapData; // CPU data for the optional bitmap recipe.
private Font bitmap; // GPU font wrapper borrowing bitmapData.
```

The short recipes assume the lifecycle shown in `FontExample`: create `batch = new TextureBatch(1024)` and load the font in `init`; in `render`, clear the window, call `batch.begin()`, draw, then call `batch.end()`; dispose after the final drawing has ended. Start with the application in [Getting Started](Getting-Started). For the UI recipe, `ui` is the initialized `UIRoot` from [Your first screen](UI#your-first-screen).

<!-- snippet:load -->
```java
AdaptiveFontData data = AdaptiveFontData.load("assets/fonts/ABeeZee-Regular.ttf");
font = data.asFont();
font.setSize(24);
```

There is no font-size argument in `AdaptiveFontData` or `AdaptiveFontParameters`. `setSize` changes the default drawing and measuring size; its initial value is 16. Explicit-size calls remain independent of that default. Units are logical units per em, not the visible glyph's exact height.

Inside an active `TextureBatch`, draw text at a baseline position:

<!-- snippet:draw -->
```java
font.draw(batch, "Small label", 24, 80, 16, Color.WHITE);
font.draw(batch, "Large heading", 24, 200, 96, Color.WHITE);
font.draw(batch, "Default size", 24, 260, Color.WHITE);
```

End the batch normally after drawing. The font cooperates with the standard batch, including consecutive sprite and text draws. Avoid loading a font or creating a new rendering font every frame.

## Hinting and rotation

Hinting affects small-text coverage. `NORMAL` is the default; `LIGHT`, `AUTO` and `NONE` are also available. All retain grayscale antialiasing. Changing hinting does not change text advances or invalidate retained layouts.

<!-- snippet:hinting -->
```java
font.setHinting(FontHinting.LIGHT);
font.setSize(20);
```

The rotated overload takes radians and chooses scalable rendering automatically:

<!-- snippet:rotate -->
```java
font.draw(batch, "Rotated text", 360, 320, 40, 0.12f, Color.WHITE);
```

Small text is rasterized at its requested physical resolution when needed. Scalable glyph images prepare in the background; large text can temporarily use coverage at an appropriate resolution until those images are ready. Continue rendering normally; do not sleep on the render thread. The prewarm range is a preparation request, not a restriction on characters that can be drawn. The selected font must still contain the characters you need; a single font is not a universal fallback collection.

## Measure and center text

Measure with the same size you draw. The height is the line-box height; width is the advance width. These are layout measurements, not a tight outline bounding box.

<!-- snippet:measure -->
```java
float size = 32;
String text = "Inventory";
float x = (800 - font.getWidth(text, size)) * 0.5f;
font.draw(batch, text, x, 300, size, Color.WHITE);
```

`ascent()`, `descent()` and `lineHeight()` are normalized font metrics; multiply by the logical size when positioning lines. Newlines are supported in drawing and layout. These font calls do not automatically wrap a paragraph to a width; supply line breaks or let your UI layout handle wrapping.

<!-- snippet:multiline -->
```java
font.draw(batch, "Inventory\nEquipment", 24, 500, 24, Color.WHITE);
```

## Reuse a text layout

Use `TextRun` when a label stays unchanged across frames. It borrows its font and owns no graphics resources. Create it once, then draw it inside an active batch:

<!-- snippet:run -->
```java
run = font.createRun("Inventory", 32);
```

<!-- snippet:runDraw -->
```java
run.draw(batch, 24, 360, Color.WHITE);
```

Rebuild only when the content or size changes:

<!-- snippet:rebuild -->
```java
run.rebuild("Equipment", 36);
float width = run.width();
float height = run.height();
```

`createRun` gives you an independent retained layout. In contrast, `layout(text, size)` lends a cached layout that may change on the next font operation; do not store or rebuild that borrowed result. Changing the font's default size does not resize an existing run—use `rebuild` for that.

For single-line editing, `caretX`, `hitTest` and `selectionRanges` work with UTF-16 offsets while respecting grapheme boundaries and bidirectional placement. Those editing methods reject multiline layouts. `drawStyled` colors spans of an already shaped layout without breaking ligatures at color boundaries; its end offsets must cover the complete source string.

For example, after rebuilding `run` to `"Equipment"` (nine UTF-16 units), these spans color `Equip` red and `ment` white. Keep the arrays as fields for repeated rendering rather than allocating them every frame:

<!-- snippet:styled -->
```java
int[] spanEnds = {5, 9};
Color[] spanColors = {Color.RED, Color.WHITE};
run.drawStyled(batch, 24, 400, spanEnds, spanColors, 2);
```

## Load through Assets

As an alternative to the direct load above, request encoded data and create the rendering font on the graphics thread. Use a unique asset name; the name is the cache key. The following belongs in a scene or application that remains alive until completion; `font` is an owned field, and `failure` is checked before using the result.

<!-- snippet:async -->
```java
Assets.loadAsync(AdaptiveFontParameters.fromClasspath("fonts/ABeeZee-Regular.ttf", "ui-font"), AdaptiveFontData.class)
        .whenComplete((data, failure) -> JGL.runTask(() -> {
            if (failure != null)
                throw new IllegalStateException("Unable to load UI font", failure);
            font = data.asFont();
            font.setSize(24);
        }));
```

`fromPath(path, name)` defers filesystem reading to loading. `fromBytes(bytes, name)` snapshots caller-owned bytes. `fromClasspath(resource, name)` reads the resource immediately when building the request, so constructing that request is not itself asynchronous. Explicit prewarm ranges use overloads ending in `firstChar, count`.

Dispose the rendering font yourself; unloading the encoded asset does not dispose font instances created with `asFont()`. If a scene can close before a request completes, check its disposed state in the posted task before creating or installing a font.

## Change a UI font at runtime

UI font tokens accept `TextFont`. Install your loaded `AdaptiveFont` on the UI theme from the graphics thread:

<!-- snippet:ui -->
```java
ui.getTheme().setToken(NanoText.FONT, font);
ui.getTheme().setToken(NanoText.HEADING_FONT, font);
ui.getTheme().setToken(NanoText.CODE_FONT, font);
ui.add(new NanoLabel("Loading...").fontSize(24));
```

Choose separate fonts for headings or code if desired. Controls select their own logical sizes, so changing `font.setSize` is not a replacement for a control's `fontSize`. Theme and control overrides can select a different font than the default token. Keep replaced fonts alive until queued drawing has finished; dispose them only when no UI still borrows them. The theme does not take ownership of your font.

## Resource lifetime

Create, measure, draw, configure and dispose an `AdaptiveFont` on the thread that created it. Its data may be loaded on a worker. Each `asFont()` call creates an independent native rendering font, so share a rendering instance where appropriate.

After the final batch has ended and the UI no longer references the font:

<!-- snippet:dispose -->
```java
font.dispose();
```

Dispose a `TextureBatch` you created when the application closes. `TextRun` and `AdaptiveFontData` need no explicit disposal.

## Existing bitmap-font code

`FontData`, `FontParameters` and `Font` remain the older fixed-size bitmap API. They are useful for existing code, but enlarging their baked atlas is not equivalent to adaptive rendering. `Font` is not a `TextFont`, so use `AdaptiveFont` for the UI token recipes above.

The bitmap data loader needs a bake size and character range. This creates a `Font` that borrows the data:

<!-- snippet:bitmap -->
```java
bitmapData = FontData.load("assets/fonts/ABeeZee-Regular.ttf", 24, 32, 95);
bitmap = new Font(bitmapData);
```

Draw with an active batch:

<!-- snippet:bitmapDraw -->
```java
bitmap.draw(batch, "Bitmap label", 24, 420, Color.WHITE);
```

The retained bitmap API also offers `setText`, `setPosition`, `setScale`, `setOutline`, `setShadow` and `setStyler`. Its retained Y anchor differs from adaptive baseline positioning; for a shared baseline, retained bitmap Y is baseline plus `bitmapData.descent()`. Its default bake range does not imply arbitrary Unicode shaping.

**Current bitmap cleanup limitation:** [issue #39](https://github.com/tehnewb/Valthorne/issues/39) tracks an allocator mismatch in `FontData.dispose()`. At this revision, do not call that CPU-data disposal path or use the owning `new Font(path, size)` constructor in this recipe. Dispose the borrowing `Font` to release its GPU texture:

<!-- snippet:bitmapDispose -->
```java
bitmap.dispose();
```

After disposing the borrowing wrapper, drop all references to `bitmapData`. JVM-managed direct font/atlas buffers can then be reclaimed by their cleaners; the workaround avoids unsafe explicit cleanup and does not provide deterministic release. Prefer the adaptive API for new code, whose normal disposal is exercised by this example.

## Style glyphs with FontStyler

`FontStyler` works with both `AdaptiveFont` and the fixed-size bitmap `Font`. It can change glyph color, offset, scale or visibility while drawing. Install a callback once; update its animation state once per frame. Keep callbacks free of side effects: shadows, outlines and additional draws can invoke them more than once for the same character.

For `AdaptiveFont`, assign a callback with `setStyler(callback)` and remove it with `setStyler(null)`. The callback also affects existing retained runs and UI controls borrowing that font. Adaptive context character indices are the original UTF-16 cluster starts; ligatures use their first source character. `glyphIndex()` follows visual glyph order and `lineIndex()` source line order. Styling changes quads without changing shaping, wrapping, measurement or caret geometry. Fractional offsets stay smooth; scaled glyphs automatically request MSDF. Do not recursively draw the same font or mutate its resources from the callback.

`TextRun.drawStyled` remains useful for span coloring without a callback. When combined with a styler, an explicit callback color overrides the span color or draw tint. A callback that only moves or hides glyphs leaves the span color intact.

Adaptive FontStyler support was added in [8bccbd5](https://github.com/tehnewb/Valthorne/commit/8bccbd5). The download on this page includes that support; older releases may lack it.

This is a separate example application using the same lifecycle and font asset as the earlier recipes. Its fields replace the earlier example fields rather than being added twice. Import these types:

<!-- styler:imports -->
```java
import valthorne.Application;
import valthorne.JGL;
import valthorne.JGLConfiguration;
import valthorne.Window;
import valthorne.graphics.Color;
import valthorne.graphics.font.Font;
import valthorne.graphics.font.FontData;
import valthorne.graphics.font.FontStyler;
import valthorne.graphics.font.TextRun;
import valthorne.graphics.font.adaptive.AdaptiveFont;
import valthorne.graphics.font.adaptive.AdaptiveFontData;
import valthorne.graphics.texture.TextureBatch;
```

### Highlight a word

Declare the fields below. The callback colors the first seven UTF-16 positions of `"Warning: low health"`. `charIndex()` is the position in the source string, including preceding spaces; it is not a grapheme counter. `GlyphStyle` resets before each callback, so other characters retain the draw tint without an `else` branch.

<!-- styler:fields -->
```java
private FontData bitmapData; // Shared CPU data, using the bitmap cleanup workaround.
private Font bitmap; // Owned texture wrapper borrowing bitmapData.
private TextureBatch batch; // Reused drawing destination.
private AdaptiveFont adaptive; // Owned scalable font using the same callbacks.
private TextRun adaptiveTitle; // Retained layout borrowing adaptive.
private float phase; // Wave phase in radians, updated once per frame.
private float revealProgress; // Number of source positions revealed so far.
private int visibleCharacters; // Whole UTF-16 positions visible this frame.
private String revealText = "Your adventure begins..."; // Unchanged text; no per-frame substring.
private final FontStyler highlight = (style, context) -> {
    if (context.charIndex() < 7) style.setColor(Color.RED);
}; // Reused callback that highlights the leading word.
private final FontStyler wave = (style, context) -> {
    style.setOffsetY((float) Math.sin(phase + context.charIndex() * 0.5f) * 4);
}; // Reused callback that offsets glyphs without changing layout.
private final FontStyler reveal = (style, context) -> {
    if (context.charIndex() >= visibleCharacters) style.hide();
}; // Reused callback that hides unrevealed characters.
```

Create the resources in `init()`:

<!-- styler:setup -->
```java
batch = new TextureBatch(1024);
bitmapData = FontData.load("assets/fonts/ABeeZee-Regular.ttf", 32, 32, 95);
bitmap = new Font(bitmapData);
bitmap.setStyler(highlight);
```

Inside `render()`, begin the batch, draw, then end it:

<!-- styler:highlightDraw -->
```java
bitmap.draw(batch, "Warning: low health", 40, 300, Color.WHITE);
```

Do not retain the callback's `style` or `context`: the renderer reuses both objects. `style.setColor` replaces the pass tint; it does not multiply it. The callback itself creates no temporary color objects.

### Use the same callbacks with AdaptiveFont

Create the font once in `init()` (the shared fields and callbacks are above):

<!-- styler:adaptiveSetup -->
```java
adaptive = AdaptiveFontData.load("assets/fonts/ABeeZee-Regular.ttf")
        .asFont();
adaptiveTitle = adaptive.createRun("Warning: low health", 32);
adaptive.setStyler(highlight);
```

Inside an active batch, this draws all three effects. Switching callbacks here lets the demo compare them; a normal label selects its effect once when its state changes. Advance `phase` and `visibleCharacters` using the update recipes below.

<!-- styler:adaptiveDraw -->
```java
adaptive.setStyler(highlight);
adaptiveTitle.draw(batch, 40, 300, Color.WHITE);
adaptive.setStyler(wave);
adaptive.draw(batch, "A gentle wave", 40, 210, 32, Color.WHITE);
adaptive.setStyler(reveal);
adaptive.draw(batch, revealText, 40, 120, 32, Color.WHITE);
adaptive.setStyler(null);
adaptive.draw(batch, "Plain text after setStyler(null)", 40, 35, 32, Color.WHITE);
```

There is no `AdaptiveFont.clearStyler()` method in this revision. Use `setStyler(null)` to return to its ordinary drawing path. Dispose `adaptive` after the final batch ends, just like any other owned adaptive font.

### Make letters wave

Select the callback once when enabling the effect:

<!-- styler:waveSetup -->
```java
bitmap.setStyler(wave);
```

Advance the phase in `update(float delta)`; `delta` is seconds:

<!-- styler:waveUpdate -->
```java
phase += delta * 5;
```

Draw normally inside the active batch:

<!-- styler:waveDraw -->
```java
bitmap.draw(batch, "A gentle wave", 40, 210, Color.WHITE);
```

The four-pixel offset is visual only: it does not change advances or measured width/height. Leave extra vertical room for the wave. Scaling a glyph with `setScale` similarly changes its drawn quad without reflowing neighboring glyphs.

### Reveal text over time

When starting or restarting the reveal, select its callback and reset the counters:

<!-- styler:revealSetup -->
```java
revealProgress = 0;
visibleCharacters = 0;
bitmap.setStyler(reveal);
```

In `update(float delta)`, reveal 12 source positions per second:

<!-- styler:revealUpdate -->
```java
revealProgress = Math.min(revealText.length(), revealProgress + delta * 12);
visibleCharacters = (int) revealProgress;
```

Draw the entire unchanged source string:

<!-- styler:revealDraw -->
```java
bitmap.draw(batch, revealText, 40, 120, Color.WHITE);
```

Hidden glyphs retain their advances, so the text does not shift as it appears. This simple recipe targets the ASCII text in the example. Arbitrary Unicode typewriter effects need grapheme-aware reveal boundaries and a font/layout system that supports the required characters.

### Shadows, outlines and switching effects

The active callback applies to every draw made with that bitmap `Font`, including the retained `setText`/`draw(batch)` path. Only one callback is assigned at a time; calling `setStyler` replaces it. To combine effects, put both operations in one callback.

You can enable a shadow and outline once during setup:

<!-- styler:effects -->
```java
bitmap.setShadow(2, -2, new Color(0.2f, 0.2f, 0.2f, 1));
bitmap.setOutline(1, Color.WHITE);
```

Wave offsets and visibility affect fill, shadow and outline geometry. Hidden letters have no shadow or outline. **Color behavior differs:** `style.setColor` overrides both fill and shadow colors, but the outline keeps its configured color. Consequently the red highlight callback also makes the highlighted shadow red. For a dark shadow with a wave, use the geometry-only wave callback. Outline rendering submits additional glyph copies, so keep the radius modest.

Return to plain rendering:

<!-- styler:clear -->
```java
bitmap.clearStyler();
bitmap.disableShadow();
bitmap.disableOutline();
```

Clearing a styler alone does not disable previously enabled shadows or outlines. All style effects are visual; `getWidth`/`getHeight` still report the underlying layout dimensions.

After the final batch has ended, release the resources you own:

<!-- styler:cleanup -->
```java
bitmap.dispose();
bitmapData = null;
adaptive.dispose();
batch.dispose();
```

This uses the same borrowing bitmap constructor and [issue #39](https://github.com/tehnewb/Valthorne/issues/39) cleanup workaround documented above. Do not call `bitmapData.dispose()` at this revision. The JVM-managed CPU buffers become eligible for cleaner/GC reclamation after all references are dropped; adaptive fonts remain the recommended choice for new scalable text.

![FontStyler highlighting, wave, partial reveal and cleared styling on AdaptiveFont](https://raw.githubusercontent.com/wiki/tehnewb/Valthorne/images/font-styler.png)

The [runnable font download](https://raw.githubusercontent.com/wiki/tehnewb/Valthorne/examples/fonts-example.zip) includes `FontStylerExample.java`; run its `main` method from your IDE to see the effects animate. It uses the included ABeeZee font. The class includes the bitmap recipes too. The demo switches callbacks between rows so you can compare all three effects in one frame; an ordinary label selects its callback once when the effect changes.

## Migrating older examples

Slug has been removed. Replace `SlugFont` and its loading classes with `AdaptiveFontData`, `AdaptiveFontParameters` and `AdaptiveFont`. Set size on the rendering font, not on its loading parameters. Use `TextFont` and `TextRun` when sharing UI rendering or layout code. UI keys are `NanoText.FONT`, `NanoText.HEADING_FONT` and `NanoText.CODE_FONT`.

Both `Font` and `AdaptiveFont` support `FontStyler` for per-glyph color, offsets, scale and visibility. Adaptive text also supports retained colored spans. Bitmap convenience methods `setOutline` and `setShadow` are separate features; those methods are not available on `AdaptiveFont`.

Source: [adaptive font API](https://github.com/tehnewb/Valthorne/tree/53fa09ad05be430ead52c253e70f9c44e703cfaf/src/main/java/valthorne/graphics/font/adaptive), [shared text API](https://github.com/tehnewb/Valthorne/tree/53fa09ad05be430ead52c253e70f9c44e703cfaf/src/main/java/valthorne/graphics/font).

[← Maps](Maps) · [Animation →](Animation)

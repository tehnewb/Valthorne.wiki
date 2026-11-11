[← Mouse and Keyboard](Mouse-and-Keyboard) · [Camera →](Camera)

`Assets` loads data on workers and can also own runtime resources you create, such as uploaded textures. Both are retrieved by a shared key. Start with a built-in loader; most games do not need a custom loader. These examples extend the [Getting Started](Getting-Started) application.

## Load a built-in asset

Import `valthorne.asset.Assets`, `TextureParameters` and `TextureData` from `valthorne.graphics.texture`, and `java.util.concurrent.CompletableFuture`. Supply a PNG at `assets/logo.png`. Add:

```java
private CompletableFuture<TextureData> loading; // Background decode result.
```

In `init`:

```java
loading = Assets.loadAsync(TextureParameters.fromPath("assets/logo.png", "logo"), TextureData.class);
```

This decodes image pixels; it does not upload a GPU texture. The default registry also handles sounds (`SoundParameters` → `SoundData`), [fonts](Fonts), and Tiled/LDtk maps. A request describes the source and loading options; the class argument specifies the result type.

## Upload when ready

Import `Texture`, `CompletionException`, and `CancellationException`, and add:

```java
private Texture logo; // Application-owned GPU texture borrowing cached pixels.
```

In `update`, after your ordinary gameplay work:

```java
if (loading != null && loading.isDone()) {
    try {
        logo = new Texture(loading.join());
    } catch (CompletionException | CancellationException failure) {
        System.err.println("Logo loading failed: " + failure);
    }
    loading = null;
}
```

Checking `isDone` keeps normal updates from waiting for decoding. `new Texture` runs here on JGL's graphics thread. Do not create GPU resources in an asset-worker callback. Handle GPU upload failures through your application's resource/error policy too; the example catches load/cancellation failure, not every possible graphics failure.

## Draw the result

Import `TextureBatch`, add `private TextureBatch batch; // Application-owned drawing batch.`, and create `batch = new TextureBatch(16)` in `init`. After clearing the frame in `render`:

```java
if (logo != null) {
    batch.begin();
    batch.draw(logo, 40f, 40f, logo.getWidth(), logo.getHeight());
    batch.end();
}
```

Until `logo` exists, keep drawing a loading screen or background. Create the batch once, rather than once per frame.

## Release the right resources

In the example above, the application owns `logo` and `batch`; Assets owns the decoded `TextureData`. Stop drawing before cleanup. In `dispose`:

```java
try {
    if (logo != null) logo.dispose();
} finally {
    try {
        if (batch != null) batch.dispose();
    } finally {
        Assets.unload("logo");
        loading = null;
    }
}
```

Unloading an unfinished request cancels its cached future. If its loader later produces data, Assets releases that result on the worker thread. There is no need to block shutdown with `loading.join()`. Ordinary custom loaders must return data whose late cleanup is valid on their worker. The built-in finished-texture workflow below schedules GPU construction separately on the render loop.

The runtime-cache recipe below transfers the uploaded texture's ownership to Assets instead. Choose one owner: after successful registration, unload the texture through Assets rather than disposing it directly.

Once all application resource owners finish, call `Assets.shutdown()` to stop workers. It does **not** release completed assets or registered runtime resources. Use `Assets.clear()` when the owner of the entire cache intends to release every entry; a departing scene should unload only its own keys. Run GPU cleanup while the graphics context is still available.

## Store an uploaded texture for shared use

The runtime cache lets you upload a texture once and retrieve that same texture wherever it is needed. `Assets.put(key, resource, disposer)` takes ownership **only when registration succeeds**. This API is present in [source revision d3ba6e3](https://github.com/tehnewb/Valthorne/tree/d3ba6e38e04f5df3602c8b13334e3b6057574df6).

### Store once

For a small image loaded directly during `init()`, import `valthorne.graphics.texture.Texture` and use:

```java
Texture texture = new Texture("assets/logo.png");
try {
    Assets.put("texture:logo", texture, Texture::dispose);
} catch (RuntimeException | Error failure) {
    texture.dispose();
    throw failure;
}
```

Run this on the graphics thread after the window is initialized. The failure cleanup matters: a duplicate key is rejected, and Assets does not own the newly created texture if registration fails. Do not run this code every frame. A path-loaded texture owns its decoded pixels too, so its registered disposer releases both.

### Use an already loaded image instead

If you use the background-loading example above, replace its `logo = new Texture(loading.join());` line with this block inside the existing `isDone()` check:

```java
Texture texture = loading.join().asTexture();
try {
    logo = Assets.put("texture:logo", texture, Texture::dispose);
} catch (RuntimeException | Error failure) {
    texture.dispose();
    throw failure;
}
```

Here the cached `TextureData` remains named `logo`, and the uploaded `Texture` is named `texture:logo`. Both use **one key namespace**: the requested Java class does not create a second slot under the same name. The `logo` field now borrows the registered texture; replace its earlier direct-disposal code with the unload recipe below.

`asTexture()` creates a new GPU texture every time. Call it once when loading finishes, then retrieve the registered texture. The two loading recipes above are alternatives, not consecutive steps.

### Retrieve the same texture

When building a screen or image node:

```java
Texture sharedLogo = Assets.get("texture:logo", Texture.class);
```

This returns the registered object, not a copy or another upload. A missing key returns `null`; an entry with an unfinished load can make `get` wait. Retrieve after initialization/loading completes, and keep the borrowed reference for drawing. UI image nodes and other consumers must not dispose it themselves.

### Dispose through the owner

After all consumers stop drawing, unload the runtime texture on the graphics thread. For the background-loading variant, release its cached pixels afterward:

```java
try {
    Assets.unload("texture:logo");
} finally {
    Assets.unload("logo");
}
```

The direct-path variant only needs `Assets.unload("texture:logo")`. Dispose your separately owned drawing batch as well. `Assets.remove(key)` is an alias for unloading and disposal; it is not an ownership-transfer operation.

For application-wide cleanup, after all screens have finished using cached resources:

```java
Assets.clear();
```

`clear()` releases entries in **reverse registration order**, so registering decoded data before dependent runtime resources releases the runtime resources first. Every cleanup is attempted; failures are reported together. This is not reference counting or dependency discovery: do not clear a shared cache while another screen is using it.

`Assets.shutdown()` stops worker loading but leaves completed data and registered resources cached. It does not replace `clear()`. Perform GPU disposal before the graphics context closes. If using `JGL.runTask` to upload after asynchronous loading, check the destination screen's lifetime before creating or registering a late result.

Only register resources you own. Duplicate names and aliases of an already-cached completed object are rejected; `put` does not replace an entry. To replace a texture, first finish its borrowers, unload its key, and then register the replacement.

## Load packaged resources

Replace the request in `init` with:

```java
loading = Assets.loadAsync(TextureParameters.fromClasspath("images/logo.png", "logo"), TextureData.class);
```

Put the PNG at `src/main/resources/images/logo.png`. Classpath parameter factories read encoded bytes immediately; subsequent decoding happens on the asset worker. Filesystem paths instead refer to the process working directory. If the classpath read itself must be deferred, use a custom parameter/loader that stores the resource name and reads it inside `load`.

## Load a finished texture directly

Use this alternative when you want Assets to decode, upload, cache, and own the texture. The existing `TextureLoader` supports both outputs; no extra registration is needed.

**Availability:** these APIs were merged in [PR #125](https://github.com/tehnewb/Valthorne/pull/125) on November 11, 2026. These examples were checked against [f912731](https://github.com/tehnewb/Valthorne/tree/f91273105709c2e4360217fb8693e7a8ab42a296). At that check, the latest published GitHub release was [1.6.0.0](https://github.com/tehnewb/Valthorne/releases/tag/1.6.0.0), which predates the merge. Use a build containing this change; the repository's version label alone does not establish availability.

### Choose pixels or a finished texture

Put the PNG at `src/main/resources/images/logo.png`. Use the earlier imports for `Assets`, `TextureParameters`, `TextureData`, `Texture`, and `CompletableFuture`. To retain both outputs, use distinct keys:

```java
CompletableFuture<TextureData> pixels = Assets.loadAsync(TextureParameters.fromClasspath("images/logo.png", "logo:data"), TextureData.class);
CompletableFuture<Texture> texture = Assets.loadAsync(TextureParameters.fromClasspath("images/logo.png", "logo:texture"), Texture.class);
```

The first request completes after worker decoding. The second decodes on a worker, then uploads on the **active render thread before its future completes**. That texture owns its decoded pixels too. These are independent loads; request only the output you need.

Start finished-texture requests while JGL's rendering loop is active. A missing/stopped loop or failed upload is reported through the future. The classpath factory reads encoded bytes immediately and can throw before returning a future; handle that setup failure through your application's initialization error handling.

### Keep rendering while it loads

This is a separate alternative to the manual-upload example. Add these fields:

```java
private CompletableFuture<Texture> textureLoading; // Observed once when decoding and upload settle.
private Texture cachedLogo; // Borrowed from Assets; never disposed directly here.
```

In `init()`:

```java
textureLoading = Assets.loadAsync(TextureParameters.fromClasspath("images/logo.png", "logo:texture"), Texture.class);
```

In `update(float delta)`, using the earlier `CompletionException` and `CancellationException` imports:

```java
if (textureLoading != null && textureLoading.isDone()) {
    CompletableFuture<Texture> finished = textureLoading;
    textureLoading = null;
    try {
        cachedLogo = finished.join();
    } catch (CompletionException | CancellationException failure) {
        failure.printStackTrace();
    }
}
```

Keep drawing your loading screen until `cachedLogo` exists; on failure, show an error or offer an explicit retry. Clearing the observed future prevents repeated error handling every frame. Draw `cachedLogo` using your existing batch once available.

**Do not join a pending texture future on the render loop.** Its upload needs that loop to keep running. `Assets.get(...)` can also wait on an unfinished entry. Poll the future first, then inspect its result for errors.

### Check readiness without waiting

Elsewhere on the same graphics owner thread, with cache removal coordinated by the application:

```java
if (Assets.isLoaded("logo:texture")) {
    Texture sharedLogo = Assets.get("logo:texture", Texture.class);
}
```

`isLoaded` is nonblocking: missing, pending, failed, and cancelled entries return false. A finished texture becomes ready only after upload. This does not explain *why* loading failed; retain and inspect the returned future. It is not a lock against another thread unloading the key.

### Share a compatible request

```java
CompletableFuture<Texture> sameTexture = Assets.loadAsync(TextureParameters.fromClasspath("images/logo.png", "logo:texture"), Texture.class);
```

Compatible same-key requests reuse the cached load and object, including while loading; they do not upload again. Changing the path under that key does not replace it. Requesting `TextureData.class` under a key holding a `Texture` does not convert it: the incompatible request fails. Use distinct keys when retaining both outputs.

### Release through Assets

After all borrowers stop drawing, on the graphics owner thread while its context remains valid:

```java
Assets.unload("logo:texture");
cachedLogo = null;
textureLoading = null;
```

Assets releases the finished texture and its owned decoded pixels. Do not also call `cachedLogo.dispose()` or register it again with `put`. If you separately requested `logo:data`, unload that key when its borrowers finish too. Unload a failed entry before requesting it again to retry.

## Choose names that identify content

Built-in parameters commonly use **name only** as the cache key. Different paths or options with the same name can return the same cached result. Choose distinct keys for variants:

```java
TextureParameters upright = TextureParameters.fromPath("assets/logo.png", "logo-upright", false);
TextureParameters flipped = TextureParameters.fromPath("assets/logo.png", "logo-flipped", true);
```

Use the same key deliberately when consumers should share one decoded result. This is not reference counting: finish all borrowers before unloading. A GPU texture constructed from cached pixels borrows them; do not dispose those pixels while the cache or another texture still uses them.

Requests sharing a key must request compatible result types; specifying another class does not convert the cached object. Loaded data and registered runtime objects use the same namespace, so use separate names such as `logo` and `texture:logo`.

## Show a loading screen

`Assets.getProgress()` measures **prepared data loads**, not every operation in the cache:

| Operation | Included in progress? |
| --- | --- |
| `prepare(...)` followed by `load()` | Yes |
| Direct `loadAsync(...)` calls | No |
| Uploading pixels with `asTexture()` | No |
| Registering a runtime resource with `put(...)` | No |
| Constructing a theme or directly loading a font | No |

With no prepared requests, progress is `1`. A failed request does not count as successful completion, so the bar can remain below 100% even after loading has ended. Use the **future returned by `Assets.load()`** to detect success or failure. `Assets.isFinished()` only checks the prepared queue and counters; it does not establish that runtime textures or the next screen are ready.

### A small loading screen

This is an alternative to the earlier single-image example. Start with the application from [Getting Started](Getting-Started), and supply `assets/logo.png` and `assets/background.png`. It shows a real UI progress bar without needing to load another image for the bar. See [UI](UI) for styling it.

Add these imports:

```java
import valthorne.Window;
import valthorne.asset.Assets;
import valthorne.graphics.Color;
import valthorne.graphics.texture.TextureParameters;
import valthorne.ui.UIRoot;
import valthorne.ui.nodes.nano.NanoLabel;
import valthorne.ui.nodes.nano.NanoProgressBar;
import java.util.concurrent.CancellationException;
import java.util.concurrent.CompletableFuture;
import java.util.concurrent.CompletionException;
```

Keep the loading state in fields:

```java
private UIRoot loadingUI; // Owns the loading-screen controls.
private NanoProgressBar progressBar; // Displays Assets' prepared-load progress.
private NanoLabel loadingStatus; // Shows success or failure without hiding the screen.
private CompletableFuture<Void> batchLoading; // Observed once after the batch settles.
private boolean dataReady; // True only after successful decoding; GPU upload is separate.
```

In `init()`:

```java
loadingUI = new UIRoot();
loadingStatus = new NanoLabel("Loading assets...");
loadingStatus.getLayout()
        .absolute()
        .left(24)
        .top(24)
        .width(420)
        .height(32);
progressBar = new NanoProgressBar(0f, 1f)
        .displayPercentage(true)
        .animationDuration(0f);
progressBar.getLayout()
        .absolute()
        .left(24)
        .top(64)
        .width(320)
        .height(24);
loadingUI.add(loadingStatus);
loadingUI.add(progressBar);

Assets.resetProgress();
Assets.prepare(TextureParameters.fromPath("assets/logo.png", "loading:logo"));
Assets.prepare(TextureParameters.fromPath("assets/background.png", "loading:background"));
batchLoading = Assets.load();
```

In `update(float delta)`:

```java
progressBar.progress(Assets.getProgress());
if (batchLoading != null && batchLoading.isDone()) {
    CompletableFuture<Void> finished = batchLoading;
    batchLoading = null;
    try {
        finished.join();
        dataReady = true;
        loadingStatus.text("Assets loaded. Ready to upload textures.");
    } catch (CompletionException | CancellationException failure) {
        dataReady = false;
        loadingStatus.text("Loading failed. Check the asset files.");
        failure.printStackTrace();
    }
}
loadingUI.update(delta);
```

The `isDone()` check prevents `join()` from blocking normal updates. Clearing the observed future before handling its result prevents the same failure from being processed every frame. Keep the failure message visible rather than switching into a partially loaded game. The logged exception retains the underlying cause.

In `render()`:

```java
Window.clear(Color.NAVY);
loadingUI.draw();
```

In `dispose()`, after the screen stops drawing:

```java
try {
    if (loadingUI != null) loadingUI.dispose();
} finally {
    try {
        Assets.unload("loading:background");
    } finally {
        Assets.unload("loading:logo");
        batchLoading = null;
    }
}
```

These keys belong to this standalone screen. In a real loading-to-game transition, retain assets the next screen still borrows and move their cleanup to the application owner. Unloading an unfinished request cancels its cache entry; late loaded data is cleaned up on the worker.

### Finish uploads before entering the game

`dataReady` means the requested **decoded data** is available. Use the earlier [runtime texture recipe](#store-an-uploaded-texture-for-shared-use) on the graphics thread to upload and register it once, using `loading:logo` for the source and a distinct runtime key such as `texture:logo`. Only enter the next screen after all required uploads and setup succeed. A 100% loading bar alone is not that readiness check.

The example intentionally remains on its loading screen; it does not invent a game scene or upload assets that it never draws. Do not perform uploads every frame while `dataReady` is true—use a one-time transition or perform them in the successful completion branch.

### Batches, cached results, and retries

Prepare each intended request once. Already cached successful results can finish immediately, so small batches may jump straight to 100%; do not add artificial waiting. Progress counts requests equally, not bytes or estimated loading time.

A fresh `prepare(...)` / `load()` batch requests decoded data, not finished textures. Direct finished-texture requests do not contribute to this percentage. Keep their futures as separate readiness gates when using both workflows, and use distinct keys for prepared data and finished textures.

Only one coordinated prepared batch should own these global counters at a time. `resetProgress()` resets counters, not cached assets or pending work. Do not reset it while an older batch can still complete, and do not start competing batches from separate screens.

On failure, the aggregate future completes exceptionally once its component futures settle. Successful assets can remain cached. To retry after fixing the source, unload failed entries, reset progress after the previous batch settles, then prepare and load the intended requests again. Trigger this from an explicit retry action, not every update.

Direct requests can still be combined with `CompletableFuture.allOf(first, second)` for readiness, but they do not become an Assets progress batch. Include a font in the prepared batch only if it needs loading through Assets; theme construction and runtime `asFont()` remain outside the percentage.

## Retry or limit one screen's wait

After fixing the source of a failed request, unload its failed cache entry before calling `loadAsync` again; failed futures stay cached. Do this once from a retry action, not every update.

To time out one consumer, import `TimeUnit` and derive its own future:

```java
CompletableFuture<TextureData> screenWait = loading.copy()
        .orTimeout(2, TimeUnit.SECONDS);
```

Do not put a timeout directly on the shared cached future. A timeout limits waiting; it does not guarantee cancellation or immediate release of the underlying work. Unloading is a separate, shared ownership operation; do not unload a resource merely because one borrower stopped waiting.

If you already have a completed result on a worker, use `JGL.runTask` for a short application-thread action and an application-lifetime gate for late delivery. Polling the owned future in `update` is often the simpler choice.

## Advanced: a custom text loader

Only add a custom loader for content the built-ins do not cover. Put this in its own `TextParameters.java` file:

```java
import valthorne.asset.AssetParameters;

/**
 * Identifies one UTF-8 dialogue file by its path.
 *
 * @param path filesystem path used as the cache identity
 */
public record TextParameters(String path) implements AssetParameters {
    @Override
    public String key() {
        return "text:" + path;
    }
}
```

Import `Files`, `Path`, `IOException`, and `UncheckedIOException`. In `init`, register the loading operation and request a result:

```java
Assets.addLoader(TextParameters.class, parameters -> {
    try {
        return Files.readString(Path.of(parameters.path()));
    } catch (IOException failure) {
        throw new UncheckedIOException(failure);
    }
});
CompletableFuture<String> dialogue = Assets.loadAsync(new TextParameters("assets/dialogue.txt"), String.class);
```

Poll/observe this future like the image example. The loader runs file work on an asset worker and preserves the original failure. Validate/normalize external paths in a real application's parameter boundary; this example uses a fixed trusted path. If replacing a registered loader, unload affected completed entries first; registration does not invalidate earlier cached results.

For direct uncached loading, instantiate a built-in loader and call its `load(parameters)` method. It runs synchronously on your caller; use it only when scheduling/caching are unnecessary.

Custom returned values can implement `AutoCloseable` for resources such as open archives. Unloading a completed entry invokes supported cleanup; borrowers must have finished. The cache does not provide automatic reference tracking. Large archive wrappers belong in their own source files rather than in beginner setup.

[Assets source](https://github.com/tehnewb/Valthorne/blob/main/src/main/java/valthorne/asset/Assets.java) · [Asset package](https://github.com/tehnewb/Valthorne/tree/main/src/main/java/valthorne/asset)

[← Mouse and Keyboard](Mouse-and-Keyboard) · [Camera →](Camera)

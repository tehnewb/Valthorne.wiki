[← Mouse and Keyboard](Mouse-and-Keyboard) · [Camera →](Camera)

`Assets` loads data on workers and can also own runtime resources you create, such as uploaded textures. Both are retrieved by a shared key. Start with a built-in loader; most games do not need a custom loader. These examples target **1.5.0.1** and extend the [Getting Started](Getting-Started) application.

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

Unloading an unfinished request cancels its cached future. If its loader later produces data, Assets releases that result on the worker thread. There is no need to block shutdown with `loading.join()`. Custom loaders must therefore return data whose late cleanup is valid on their worker; create graphics resources separately on the graphics thread.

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

## Choose names that identify content

Built-in parameters commonly use **name only** as the cache key. Different paths or options with the same name can return the same cached result. Choose distinct keys for variants:

```java
TextureParameters upright = TextureParameters.fromPath("assets/logo.png", "logo-upright", false);
TextureParameters flipped = TextureParameters.fromPath("assets/logo.png", "logo-flipped", true);
```

Use the same key deliberately when consumers should share one decoded result. This is not reference counting: finish all borrowers before unloading. A GPU texture constructed from cached pixels borrows them; do not dispose those pixels while the cache or another texture still uses them.

Requests sharing a key must also agree on result type; specifying another class does not convert the cached object. Loaded data and registered runtime objects use the same namespace, so use separate names such as `logo` and `texture:logo`.

## Show batch progress

In `init`, prepare your loading-screen batch:

```java
Assets.resetProgress();
Assets.prepare(TextureParameters.fromPath("assets/logo.png", "logo"));
Assets.prepare(TextureParameters.fromPath("assets/background.png", "background"));
CompletableFuture<Void> batchLoading = Assets.load();
```

Store `batchLoading` in a field if `update` must observe completion. Draw `Assets.getProgress()` as a 0–1 progress value, then handle `batchLoading.join()` only once it is done. After successful completion, `Assets.get("logo", TextureData.class)` reads the cached result. Progress does not reliably describe every failure/reset case ([#17](https://github.com/tehnewb/Valthorne/issues/17)). Prepared requests use the same key-based cache reuse as direct requests. Do not reset progress or start another prepared batch while one is active.

For several independent direct requests, combine their futures with `CompletableFuture.allOf(first, second)`. This retains cache reuse without pretending direct requests form a prepared progress batch.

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

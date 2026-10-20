[← Mouse and Keyboard](Mouse-and-Keyboard) · [Camera →](Camera)

`Assets` loads data on workers and caches it by a request key. Start with a built-in loader; most games do not need a custom loader. These examples target **1.2.4.1** and extend the [Getting Started](Getting-Started) application.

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

The application owns `logo` and `batch`. The cache owns their decoded `TextureData`. For this small local-file example, settle any outstanding decode before unloading; put this in `dispose`:

```java
try {
    if (loading != null) loading.join();
} catch (CompletionException | CancellationException failure) {
    System.err.println("Decode ended during shutdown: " + failure);
} finally {
    if (logo != null) logo.dispose();
    batch.dispose();
    Assets.unload("logo");
}
```

Waiting can delay close. It avoids losing an eventual decoded native allocation: canceling/unloading an unfinished native-producing load is unsafe in this release ([#15](https://github.com/tehnewb/Valthorne/issues/15)). A production streaming loader needs its own late-result ownership policy.

Once all application resource owners finish, call `Assets.shutdown()` to stop its shared worker service. Use `Assets.clear()` when the owner of the entire cache intends to release all entries; a departing scene should unload only its own keys. If initialization fails after allocating a batch/texture, release those partial resources before propagating the failure. For cleanup paths where a disposer can throw, use `finally` so later resources are still released.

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

Requests sharing a key must also agree on result type; cache hits do not revalidate the requested type ([#16](https://github.com/tehnewb/Valthorne/issues/16)). Prepared batch completion also requests process-wide GC in this release ([#18](https://github.com/tehnewb/Valthorne/issues/18)), so keep loading batches outside gameplay hot paths.

## Show batch progress

In `init`, prepare your loading-screen batch:

```java
Assets.resetProgress();
Assets.prepare(TextureParameters.fromPath("assets/logo.png", "logo"));
Assets.prepare(TextureParameters.fromPath("assets/background.png", "background"));
CompletableFuture<Void> batchLoading = Assets.load();
```

Store `batchLoading` in a field if `update` must observe completion. Draw `Assets.getProgress()` as a 0–1 progress value, then handle `batchLoading.join()` only once it is done. After successful completion, `Assets.get("logo", TextureData.class)` reads the cached result. Progress does not reliably describe every failure/reset case ([#17](https://github.com/tehnewb/Valthorne/issues/17)). Use fresh unique keys for a prepared batch: this release can overwrite existing cached requests rather than deduplicate them ([#14](https://github.com/tehnewb/Valthorne/issues/14)). Do not reset progress or start another prepared batch while one is active.

For several independent direct requests, combine their futures with `CompletableFuture.allOf(first, second)`. This retains cache reuse without pretending direct requests form a prepared progress batch.

## Retry or limit one screen's wait

After fixing the source of a failed request, unload its failed cache entry before calling `loadAsync` again; failed futures stay cached. Do this once from a retry action, not every update.

To time out one consumer, import `TimeUnit` and derive its own future:

```java
CompletableFuture<TextureData> screenWait = loading.copy()
        .orTimeout(2, TimeUnit.SECONDS);
```

Do not put a timeout directly on the shared cached future. A timeout limits waiting; it does not guarantee cancellation or immediate release of the underlying work. See the pending-native-load caveat above.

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

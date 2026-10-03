Assets usually have two lives: the data you read or decode, and the game object that uses it. An image becomes decoded pixels before it becomes a GPU texture. A configuration file becomes text before your game applies its settings.

`AssetParameters` describes a request and its cache key. `AssetLoader` turns that request into a value. `Assets` schedules loaders and keeps their results in a shared cache. These examples show how to use all three together in **Valthorne 1.0.0.0**.

## Start with a loader you can run without a window

This example loads a UTF-8 text file. It makes the relationship between the three types visible without requiring an image, graphics context, or audio device.

Create `assets/dialogue.txt` in your working directory with a short line of text. Save the following three Java files together in your source directory.

### Describe the request

Save as `TextParameters.java`:

```java
import valthorne.asset.AssetParameters;
import java.nio.file.Path;
import java.util.Objects;

/**
 * Requests UTF-8 text from an absolute normalized filesystem path.
 * The path and fixed encoding form the shared cache identity.
 *
 * @param path file to read
 */
public record TextParameters(Path path) implements AssetParameters {
    /**
     * Normalizes the path before it participates in cache identity.
     *
     * @param path non-null file path
     */
    public TextParameters {
        Objects.requireNonNull(path, "path");
        path = path.toAbsolutePath()
                .normalize();
    }

    @Override
    public String key() {
        return "text:utf8:" + path;
    }
}
```

The request is immutable, so its identity cannot change while work is queued. The key includes a type/encoding prefix and the normalized path. Loading the same file again can reuse it; loading a different file cannot accidentally reuse its contents. Normalizing a path does not resolve every filesystem alias or symbolic link.

### Implement the loading work

Save as `TextLoader.java`:

```java
import valthorne.asset.AssetLoader;
import java.io.IOException;
import java.io.UncheckedIOException;
import java.nio.charset.StandardCharsets;
import java.nio.file.Files;

/**
 * Reads UTF-8 text without owning graphics or audio resources.
 * This stateless loader can serve independent requests concurrently.
 */
public final class TextLoader implements AssetLoader<TextParameters, String> {
    @Override
    public String load(TextParameters parameters) {
        try {
            return Files.readString(parameters.path(), StandardCharsets.UTF_8);
        } catch (IOException failure) {
            throw new UncheckedIOException("Unable to read " + parameters.path(), failure);
        }
    }
}
```

The loader performs its work synchronously on whichever thread calls it. `Assets` supplies background scheduling; the loader does not need to create another executor. Preserve the cause when reporting errors. Register thread-safe loaders because the same instance may handle several requests at once.

### Register, load, and release

Save as `AssetsExample.java`:

```java
import valthorne.asset.Assets;
import java.nio.file.Path;
import java.util.concurrent.CompletableFuture;

/**
 * Runs a small text-loading example without starting the graphics runtime.
 * This standalone process owns the shared asset service used below.
 */
public final class AssetsExample {
    /**
     * Loads and prints a UTF-8 file, then releases the cache and executor.
     *
     * @param args optional filesystem path; defaults to assets/dialogue.txt
     */
    public static void main(String[] args) {
        /*
         * Waiting is appropriate for this command-line example; a running game
         * should observe completion without blocking its frame loop.
         */
        Path path = Path.of(args.length == 0 ? "assets/dialogue.txt" : args[0]);
        TextParameters request = new TextParameters(path);
        Assets.addLoader(TextParameters.class, new TextLoader());

        try {
            CompletableFuture<String> loading = Assets.loadAsync(request, String.class);
            System.out.println(loading.join());
        } finally {
            try {
                Assets.clear();
            } finally {
                Assets.shutdown();
            }
        }
    }
}
```

Use the dependencies from [Getting Started](Getting-Started), with `AssetsExample` as the main class. This example does not need `JGL.init(...)`: its result is ordinary Java text. A missing file completes the future exceptionally and is reported when joined.

```mermaid
flowchart LR
    A[AssetParameters: source and key] --> B[Assets checks the cache]
    B -->|Existing direct-load key| C[Reuse its future]
    B -->|New key| D[Registered AssetLoader runs on a worker]
    D --> E[Data or loading failure]
    E --> F[Application observes completion]
    F --> G[Create runtime resources on their owning thread]
```

## Choose a built-in loader instead of writing one

Assets registers these parameter types automatically:

| Request type | Loaded value | Typical use |
| --- | --- | --- |
| `TextureParameters` | `TextureData` | Decode images, then create a GPU texture on the graphics thread. |
| `SoundParameters` | `SoundData` | Load/probe sound data, then create playback resources through the audio system. |
| `FontParameters` | `FontData` | Prepare bitmap-font data before constructing a rendering font. |
| `SlugParameters` | `SlugData` | Prepare encoded font data before render-thread font compilation. |
| `TiledMapParameters` | `TiledMapData` | Load CPU-side Tiled map data and dependencies. |
| `LdtkParameters` | `LdtkProject` | Parse an LDtk project and decode its referenced images. |

Do not register these again merely to use them. Register a custom loader when you introduce a new request type or intentionally replace behavior. Loader lookup uses the **exact concrete parameter class**, not an interface/superclass search.

## Decode an image in the background

Add these imports to the application that owns the request:

```java
import valthorne.asset.Assets;
import valthorne.graphics.texture.TextureData;
import valthorne.graphics.texture.TextureParameters;
import java.util.concurrent.CompletableFuture;
```

Start the request from `init()` or an application action:

```java
TextureParameters request = TextureParameters.fromPath("assets/logo.png", "texture:ui:logo:flip=true");
CompletableFuture<TextureData> loading = Assets.loadAsync(request, TextureData.class);
```

Supply a real image at that path. The built-in loader produces decoded pixel data, not an already usable OpenGL texture. Keep the future so your loading screen can check completion. Avoid calling `Assets.get(...)` immediately afterward in `update()`; it joins the future and may stall the frame.

## Upload the image when it is ready

This recipe fits an `Application` such as the starter on the [JGL page](JGL-and-JGLConfiguration). Add imports for `Texture`, `CompletionException`, `CancellationException`, and the image types above:

```java
import valthorne.graphics.texture.Texture;
import java.util.concurrent.CompletionException;
import java.util.concurrent.CancellationException;
```

Add these fields and callbacks. Keep your normal `render()` method; draw with `logo` only after it becomes non-null.

```java
private final TextureParameters logoRequest = TextureParameters.fromPath("assets/logo.png", "texture:ui:logo:flip=true"); // Cache identity owned by this example.
private CompletableFuture<TextureData> logoLoading; // Background CPU decode result.
private Texture logo; // Application-owned GPU texture.
private boolean logoHandled; // Prevents processing the same result every update.

@Override
public void init() {
    logoLoading = Assets.loadAsync(logoRequest, TextureData.class);
}

@Override
public void update(float delta) {
    if (logoHandled || !logoLoading.isDone()) return;
    logoHandled = true;
    try {
        TextureData pixels = logoLoading.join();
        logo = new Texture(pixels);
    } catch (CompletionException | CancellationException failure) {
        System.err.println("Logo loading failed: " + failure);
    }
}

@Override
public void dispose() {
    try {
        if (logoLoading != null && !logoHandled) {
            try {
                logoLoading.join();
            } catch (CompletionException | CancellationException failure) {
                System.err.println("Logo loading ended during shutdown: " + failure);
            }
        }
    } finally {
        try {
            if (logo != null) logo.dispose();
        } finally {
            Assets.unload(logoRequest.key());
        }
    }
}
```

The ready check keeps normal updates nonblocking. GPU upload runs in `update()`, where JGL's OpenGL context is current. This constructor borrows the cached pixels: the application releases the `Texture`, while Assets releases the `TextureData`. Do not call `pixels.dispose()` separately while Assets still owns it.

The small local-file example waits for unfinished decoding during shutdown so unloading can release its eventual result. That wait can delay closing. A production streaming system needs a deliberate cancellation/late-result ownership design; simply canceling the future currently risks losing an eventual native allocation ([issue #15](https://github.com/tehnewb/Valthorne/issues/15)). The application owning the overall service should call `Assets.shutdown()` after all its loading/resource owners finish cleanup.

## Display an asynchronously decoded image

Use this complete application when you want to see the whole decode/upload/draw/cleanup lifecycle together. Place any PNG at `assets/logo.png`, save this as `LogoExample.java`, and choose it as the main class:

```java
import valthorne.Application;
import valthorne.JGL;
import valthorne.JGLConfiguration;
import valthorne.Window;
import valthorne.asset.Assets;
import valthorne.graphics.Color;
import valthorne.graphics.texture.Texture;
import valthorne.graphics.texture.TextureBatch;
import valthorne.graphics.texture.TextureData;
import valthorne.graphics.texture.TextureParameters;

import java.util.concurrent.CancellationException;
import java.util.concurrent.CompletableFuture;
import java.util.concurrent.CompletionException;

/**
 * Decodes a local image on an asset worker and displays it after render-thread
 * upload. The application owns the batch and GPU texture; Assets owns decoded
 * pixels. This standalone application owns the whole asset service. Shutdown
 * waits for the small local decode to settle before unloading its cache entry.
 */
public final class LogoExample implements Application {
    private final TextureParameters logoRequest = TextureParameters.fromPath("assets/logo.png", "texture:logo:flip=true"); // Unique owned cache key.
    private CompletableFuture<TextureData> logoLoading; // Background image decode.
    private TextureBatch batch; // Application-owned reusable drawing batch.
    private Texture logo; // Application-owned texture borrowing cached pixels.
    private boolean logoHandled; // Whether completion has already been processed.

    /**
     * Opens the image preview on the process main thread.
     *
     * @param args unused command-line arguments
     */
    public static void main(String[] args) {
        /*
         * Window creation precedes every OpenGL allocation in init or update.
         */
        JGLConfiguration config = JGLConfiguration.defaults()
                .title("Logo - loading")
                .size(960, 540)
                .audioEnabled(false);
        JGL.init(new LogoExample(), config);
    }

    @Override
    public void init() {
        batch = new TextureBatch(16);
        try {
            logoLoading = Assets.loadAsync(logoRequest, TextureData.class);
        } catch (RuntimeException | Error failure) {
            batch.dispose();
            batch = null;
            throw failure;
        }
    }

    @Override
    public void update(float delta) {
        if (logoHandled || !logoLoading.isDone()) return;
        logoHandled = true;
        try {
            logo = new Texture(logoLoading.join());
            Window.setTitle("Logo - loaded");
        } catch (CompletionException | CancellationException failure) {
            Window.setTitle("Logo - loading failed");
            System.err.println("Logo loading failed: " + failure);
        }
    }

    @Override
    public void render() {
        Window.clear(Color.NAVY);
        if (logo == null) return;
        float width = Math.min(logo.getWidth(), Window.getWidth());
        float height = width * logo.getHeight() / logo.getWidth();
        if (height > Window.getHeight()) {
            height = Window.getHeight();
            width = height * logo.getWidth() / logo.getHeight();
        }
        if (width <= 0f || height <= 0f) return;
        batch.begin();
        batch.draw(logo, (Window.getWidth() - width) * 0.5f, (Window.getHeight() - height) * 0.5f, width, height);
        batch.end();
    }

    @Override
    public void dispose() {
        try {
            if (logoLoading != null && !logoLoading.isDone()) {
                try {
                    logoLoading.join();
                } catch (CompletionException | CancellationException failure) {
                    System.err.println("Logo decode failed during shutdown: " + failure);
                }
            }
        } finally {
            try {
                if (batch != null) batch.dispose();
            } finally {
                try {
                    if (logo != null) logo.dispose();
                } finally {
                    try {
                        Assets.unload(logoRequest.key());
                    } finally {
                        Assets.shutdown();
                    }
                }
            }
        }
    }
}
```

The title changes from loading to loaded or failed. A successful image is centered and scaled down proportionally to fit the window. The application checks `isDone()` before joining, so decoding does not block normal frames. `new Texture(TextureData)` uploads on the application thread and borrows Assets-owned pixels; `Texture(String)` instead owns the pixels it loads itself.

The batch and GPU texture are released before the decoded cache entry. This standalone example owns the asset service and shuts it down last. A screen inside a larger game should unload only its completed owned keys, leaving global shutdown to the application. The image is a small local file; waiting for decode during shutdown can delay closing. It deliberately avoids unloading an in-flight native-data request, which can lose a late allocation in this release (issue #15).

## Load from a packaged resource

Place `logo.png` at `src/main/resources/ui/logo.png`, then construct the request with:

```java
TextureParameters request = TextureParameters.fromClasspath("ui/logo.png", "texture:ui:logo:flip=true");
CompletableFuture<TextureData> loading = Assets.loadAsync(request, TextureData.class);
```

Use this for resources shipped inside the application rather than external files. In this release, `fromClasspath(...)` **reads the encoded bytes immediately** on the calling thread. Decoding is deferred by Assets, but parameter construction itself is not an asynchronous file read. Create such requests before latency-sensitive interaction or use a deferred custom loader like the one below.

## Defer a classpath text read to the asset worker

Save this request in `ClasspathTextParameters.java`:

```java
import valthorne.asset.AssetParameters;

/**
 * Identifies a UTF-8 resource without reading its bytes during construction.
 *
 * @param resourcePath resource name relative to the classpath root
 */
public record ClasspathTextParameters(String resourcePath) implements AssetParameters {
    /**
     * Validates the resource name before scheduling.
     *
     * @param resourcePath nonblank classpath resource name
     */
    public ClasspathTextParameters {
        if (resourcePath == null || resourcePath.isBlank())
            throw new IllegalArgumentException("resourcePath must not be blank");
    }

    @Override
    public String key() {
        return "text:classpath:utf8:" + resourcePath;
    }
}
```

Add `import valthorne.io.file.ValthorneFiles;`, then register and request it:

```java
Assets.addLoader(ClasspathTextParameters.class, parameters -> ValthorneFiles.readString(parameters.resourcePath()));
CompletableFuture<String> loading = Assets.loadAsync(new ClasspathTextParameters("dialogue/intro.txt"), String.class);
```

Here the loader is a lambda because `AssetLoader` has one method. The read happens when the loader runs, not when the request is constructed. Use a named loader like `TextLoader` when parsing, validation, or failure handling needs more explanation.

## Keep variants from colliding in the cache

For the same image decoded with two orientations, assign distinct keys:

```java
TextureParameters sprite = TextureParameters.fromPath("assets/logo.png", "texture:logo:flip=true", true);
TextureParameters icon = TextureParameters.fromPath("assets/logo.png", "texture:logo:flip=false", false);
```

Built-in texture requests use their **name** as the cache key; source path and flip setting do not automatically distinguish variants. Fonts likewise need separate names when size or character range changes. Prefix names by asset type and include meaningful variant information.

Every request for one key must agree on its output type. A cache hit currently does not revalidate `assetType`, so asking for a different type under an existing key can fail unexpectedly later ([issue #16](https://github.com/tehnewb/Valthorne/issues/16)).

## Share one decoded asset between consumers

Two direct requests for the same key share a cached future:

```java
TextParameters request = new TextParameters(Path.of("assets/dialogue.txt"));
CompletableFuture<String> menuText = Assets.loadAsync(request, String.class);
CompletableFuture<String> journalText = Assets.loadAsync(request, String.class);
System.out.println("Same request: " + (menuText == journalText));
```

Import `java.nio.file.Path` and register `TextLoader` as in the starter. This works even if the first direct load is still running. A failed future is cached too; repeating the same request does not automatically retry it.

Treat the shared future as an observation handle. Do not cancel, complete, or apply a mutating timeout to it on behalf of just one screen. Assets has no reference-counting scheme: one consumer unloading the key can invalidate a resource another consumer still uses. Choose a common owner that unloads only after every borrower is finished.

## Show a loading state without blocking the game

For the custom text loader, add these fields and callbacks to an `Application`. Add imports for `CompletableFuture`, `CompletionException`, `CancellationException`, and `Path`:

```java
private CompletableFuture<String> dialogueLoading; // Shared future observed from the update loop.
private String dialogue = "Loading..."; // Text displayed by your UI.
private boolean dialogueHandled; // Whether success or failure has been presented.

@Override
public void init() {
    Assets.addLoader(TextParameters.class, new TextLoader());
    dialogueLoading = Assets.loadAsync(new TextParameters(Path.of("assets/dialogue.txt")), String.class);
}

@Override
public void update(float delta) {
    if (dialogueHandled || !dialogueLoading.isDone()) return;
    dialogueHandled = true;
    try {
        dialogue = dialogueLoading.join();
    } catch (CompletionException | CancellationException failure) {
        dialogue = "Unable to load dialogue";
        System.err.println(failure);
    }
}
```

Render the current `dialogue` string with your UI. Keep ownership/cleanup in the application that manages this cache entry. `join()` is safe from waiting here because the future has already reached a terminal state; it can still throw if loading failed or was canceled.

## Notify the application when a result arrives

As an alternative to polling, attach a completion action and explicitly hand UI changes to the application thread. Add `import valthorne.JGL;` and `import valthorne.Window;`:

```java
CompletableFuture<String> loading = Assets.loadAsync(new TextParameters(Path.of("assets/dialogue.txt")), String.class);
loading.whenComplete((text, failure) -> JGL.runTask(() -> {
    if (failure != null) {
        System.err.println("Dialogue loading failed: " + failure);
        Window.setTitle("Dialogue unavailable");
        return;
    }
    Window.setTitle("Dialogue ready: " + text.length() + " characters");
}));
```

Use this while the application is active and still owns the request. A normal completion callback is not guaranteed to run on the JGL thread. `JGL.runTask(...)` provides the handoff; keep that queued work short. For screen changes, check an application-thread owner/generation token before touching a screen that may have closed.

A queued action might never execute during shutdown. Do not make it the only place a native result can be released. See the [Java CompletableFuture contract](https://docs.oracle.com/en/java/javase/25/docs/api/java.base/java/util/concurrent/CompletableFuture.html) for completion-thread and cancellation behavior.

## Prepare a loading-screen batch

For two distinct text files, start a fresh batch when no previous batch is active:

```java
Assets.addLoader(TextParameters.class, new TextLoader());
TextParameters intro = new TextParameters(Path.of("assets/intro.txt"));
TextParameters credits = new TextParameters(Path.of("assets/credits.txt"));

Assets.resetProgress();
Assets.prepare(intro);
Assets.prepare(credits);
CompletableFuture<Void> batch = Assets.load();
```

Store `batch` as a field in a loading screen. A small completion check can live in its update logic:

```java
float progress = Assets.getProgress();
if (batch.isDone()) {
    try {
        batch.join();
        String introText = Assets.get(intro.key(), String.class);
        String creditText = Assets.get(credits.key(), String.class);
        System.out.println(introText + "\n" + creditText);
    } catch (CompletionException | CancellationException failure) {
        System.err.println("Batch failed: " + failure);
    }
}
```

The second snippet uses the `batch`, `intro`, and `credits` values from the first. In an update loop, guard it with a handled flag so you enter the next screen or report the failure once. The `progress` value is suitable for a simple count-based bar under this single-batch workflow; it is not byte progress or an estimate of remaining time.

Use the batch future to decide terminal success/failure. `isFinished()` and progress counters do not correctly describe all failed/reset cases. Direct `loadAsync(...)` requests do not contribute to these counters. Never reset progress or begin another prepared batch while the first is active ([issue #17](https://github.com/tehnewb/Valthorne/issues/17)).

In this release, `load()` can also reload/overwrite a previously cached key, and distinct prepared parameters can collide on a key. Use fresh, unique keys in a prepared batch, avoid mixing it with direct requests for those keys, and do not treat batch preparation as cache deduplication ([issue #14](https://github.com/tehnewb/Valthorne/issues/14)). Batch completion currently requests a process-wide GC; removal is tracked in [issue #18](https://github.com/tehnewb/Valthorne/issues/18).

## Wait for several direct loads while retaining cache reuse

If you do not need the global prepared-batch counters, compose direct futures instead:

```java
CompletableFuture<String> intro = Assets.loadAsync(new TextParameters(Path.of("assets/intro.txt")), String.class);
CompletableFuture<String> credits = Assets.loadAsync(new TextParameters(Path.of("assets/credits.txt")), String.class);
CompletableFuture<Void> both = CompletableFuture.allOf(intro, credits);
```

Check `both.isDone()` in your loading screen. After `both.join()` succeeds, the two component futures can be joined without waiting. This keeps the direct key-reuse path and avoids the current prepared-batch replacement behavior. Track completion locally if the screen needs a progress bar.

## Retry a failed request after fixing its source

With the custom text example, this fragment assumes `request` is a `TextParameters` and `loading` is its completed future:

```java
if (loading.isCompletedExceptionally()) {
    Assets.unload(request.key());
    loading = Assets.loadAsync(request, String.class);
}
```

Use it from a deliberate Retry action after showing the failure, not every update. Failed futures stay in the cache, so simply calling `loadAsync` again with the same key returns the failed request. Make sure this owner is authorized to remove the key and no other consumer is replacing it concurrently.

For a successfully loaded asset that changed on disk, release all dependent runtime objects, unload the completed entry, then request it again. A new path/source under the same still-cached key is not an automatic reload.

## Give one screen a timeout without canceling the shared request

Add `import java.util.concurrent.TimeUnit;`. With the starter's `TextParameters`:

```java
CompletableFuture<String> shared = Assets.loadAsync(new TextParameters(Path.of("assets/dialogue.txt")), String.class);
CompletableFuture<String> screenWait = shared.copy()
        .orTimeout(2, TimeUnit.SECONDS);
```

Observe `screenWait` for the screen's timeout/failure message. Copying gives the consumer a separate future; the underlying shared load may continue and later succeed. The owner still needs to release its result. A timeout does not establish that I/O stopped, and canceling the original cached future would affect other consumers too.

## Load directly when scheduling or caching is not wanted

For a command-line tool, an offline conversion, or code already running on an appropriate worker:

```java
TextLoader loader = new TextLoader();
String text = loader.load(new TextParameters(Path.of("assets/dialogue.txt")));
System.out.println(text);
```

Calling a loader directly is synchronous and does not register/cache a result. The caller owns any returned resource. Do not move this into a busy render loop when the load can be slow. For a native-data loader used directly, release the result yourself rather than expecting Assets to find it later.

## Replace parsing behavior without hiding old cached values

You can register another implementation for the same concrete parameter type:

```java
TextLoader textLoader = new TextLoader();
Assets.addLoader(TextParameters.class, parameters -> {
    String text = textLoader.load(parameters);
    return text.replace("\r\n", "\n");
});
```

This example normalizes Windows line endings for future uncached requests. Register loader choices during startup before concurrent requests. Replacing the loader does not invalidate existing cached values; unload completed entries deliberately or use a separate request type/key policy if old and new representations must coexist. In real code, retain a stateless delegate loader instead of allocating one per request when useful.

## Let the cache release an open dialogue archive

A custom result can own a real resource, such as a ZIP file handle. Here the asset worker opens an archive; a command-line consumer reads one entry; unloading calls `AutoCloseable.close()`. Create `assets/dialogue.zip` containing `dialogue/intro.txt`. Save these three types in separate source files.

`DialogueArchive.java`:

```java
import java.io.IOException;
import java.io.InputStream;
import java.nio.charset.StandardCharsets;
import java.nio.file.Path;
import java.util.zip.ZipEntry;
import java.util.zip.ZipFile;

/**
 * Owns an open ZIP archive of dialogue files. Assets closes this handle when
 * its completed entry is unloaded. All borrowers must finish before unloading;
 * the asset service does not count them. Reads allocate text on demand and are
 * intended for scene changes, rather than the frame loop.
 */
public final class DialogueArchive implements AutoCloseable {
    private final ZipFile archive; // Owned native/file handle closed on cache removal.

    /**
     * Opens a dialogue archive.
     *
     * @param path archive filesystem path
     * @throws IOException if the archive cannot be opened
     */
    public DialogueArchive(Path path) throws IOException {
        archive = new ZipFile(path.toFile());
    }

    /**
     * Reads a named UTF-8 dialogue entry while the archive remains owned.
     *
     * @param name entry name such as dialogue/intro.txt
     * @return decoded dialogue text
     * @throws IOException if the entry is missing or cannot be read
     */
    public String read(String name) throws IOException {
        ZipEntry entry = archive.getEntry(name);
        if (entry == null || entry.isDirectory())
            throw new IOException("Dialogue entry not found: " + name);
        try (InputStream input = archive.getInputStream(entry)) {
            return new String(input.readAllBytes(), StandardCharsets.UTF_8);
        }
    }

    @Override
    public void close() throws IOException {
        archive.close();
    }
}
```

`DialogueArchiveParameters.java`:

```java
import valthorne.asset.AssetParameters;

import java.nio.file.Path;
import java.util.Objects;

/**
 * Identifies an open dialogue archive independently from plain-text assets.
 *
 * @param path ZIP archive to open
 */
public record DialogueArchiveParameters(Path path) implements AssetParameters {
    /**
     * Normalizes the path before it participates in shared cache identity.
     *
     * @param path non-null archive path
     */
    public DialogueArchiveParameters {
        path = Objects.requireNonNull(path, "path")
                .toAbsolutePath()
                .normalize();
    }

    @Override
    public String key() {
        return "dialogue-archive:" + path;
    }
}
```

`DialogueArchiveLoader.java`:

```java
import valthorne.asset.AssetLoader;

import java.io.IOException;
import java.io.UncheckedIOException;

/**
 * Opens independent archive handles on asset workers without creating graphics
 * resources. The completed cache entry owns each returned handle.
 */
public final class DialogueArchiveLoader implements AssetLoader<DialogueArchiveParameters, DialogueArchive> {
    @Override
    public DialogueArchive load(DialogueArchiveParameters parameters) {
        try {
            return new DialogueArchive(parameters.path());
        } catch (IOException failure) {
            throw new UncheckedIOException("Unable to open " + parameters.path(), failure);
        }
    }
}
```

In a command-line main method that declares `throws IOException`, with imports for `Assets`, `Path`, and `IOException`:

```java
Assets.addLoader(DialogueArchiveParameters.class, new DialogueArchiveLoader());
DialogueArchiveParameters request = new DialogueArchiveParameters(Path.of("assets/dialogue.zip"));
try {
    DialogueArchive archive = Assets.loadAsync(request, DialogueArchive.class)
            .join();
    System.out.println(archive.read("dialogue/intro.txt"));
} finally {
    try {
        Assets.unload(request.key());
    } finally {
        Assets.shutdown();
    }
}
```

This owner waits for loading before unloading, including exceptional completion. Opening and reading an archive are I/O; a running game should perform entry reads on a worker too, then hand ordinary text back to the application thread. All reads/borrowers must finish before the common owner unloads the archive. Do not close the borrowed handle yourself and also leave it cached for other readers.

The request prefix distinguishes archive handles from text strings. Loader registration is exact by concrete parameter class. Failure is wrapped with its original cause. Assets calls `AutoCloseable.close()` for completed owned values before considering reflective `dispose()`. Cleanup runs on the caller of `unload` or `clear`, not automatically on a graphics/audio thread.

## Release a scene without clearing everyone else's assets

When a scene owns a completed cache entry and every borrower has finished:

```java
Assets.unload("texture:scene:forest:tiles:flip=true");
```

Dispose dependent GPU objects first, then unload their cached CPU data, as in the image example. `Assets.remove(key)` is an alias for unloading, not a way to detach an entry without disposal. Keep keys owned by the scene in your own collection if several must be released together; Assets has no built-in scene ownership or reference counting.

Do not unload an in-flight native-resource request as a shortcut for cancellation in this release. Its worker can finish after the cached future is canceled, leaving an unowned result. Let the work settle under controlled ownership or implement explicit late-result cleanup.

## Shut down the application-owned asset service

After producers have stopped, outstanding resource-producing jobs have settled, and dependent runtime objects have been disposed on their owning threads:

```java
try {
    Assets.clear();
} finally {
    Assets.shutdown();
}
```

Use this only when your application owns the entire shared service. A single screen should unload its own keys instead. JGL does not automatically clear or shut down Assets for you.

`clear()` releases completed cached values, clears prepared entries, and resets progress. `shutdown()` requests executor shutdown and cancels/removes unfinished cached futures; it does **not** dispose all successfully loaded values or wait for every worker to stop. A later load can recreate the executor. Clearing the cache also does not unregister loaders.

The ordering above assumes no concurrent producers or pending native loads. It is not a barrier that makes arbitrary concurrent teardown safe. Design that ownership boundary before using global cache cleanup.

Sources: [Assets](https://github.com/tehnewb/Valthorne/blob/main/src/main/java/valthorne/asset/Assets.java), [AssetLoader](https://github.com/tehnewb/Valthorne/blob/main/src/main/java/valthorne/asset/AssetLoader.java), and [AssetParameters](https://github.com/tehnewb/Valthorne/blob/main/src/main/java/valthorne/asset/AssetParameters.java).

[← Mouse and Keyboard](Mouse-and-Keyboard) · [Introduction](Home)

[← Viewport](Viewport) · [Tick →](Tick)

Use `Audio` to play effects and music. `SoundData` holds loaded content; `SoundPlayer` owns one playback voice. These examples target **1.2.4.1** and extend the [Getting Started](Getting-Started) application.

## Load and play a sound

Import `valthorne.Audio` and `valthorne.audio.SoundPlayer`. Supply a short PCM16 mono/stereo WAV at `assets/click.wav`. Add:

```java
private SoundPlayer click; // Application-owned effect voice.
```

In `init`:

```java
click = Audio.load("assets/click.wav");
click.setVolume(0.25f);
```

In the action that should make a sound, such as a click or jump handler:

```java
click.playFromStart();
```

In `dispose`:

```java
click.dispose();
```

Loading happens once; triggering reuses that player. JGL starts and stops the audio runtime. Keep audio enabled when configuring startup; it is enabled by default. Managed players update automatically, so you do not call `click.update()` each frame.

## Pause, resume, or stop

Use the matching line in each menu/button action:

```java
click.pause();
click.resume();
click.stop();
```

Pause keeps the position; resume continues from it. Stop resets to the beginning. `playFromStart()` starts a fresh playback every time. `togglePlayPause()` is useful for a single play/pause button.

## Loop music

Add `private SoundPlayer music; // Application-owned music voice.`. In `init`:

```java
music = Audio.load("assets/music/theme.ogg");
music.setVolume(0.15f);
music.setLooping(true);
music.playFromStart();
```

Add `music.dispose()` to `dispose`. The file must be Ogg **Vorbis**, not another codec in an Ogg container. Long tracks stream automatically; your application does not manually refill them.

## Change volume

In a volume-setting callback:

```java
music.setVolume(0.4f);
```

Volume is a finite value from 0 to 1; zero silences without pausing. For mute plus a slider, keep desired volume and mute in your application. Add:

```java
private float musicVolume = 0.4f; // Desired volume before mute.
private boolean musicMuted; // Application's mute preference.
```

Whenever either setting changes:

```java
music.setVolume(musicMuted ? 0f : musicVolume);
```

This avoids the release's inconsistent `mute()` plus `setVolume()` behavior; details are below. Music/effects categories are application settings, not built-in mixer groups. Apply `masterVolume * categoryVolume` to each owned player when those settings change.

## Reuse loaded content

For two effects that can overlap, import `SoundData` and add `SoundPlayer first` and `SoundPlayer second` fields with ownership comments. In `init`:

```java
SoundData effect = SoundData.load("assets/click.wav");
first = Audio.create(effect);
second = Audio.create(effect);
```

Trigger `first.playFromStart()` and `second.playFromStart()` independently. Dispose both players when finished. One player restarts itself; two players have separate playback positions and can overlap. Sharing data avoids another decode, while each player still owns native buffers and a source. For frequent effects, reuse a small bounded set of voices instead of creating one per trigger.

## Load through Assets

Import `Assets` from `valthorne.asset`, `SoundParameters`, and `CompletableFuture`. Add a `CompletableFuture<SoundData> loading` field. In `init`:

```java
loading = Assets.loadAsync(SoundParameters.fromPath("assets/music/theme.ogg", "theme"), SoundData.class);
```

In `update`, create a player after a successful completed load:

```java
if (loading != null && loading.isDone()) {
    try {
        music = Audio.create(loading.join());
        music.setVolume(0.15f);
        music.setLooping(true);
        music.playFromStart();
    } catch (CompletionException | CancellationException failure) {
        System.err.println("Music loading failed: " + failure);
    }
    loading = null;
}
```

Import `CompletionException` and `CancellationException`. This moves file/probe/decode work off the game loop; player creation still waits for native setup. Handle player-creation failures using your application's error policy. When leaving, dispose the player if present and unload the owned `"theme"` cache entry. Settle pending ownership before unloading; see [Assets](Assets).

`SoundParameters.fromBytes(bytes, name)` retains the input bytes. Keep them unchanged while loaders/streams use them. `fromClasspath(resourcePath, name)` reads bytes immediately. Names alone identify cached sound requests, so different tracks need different names. `SoundLoader` is already registered by default and produces data, not a player.

## Fade an ambient sound by distance

Import `valthorne.audio.SoundArea`. After creating your ambient player in `init`:

```java
music.setArea(SoundArea.circle(100f, 80f, 20f, 30f));
```

When the listener/player moves in `update`, publish its world position:

```java
Audio.setListenerPosition(playerX, playerY, 0f);
```

Here `playerX`/`playerY` are your game's position fields. The sound has full gain inside the 20-unit radius, fades over another 30 units, then becomes silent. Gain multiplies the configured volume. This is ambient attenuation; it does not provide directional panning.

Other shapes use the same idea:

| Shape | Factory |
| --- | --- |
| 2D rectangle | `SoundArea.rectangle(x, y, halfWidth, halfHeight, fade)` |
| 3D sphere | `SoundArea.sphere(x, y, z, radius, fade)` |
| 3D box | `SoundArea.box(x, y, z, halfWidth, halfHeight, halfDepth, fade)` |

Rectangle/box dimensions are half sizes. Two-dimensional shapes ignore Z distance. Zero fade makes a hard cutoff; coordinates must be finite and extents nonnegative. Reuse the area and change listener coordinates only when needed. `setArea(null)` removes attenuation.

## Which formats and storage modes work?

| Input | Built-in support |
| --- | --- |
| WAV | RIFF integer PCM16, little-endian, mono/stereo. Not float, PCM24, or extensible WAV. |
| Ogg Vorbis | Vorbis decoder; Ogg Opus is not supported. |
| MP3 | Java Sound plus the MP3 provider included in Valthorne's runtime dependencies. |

Names in `AudioFormat` do not guarantee decoding support: other formats have no built-in decoder. Playback accepts mono/stereo, so surround files need conversion. File detection uses content signatures, not just the extension.

`SoundData.load` streams when duration exceeds **15 seconds**, decoded PCM exceeds **8 MiB**, or metadata cannot determine duration/size. Otherwise it buffers decoded PCM. Path-backed streams avoid retaining all encoded bytes; byte-backed streams retain the array. Keep streamed files available/unchanged for reopening and seeking.

`SoundData` has no dispose method. Buffered memory is JVM-managed; release references when unused rather than calling `memFree`. Players own their native buffers and active decoders, and must be disposed. Treat shared PCM/encoded data as read-only.

`SoundSource.PathSource` and `SoundSource.BytesSource` describe where encoded content lives. `openStream` chooses `WaveSoundStream`, `OggSoundStream`, or `Mp3SoundStream` for that content; ordinary playback does not construct these implementations directly.

## Advanced: inspect or read streaming PCM

For tooling, `WaveSoundDecoder`, `OggSoundDecoder`, and `Mp3SoundDecoder` expose `probe(path)` / `probe(bytes)` returning `SoundMetadata`. `SoundDecoder.decode(bytes)` fully decodes data; use `SoundData.load` when you want automatic streaming selection.

For a manually consumed stream, import `SoundStream`, `ByteBuffer`, `ByteOrder`, and LWJGL's `BufferUtils`. In a tool/loading method, after loading streaming `data`:

```java
ByteBuffer chunk = BufferUtils.createByteBuffer(64 * 1024)
        .order(ByteOrder.nativeOrder());
try (SoundStream stream = data.openStream()) {
    int bytes = stream.read(chunk);
    // Consume the interleaved PCM bytes here.
}
```

Check `data.streaming()` first; buffered data rejects `openStream`. Reuse the buffer for repeated reads; zero means end of stream. The reader clears and prepares the buffer at position zero/limit equal to bytes produced, so do not flip again. OGG requires a direct writable buffer. You own this manually opened stream; a player's stream is separately owned by that player.

## Advanced: transport and release caveats

- `setCurrentTime(seconds)` seeks; `setProgress(value)` uses **0–1**. Validate finite user input. Stream seeking rebuilds decoder/buffer state; MP3 seeks discard decoded PCM from the start, so avoid seeking every frame.
- Exact-end buffered seeking can set OpenAL's invalid-value error ([#33](https://github.com/tehnewb/Valthorne/issues/33)). Keep a slider's maximum at `Math.max(0f, duration - 1f / sampleRate)`; use `stop()` to end playback.
- `setPlaybackSpeed`/`setPitch` change speed and pitch together, clamped to 0.1–8. They are not pitch-preserving time stretching.
- Buffered natural completion can reset time/progress to zero and make `isFinished()` false ([#30](https://github.com/tehnewb/Valthorne/issues/30)). If your application owns all starts/stops, observe `isStopped()` with an armed completion flag; initial/manual stops do not prove completion.
- `mute()` followed by `setVolume()` can become audible while still reporting muted ([#31](https://github.com/tehnewb/Valthorne/issues/31)). Use the explicit application mute setting above.
- AAC ADTS may be misdetected as MP3 ([#32](https://github.com/tehnewb/Valthorne/issues/32)); it is not a supported codec here.

Most player controls/getters wait for audio-thread work. Sample diagnostics sparingly. `Audio.sync` batches commands and waits; `Audio.run` queues without waiting; `Audio.call` returns a result after waiting. Keep callbacks short and avoid cross-thread waits that depend on each other.

Use managed `Audio.load`, `Audio.create`, or `SoundData.asSoundPlayer`. Direct player construction requires a current native context and does not register automatically. `unregister` only removes updates; it is not disposal. `Audio.destroy` schedules disposal asynchronously, while `player.dispose()` waits and is idempotent.

Audio startup, unsupported/malformed files, and native player creation can fail; preserve/report causes and release partial allocations. `Audio.init`/`dispose` are package-private; JGL owns their lifecycle. `audioEnabled(false)` skips eager startup but later audio calls can start the runtime. Device selection, voice limits, and output quality depend on the backend; the wrapper provides no device chooser or source-budget query.

[Audio source](https://github.com/tehnewb/Valthorne/blob/main/src/main/java/valthorne/Audio.java) · [Audio package](https://github.com/tehnewb/Valthorne/tree/main/src/main/java/valthorne/audio)

[← Viewport](Viewport) · [Tick →](Tick)

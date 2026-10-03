[← Fonts](Fonts) · [Introduction →](Home)

An animation chooses which image to draw. Create it once in `init()`, advance it in `update(delta)`, and draw it inside a texture batch in `render()`.

Start with the `MyGame` class from [Getting Started](Getting-Started#3-create-the-application). The examples below show exactly where each addition belongs. They target Valthorne **1.0.0.0**; see the [animation source package](https://github.com/tehnewb/Valthorne/tree/main/src/main/java/valthorne/graphics/animation) for the complete API.

## Animate a sprite sheet

Download [the example assets](https://raw.githubusercontent.com/wiki/tehnewb/Valthorne/examples/animation-example.zip), then extract the `assets` folder into your project's working directory. The original sheet contains four 32 × 32 frames in one row:

![Four animation frames](https://raw.githubusercontent.com/wiki/tehnewb/Valthorne/images/animation-sheet.png)

Add these imports to `MyGame`:

```java
import valthorne.graphics.animation.Animation;
import valthorne.graphics.animation.AnimationAdapter;
import valthorne.graphics.animation.AnimationUtility;
import valthorne.graphics.animation.PlaybackMode;
import valthorne.graphics.texture.Texture;
import valthorne.graphics.texture.TextureBatch;
import valthorne.graphics.texture.TextureRegion;
import valthorne.graphics.texture.TextureUtility;
```

Add these fields inside the class, above its methods:

```java
private Texture sheet; // Owns the sprite sheet's GPU texture.
private TextureBatch batch; // Collects frame drawing commands.
private Animation animation; // Tracks the current frame and playback time.
private boolean animationFinished; // Receives the optional finish callback.
```

Add this to `init()`:

```java
sheet = new Texture("assets/animation/pulse.png");
batch = new TextureBatch(100);
TextureRegion[][] frames = TextureUtility.split(sheet, 1, 4);
animation = AnimationUtility.fromRegions(PlaybackMode.FORWARD, 0.8f, frames[0]);
animation.loopCount(-1);
animation.restart();
```

`split(sheet, 1, 4)` means **one row, four columns**. The `0.8f` is the total duration of the four-frame forward sequence: each frame lasts 0.2 seconds. `loopCount(-1)` repeats indefinitely. A new animation does not loop automatically.

Add this to `update(float delta)`:

```java
animation.update(delta);
```

Replace the body of `render()` with:

```java
Window.clear(Color.NAVY);
batch.begin();
animation.draw(batch, 24f, 80f, 96f, 96f);
batch.end();
```

This draws the selected 32 × 32 frame at 96 × 96 units in the batch's coordinate system. Drawing does not advance playback; keep the update call in `update()`.

Add this to `dispose()`:

```java
batch.dispose();
sheet.dispose();
```

The sheet owns the texture. Regions and the animation borrow it; neither needs separate disposal. Keep the sheet alive while any animation uses its frames.

Here is a capture of those drawing statements running through Valthorne's renderer:

![Actual rendered animation](https://raw.githubusercontent.com/wiki/tehnewb/Valthorne/images/animation.gif)

## Change playback

Run each recipe once when an action occurs, rather than on every update. Restarting every frame prevents the animation from advancing.

For a repeating reverse animation:

```java
animation.setPlaybackMode(PlaybackMode.REVERSE);
animation.loopCount(-1);
animation.restart();
```

`restart()` selects the last frame for reverse playback. Simply changing the mode leaves the existing frame selected.

For a repeating ping-pong animation:

```java
animation.setPlaybackMode(PlaybackMode.BIDIRECTIONAL);
animation.loopCount(-1);
animation.restart();
```

Four frames play `0 → 1 → 2 → 3 → 2 → 1 → 0 → …`. Endpoints are not duplicated, so `getDuration()` still describes the forward sequence, not the full ping-pong cycle.

For a forward animation that plays once:

```java
animation.setPlaybackMode(PlaybackMode.FORWARD);
animation.playOnce();
animation.restart();
```

It stays on the last frame when finished. For a reverse one-shot, use `REVERSE` in the same recipe; it finishes on frame zero. `playOnce()` configures looping; `restart()` starts the playback from its beginning.

To restore indefinite looping after a one-shot:

```java
animation.loopCount(-1);
animation.restart();
```

Use `loopCount(-1)` here: merely enabling looping retains the one-shot's zero loop limit.

## Pause, resume, and speed

Pause without changing the displayed frame:

```java
animation.pause();
```

Resume from that frame:

```java
animation.play();
```

Start again from the mode's beginning:

```java
animation.restart();
```

Change speed without rebuilding the frames:

```java
animation.setSpeed(2f);
```

`1f` is normal speed, `0.5f` is half speed, and `2f` is double speed. Use finite positive values. Direction comes from the playback mode.

`stop()` pauses and resets the frame. `reset()` resets timing and the starting frame but preserves the paused state. Hiding the animation with `setVisible(false)` also stops its updates until shown again.

## Give frames different durations

Instead of the original animation assignment in `init()`, use:

```java
animation = AnimationUtility.fromRegions(PlaybackMode.FORWARD, new float[]{0.1f, 0.1f, 0.3f, 0.1f}, frames[0]);
```

Keep the following `loopCount(-1)` and `restart()` calls. This overload takes **one duration per frame**, in seconds. There must be exactly four durations for these four regions. Use non-null frames and finite, strictly positive durations.

## React when a one-shot finishes

Add this after the animation is created in `init()`:

```java
animation.listener(new AnimationAdapter() {
    @Override
    public void onFinished(Animation completed) {
        animationFinished = true;
    }
});
```

Before starting each one-shot, clear the flag:

```java
animationFinished = false;
animation.setPlaybackMode(PlaybackMode.FORWARD);
animation.playOnce();
animation.restart();
```

The callback runs during `animation.update(delta)` on the calling thread. Read the flag afterward to choose the next action. `AnimationAdapter` also supports `onFrameChanged(Animation, int, int)` and `onLoop(Animation, int)`; override only the callbacks you need. Avoid replacing or mutating the frames from a callback.

For polling, `isFinished()`, `isPaused()`, and `getCurrentIndex()` provide playback state. `getFrames()` exposes the animation's actual frame array, so treat it as borrowed state rather than editing it during playback.

## Choose a pose or placement

To hold frame two, run this once after initialization:

```java
animation.setFrame(2);
animation.pause();
```

For a paused preview at 0.35 seconds into the original forward sequence:

```java
animation.setPlaybackMode(PlaybackMode.FORWARD);
animation.time(0.35f);
animation.pause();
```

For placement stored on the animation, run this once after initialization:

```java
animation.setBounds(24f, 80f, 96f, 96f);
animation.setRotation(15f);
```

Then the existing draw call uses those stored bounds and adds the rotation. `getWidth()` and `getHeight()` still return the current frame's source dimensions, not the displayed bounds.

## Share images, keep playback independent

Inside `init()`, after creating the original animation:

```java
Animation secondPlayer = new Animation(PlaybackMode.FORWARD, animation.getFrames());
secondPlayer.loopCount(-1);
secondPlayer.restart();
```

Each `Animation` has its own playback state. These two players share frame definitions and the same sheet. Store `secondPlayer` in a field if you need it later, update both players, and draw them at different positions. Keep the shared array unchanged and dispose the sheet once, after both players are done.

## Release limitations

In 1.0.0.0, a large update advances at most one positive-duration frame ([#51](https://github.com/tehnewb/Valthorne/issues/51)). Normal small frame updates work, but stalls can make animation lag; do not rely on this release for precise large-delta catch-up.

Reverse timeline seeking has inconsistent timing ([#52](https://github.com/tehnewb/Valthorne/issues/52)); the reverse recipe above uses `restart()` instead. A non-looping `BIDIRECTIONAL` animation finishes before its return trip ([#53](https://github.com/tehnewb/Valthorne/issues/53)), so use ping-pong with indefinite looping. All-zero looping durations can hang an update ([#54](https://github.com/tehnewb/Valthorne/issues/54)); always use positive durations.

[← Fonts](Fonts) · [Introduction →](Home)

[Animation package](https://github.com/tehnewb/Valthorne/tree/main/src/main/java/valthorne/graphics/animation)

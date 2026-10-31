[← Textures and Sprites](Textures-and-Sprites) · [Shaders →](Shaders)

A particle effect draws many small images that move, change appearance, and disappear. `ParticleSystem` manages those particles; its `ParticleEmitter` controls how new ones are created. You configure the effect once, update it each frame, and draw it when needed.

These examples target **Valthorne 1.4.5.0** and extend the `MyGame` skeleton from [Getting Started](Getting-Started#3-create-the-application). Complete the first recipe, then try the optional changes below.

## Create a small rising effect

Place a small **white, vertically symmetric dot with a transparent background** at `assets/particle.png`, relative to your game's launch directory. White lets the emitter's color determine the particle's appearance. [Textures and Sprites](Textures-and-Sprites) explains image loading and texture ownership; [Assets](Assets) covers packaged or asynchronous loading.

Add these imports to `MyGame.java`:

```java
import valthorne.graphics.particle.ParticleSystem;
import valthorne.graphics.texture.Texture;
import static org.lwjgl.opengl.GL13.GL_TEXTURE0;
import static org.lwjgl.opengl.GL13.glActiveTexture;
```

Add these fields before the methods:

```java
private Texture particleTexture; // Shared image owned by this application.
private ParticleSystem particles; // Effect borrowing particleTexture.
```

Put this in `init()`:

```java
particleTexture = new Texture("assets/particle.png");
particles = new ParticleSystem(particleTexture, 512);
particles.setPosition(200f, 120f);
particles.getEmitter()
        .setEmissionRate(60f)
        .setLifetime(0.4f, 0.8f)
        .setVelocity(30f, 60f)
        .setAngleDeg(80f, 100f)
        .setGravity(0f, -40f)
        .setBaseSize(8f, 8f)
        .setStartEndScale(1f, 0f);
```

Create both resources in `init()`, after OpenGL is available. The system reserves room for **512 live particles** and reuses pooled particle objects. It borrows the texture and does not create an image for each particle.

This effect emits 60 particles per second. Each starts near an upward direction, lives for 0.4–0.8 seconds, and shrinks from its full 8 × 8 size to zero. The default colors also fade from opaque white to transparent white.

Put this in `update(float delta)`:

```java
particles.update(delta);
```

`delta` is elapsed time in seconds. Updates accumulate emission, spawn particles, advance their movement and appearance, and recycle particles whose lifetime has ended. JGL does not update this system automatically. Use positive, finite frame times; an update with zero or negative delta does nothing.

Replace the body of `render()` with:

```java
Window.clear(Color.NAVY);
glActiveTexture(GL_TEXTURE0);
particles.draw();
```

Keep the skeleton's `Window` and `Color` imports. The particle renderer expects texture unit zero in this release ([issue #41](https://github.com/tehnewb/Valthorne/issues/41)); the explicit selection keeps its image binding correct after other rendering code. JGL's default window setup enables standard alpha blending.

`draw()` uses its own shader and draw call. If you also draw sprites, finish their `batch.end()` before drawing particles. Drawing particles afterward places them over earlier images. Apply your [Camera](Camera) projection and [Viewport](Viewport) before drawing.

With the default projection, `(0, 0)` is the bottom-left and Y increases upward. Particle positions use the current projection, but their displayed width and height default to **framebuffer pixels**, even when the camera zooms. The size section below explains scaling them for a logical game area.

Put this in `dispose()`:

```java
particles.dispose();
particleTexture.dispose();
```

Dispose the system while OpenGL still exists, then release the texture through its owner. System disposal releases its shader, vertex array, and GPU buffer; it does not dispose the borrowed image. Keep that image alive while any effect uses it. Do not update or draw a disposed system; use `clear()` for reuse instead.

## Make a one-shot burst

For an effect that waits for a trigger, add this after the first recipe's emitter configuration in `init()`:

```java
particles.getEmitter().setEmissionRate(0f);
```

When an impact or other game event occurs, call:

```java
particles.burst(40, 0f);
```

This queues 40 particles for the **next positive update**. A zero spread means all are requested together at that update; calling `burst` alone does not spawn them immediately. Keep updating and drawing until the particles have expired. Trigger the call once per event, rather than on every frame while an input remains held.

To release the burst over a short interval instead, use this alternative:

```java
particles.burst(40, 0.2f);
```

The spread is in seconds. Emission accumulates fractional particle counts across updates. `burst(40)` uses a default spread of 0.1 seconds. Continuous emission and bursts can run together.

Queued bursts use the system's position and emitter configuration when particles actually spawn. Repeated `burst` calls add to the same queue and replace its release rate; they do not create independent scheduled effects. Keep the emitter at the intended position while the queued burst is being released.

### Emit immediately at a separate position

For several impacts at different positions in one frame, use this instead of a queued burst:

```java
int spawned = particles.emitAt(320f, 180f, 40);
```

`emitAt` spawns immediately using the current emitter configuration and returns the actual number added. The system's normal emitter position is restored afterward. Already spawned particles keep their own positions, so separate calls can share one system without sharing an impact origin. Check `spawned` if gameplay needs to know whether capacity was available.

The capacity limits all live particles together. When the system is full, extra requests are dropped; they do not grow the storage or wait indefinitely for a slot. Choose capacity from the expected rate, lifetime, and overlapping bursts, then reuse the system.

## Follow a moving source

To move the emitter with a player, add this **before** `particles.update(delta)` in `update`. Here `playerX` and `playerY` mean your game's current player coordinates:

```java
particles.setPosition(playerX, playerY);
```

New particles start at that position plus their spawn offset. Existing particles keep their own world positions, producing a trail as the source moves. Changing the emitter position does not teleport the particles already alive.

## Change movement and appearance

Emitter settings are reusable configuration. Apply these recipes during initialization or when the effect changes, rather than allocating new systems and colors each frame.

### Spread sparks in every direction

Replace the first effect's velocity and angle settings with:

```java
particles.getEmitter()
        .setVelocity(80f, 140f)
        .setAngleDeg(0f, 360f)
        .setGravity(0f, -200f)
        .setWind(20f, 0f);
```

Velocity specifies a **speed range**, not X/Y components. Direction is a degree range: zero points right and 90 points up with the default projection. Gravity and wind are accelerations in drawing units per second squared. In 1.4.5.0, gravity uses only its Y argument and wind uses only its X argument.

Lifetime, initial velocity, size, scale endpoints, rotation settings, and colors are captured by each particle when it spawns. Changes to those settings affect future particles. Gravity and wind are read during each update, so changing them also affects particles already alive.

### Fade orange into transparent red

Add this to the emitter configuration in `init()`:

```java
particles.getEmitter().setStartEndColor(new Color(1f, 0.6f, 0.1f, 1f), new Color(1f, 0f, 0f, 0f));
```

Color channels range from zero to one. The system interpolates between the endpoints over each particle's lifetime and multiplies the sampled image by that color. Alpha zero makes the endpoint transparent. This setter copies the colors, so later changes to the supplied objects do not alter the configuration.

![Looping native capture of forty orange sparks spreading, falling, shrinking, and fading.](https://raw.githubusercontent.com/wiki/tehnewb/Valthorne/images/particle-burst.gif)

This two-second capture combines the one-shot burst of 40 particles with the all-direction sparks and orange-to-red color settings above. It uses the first recipe's lifetime, size, and shrinking scale, with continuous emission disabled. The effect is centered in the capture and uses a [white dot texture](https://raw.githubusercontent.com/wiki/tehnewb/Valthorne/images/example-particle.png). Frames come from Valthorne 1.4.5.0 updates at 1/30 second; particle paths vary randomly.

### Stretch and rotate

For thin spinning streaks, add this during setup:

```java
particles.getEmitter()
        .setBaseSize(4f, 16f)
        .setStartEndScale(1f, 0.2f)
        .setStartEndRotation(0f, 360f)
        .setRotationSpeed(-120f, 120f);
```

Base width and height are multiplied by the particle's interpolated scale. Despite its name, `setStartEndRotation` chooses a range of **initial** angles; it does not interpolate toward a final angle. Rotation speed is degrees per second. Positive rotation is counterclockwise with the default Y-up projection.

### Spawn across an area

To start particles anywhere inside a circle around the emitter, add:

```java
particles.getEmitter().setSpawnCircle(12f, false);
```

The radius uses drawing units. Set the second argument to `true` to spawn only on the circle's edge. This changes starting positions, not velocity directions. Use `setSpawnPoint()` to return to a single point, or `setSpawnBox(20f, 8f)` for a rectangle whose arguments are half-width and half-height.

For a line or another available shape, import its distributor and assign it through `setShape`. For example, add `import valthorne.graphics.particle.LineSpawnDistributor;` and use during setup:

```java
particles.getEmitter().setShape(new LineSpawnDistributor(-20f, 0f, 20f, 0f));
```

These coordinates are offsets from the emitter. Other distributors support rings, rectangle edges, cones, radial offsets, and spirals. They choose spawn offsets; the emitter's angle range still determines initial motion. Configure a shape once and reuse it.

## Stop, clear, and reuse

To stop continuous emission while existing particles finish, call:

```java
particles.getEmitter().setEmissionRate(0f);
```

Continue `update(delta)` and `draw()`. A queued burst still runs; zero continuous emission does not cancel it. You can inspect the remaining work with:

```java
boolean finished = particles.getActiveCount() == 0 && particles.getBurstRemaining() == 0;
```

This reports a finished effect only after continuous emission has been stopped. Use it when deciding whether a one-shot effect has completed.

To remove the current effect immediately, call:

```java
particles.clear();
```

`clear()` returns live particles to the pool and clears the burst queue and timing accumulators. It preserves emitter settings, including the continuous emission rate. If you want it to stay empty, stop continuous emission first. To reuse it later, move it and trigger another `burst` or `emitAt`, or restore a positive emission rate. Reuse does not require disposing or recreating the system.

You normally do not need to manage `Particle` objects yourself. If you inspect one through `getActiveParticle`, treat it as a borrowed pooled handle: after expiration or `clear()`, the same object may represent a different particle. Active indices can also change as particles expire.

## Match particle size to your view

The system's default size scale is one framebuffer pixel per configured width/height unit. For a logical view, supply the physical viewport-to-world ratio before drawing. Here `viewportPixelWidth`, `viewportPixelHeight`, `viewWidth`, and `viewHeight` mean your current drawable viewport and visible world dimensions:

```java
particles.setSizeScale(viewportPixelWidth / viewWidth, viewportPixelHeight / viewHeight);
```

Use positive finite dimensions, with world dimensions stored as floats to avoid integer division. Recalculate after viewport or zoom changes. Use the drawable viewport dimensions after letterboxing, rather than the entire window. Leave the scale at one for particles whose size should stay fixed on screen. See [Camera](Camera) and [Viewport](Viewport) for those view calculations.

### Draw soft dots without sampling the image

As an optional appearance change, add this during setup:

```java
particles.setDiscSoftness(0.5f);
```

The renderer then creates discs from the particle's color instead of sampling its image. Zero gives a crisp edge; one gives a softer falloff. Use `setDiscSoftness(-1f)` to return to image rendering. The system still requires a valid texture in its constructor, and that borrowed texture still needs normal owner cleanup.

## If the effect looks wrong

- Update the system as well as drawing it. A queued burst needs a positive update before anything appears.
- Check position, lifetime, size, alpha, and available capacity. Zero lifetime removes a particle at its next update.
- Finish sprite batches before drawing particles, use texture unit zero, and keep normal alpha blending enabled.
- Use a symmetric particle image in this release. Its renderer flips image V coordinates relative to the default texture loading convention, so asymmetric images appear vertically reversed compared with sprites ([issue #42](https://github.com/tehnewb/Valthorne/issues/42)).
- Set up the projection before drawing, and remember that particle centers use world coordinates while default particle sizes use pixels.
- A very large update can age newly spawned particles past their lifetime immediately. Keep normal frame times; this simulation is intended for small per-frame steps.

Texture regions are an advanced option through the emitter's `setRegion(left, top, right, bottom)`: its last two arguments are **edges**, not width and height, and they select one image rectangle for the whole system. Prefer a dedicated symmetric particle texture for the first effect.

Rendering limits change what appears: `setRenderInterval` skips draws between intervals, so a frame cleared during a skipped draw has no particles. `setMaxDrawPerFrame` draws rotating subsets of the live particles. These options do not cache a complete effect or reduce simulation work; leave their defaults while learning the system.

[Particle package](https://github.com/tehnewb/Valthorne/tree/main/src/main/java/valthorne/graphics/particle)

[← Textures and Sprites](Textures-and-Sprites) · [Shaders →](Shaders)

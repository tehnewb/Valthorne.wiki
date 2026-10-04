[← StateMachine](StateMachine) · [Introduction →](Home)
Create a shape, attach a body, and advance the simulation. `Physics2D` keeps the original geometry synchronized, so your renderer draws the same object every frame.

This page covers the new Jolt **2D** source at [`f4f21e3`](https://github.com/tehnewb/Valthorne/tree/f4f21e3480185ab8a70c480bdb0c31c260b727f3). As checked on October 4, 2026, Maven Central has no `1.0.0.3` artifact, and the published `1.0.0.0` and `2.4.0` artifacts do not contain this 2D API. Do not substitute either release for these examples.

The [downloadable playground](https://raw.githubusercontent.com/wiki/tehnewb/Valthorne/examples/valthorne-physics-examples.zip) includes the tracked library source from that commit, the Gradle wrapper and a small interactive playground. Install JDK 25, extract the whole archive, and run `.\gradlew.bat run` on Windows or `./gradlew run` elsewhere. The first build needs internet access for Gradle and dependencies. The included composite build resolves Valthorne to the bundled source. Space launches the cyan ball; R resets the scene. Native execution and rendering were checked on Windows; macOS runs include `-XstartOnFirstThread`.

![Jolt 2D playground: a falling ball and box, a pivoted pendulum, and a pinned soft panel above a static floor.](https://raw.githubusercontent.com/wiki/tehnewb/Valthorne/images/physics-playground.png)

A frame captured from the running example: cyan ball, orange box, blue pendulum, pink soft panel, and gray floor.

## Start with a falling ball

This complete headless example needs no graphics or audio context. Create the world once for a scene, rather than once per frame. Here `step()` advances one fixed tick; a real application normally calls `update(deltaSeconds)` once per frame.

```java
import valthorne.math.geometry.Circle;
import valthorne.math.geometry.Rectangle;
import valthorne.math.physics.MotionType2D;
import valthorne.math.physics.Physics2D;
import valthorne.math.physics.PhysicsWorldSettings2D;
import valthorne.math.physics.RigidBody2D;

/**
 * Runs a small pixel-based scene without creating a rendering context.
 * The coordinator owns native resources and synchronizes the original circle.
 */
public final class FallingBall {
    /**
     * Simulates three seconds and prints the circle's current pixel position.
     * @param args unused command-line arguments
     */
    public static void main(String[] args) {
        /*
         * Fixed stepping makes this console example independent of frame timing.
         */
        try (Physics2D physics = new Physics2D(new PhysicsWorldSettings2D().pixelsYDown(true))) {
            Circle circle = new Circle(100, 80, 24);
            RigidBody2D ball = physics.rigid(circle)
                    .restitution(0.6f)
                    .friction(0.3f);
            physics.rigid(new Rectangle(0, 500, 800, 32))
                    .motion(MotionType2D.STATIC);
            for (int tick = 0; tick < 180; tick++) physics.step();
            System.out.println(ball.getPosition().asPixels());
            System.out.println("Circle corner: " + circle.getX() + ", " + circle.getY());
        }
    }
}
```

`Circle(x, y, radius)` uses its bounding-box corner, so the initial body center above is `(124, 104)` pixels. Rectangles also use their corner. Body positions and `asPixels()` describe the **center**, not that corner.

## Use the same shape when drawing

In an application, keep the coordinator, circle and renderer as scene fields. Create them in `init`, run the following in `update`, draw in `render`, and close them in `dispose`. The download shows that complete lifecycle in `PhysicsPlayground` and `PhysicsScene`.

```java
physics.update(deltaSeconds);
```

After the update, draw the original `circle` using the [BGFX shape renderer](Shapes-‐-BGFX), or your existing shape renderer. No manual position copying is needed. `update` uses fixed steps and interpolates geometry between captured poses; interpolation can make rendering trail the current simulated pose by one tick.

`pixelsYDown(true)` configures physics-to-geometry conversion, not your renderer. The playground uses a reusable identity view and `Matrix4f.setOrtho(0, 960, 600, 0, -1, 1)` projection passed to `renderer.begin(view, projection, false)`. This puts the origin at the top left and the floor at the bottom. Use a matching Y-down projection in your renderer, or keep the default Y-up mapping throughout.

For a label, camera or particle emitter, reuse a destination vector:

```java
Vector2f screenPosition = new Vector2f(); // Create once with the scene.
ball.getInterpolatedPosition(screenPosition)
        .asPixels();
```

Add `import org.joml.Vector2f;` when using these snippets. Allocate `screenPosition` once; repeat only the second line during frames. Without `asPixels()`, the destination receives world meters. The returned vector is reused storage: copy its values if you need a lasting snapshot.

## Keep units clear

| Value | Units |
| --- | --- |
| Shapes passed to `physics.rigid` or `physics.soft` | Pixels |
| Default scale | 64 pixels per meter |
| Gravity, body velocity | Meters per second squared, meters per second |
| Force, impulse, mass | Newtons, kilogram meters per second, kilograms |
| `setTransform`, queries, joint anchors | World meters |
| Body rotation and angular velocity | Radians, radians per second |
| Geometry rotation | Degrees |

Native simulation is always Y-up. `pixelsYDown(true)` maps it to a downward screen Y: positive vertical velocity moves upward on screen. It does not reverse the default gravity `(0, -9.81)`.

Configure the mapping before creating the world:

```java
PhysicsWorldSettings2D settings = new PhysicsWorldSettings2D()
        .pixelsPerMeter(100)
        .pixelOrigin(0, 600)
        .pixelsYDown(true);
try (Physics2D mapped = new Physics2D(settings)) {
    Vector2f worldPoint = mapped.world().toWorld(200, 400, new Vector2f());
    System.out.println(worldPoint); // (2, 2) meters.
}
```

Settings are copied during construction. `world.pixelOrigin(x, y)` can later change the render origin without moving bodies. Length conversion (`toMeters`, `toPixels`) ignores that origin.

## Move a body

Set a velocity for deliberate motion, or apply one impulse for a jump or impact. These calls go on a live **dynamic** body:

```java
ball.setLinearVelocity(2, 0); // Rightward at 2 meters per second.
ball.addImpulse(0, 5); // One upward push; gravity continues acting.
```

Setting velocity replaces both components. Preserve vertical velocity when steering horizontally:

```java
Vector2f velocity = new Vector2f(); // Create once with the scene.
ball.getLinearVelocity(velocity);
ball.setLinearVelocity(3, velocity.y);
```

Move instantly with `setTransformPixels(centerX, centerY, radians)`. This updates captured poses and avoids interpolation through the old location:

```java
ball.setTransformPixels(240, 120, 0);
ball.setLinearVelocity(0, 0);
ball.syncGeometry();
```

Do not resize an attached rigid shape: collision dimensions are captured at creation. Close its body and recreate it after changing the outline. To deliberately reposition the original geometry, call `body.setTransformFromGeometry()` afterward; ordinary shape setters do not command the solver.

## Add configuration only when needed

`physics.rigid(shape)` gives a one-kilogram dynamic body. Use the world's geometry-backed settings when you need mass, locked rotation, sensors, damping or continuous collision detection:

```java
Rectangle playerShape = new Rectangle(320, 100, 48, 96);
BodySettings2D playerSettings = physics.world()
        .bodySettings(playerShape)
        .mass(75)
        .fixedRotation(true)
        .continuous(true);
RigidBody2D player = physics.world()
        .createBody(playerSettings);
```

Import `BodySettings2D` for this configuration. `world.bodySettings(shape)` retains pixel geometry and automatic synchronization. `BodySettings2D.fromGeometry(shape)` instead treats geometry as **meters**; it is not a replacement for the pixel factory above.

For a graphics-free body, import `BodySettings2D` and `CollisionShape2D` and use a collision descriptor:

```java
BodySettings2D crateSettings = new BodySettings2D(CollisionShape2D.box(1, 1))
        .position(4, 3)
        .mass(2);
RigidBody2D crate = physics.world()
        .createBody(crateSettings);
```

Those dimensions and the position are world meters; no render shape is attached. Box dimensions are full width and height. Polygon descriptors require ordered convex, nondegenerate vertices; concave outlines need decomposition outside this API. Geometry-backed bodies support circles, rectangles, rounded rectangles, triangles and convex polygons. Rounded rectangles use their captured polygonal perimeter.

## Choose one stepping approach

Use `physics.update(deltaSeconds)` for ordinary frame-driven scenes. Defaults are a 1/60-second step and at most eight catch-up steps per update. A long stall drops excess whole steps; `world.getDroppedTime()` reports discarded seconds. Pausing can simply skip updates.

For continuous thrust or fixed-tick gameplay, own the fixed tick and call `step()` exactly once per tick. Jolt clears forces after each native step, so calling `addForce` once before a multi-step `update` does **not** sustain it through every catch-up tick:

```java
for (int tick = 0; tick < 60; tick++) {
    ball.addForce(4, 0);
    physics.step();
}
```

The loop is a one-second console recipe, not a loop to run every render frame. In a game, your fixed scheduler supplies those ticks. `step()` writes current geometry and does not consume the frame accumulator. Avoid mixing both stepping entry points for the same clock.

## Make a moving platform

A kinematic body follows commanded motion rather than gravity. Its motion can push dynamic bodies:

```java
Rectangle platformShape = new Rectangle(40, 350, 160, 20);
RigidBody2D platform = physics.rigid(platformShape)
        .motion(MotionType2D.KINEMATIC);
float seconds = physics.world()
        .getFixedTimeStep();
platform.moveKinematic(platform.getX() + seconds, platform.getY(), 0, seconds);
physics.step();
platform.setLinearVelocity(0, 0);
```

This moves right at one meter per second for one tick. `moveKinematic` sets the velocity needed to reach a target during the supplied duration; it does not advance time or automatically stop afterward. Repeat a target per fixed tick or stop the velocity explicitly. Prefer creating a body in its intended mode. Bodies initially created static cannot later become moving; initially kinematic bodies cannot later become dynamic.

## React to collisions

Import `ContactType2D`. Compare handles so callback order does not matter:

```java
physics.world()
        .addContactListener(event -> {
    if (event.getType() != ContactType2D.BEGIN) return;
    if (event.getFirstBody() == ball || event.getSecondBody() == ball)
        System.out.println("Ball contact began");
});
```

Listeners run on the world-owning thread after each fixed step. `BEGIN`, `PERSIST` and `END` describe Jolt's contact cache; `END` can also happen when bodies sleep, so it is not a guaranteed geometric separation notification. Sensors generate transitions without collision response. Create one with `world.bodySettings(sensorShape).motion(MotionType2D.STATIC).sensor(true)`.

The event object is borrowed and reused. Read it during the callback, or use `event.copy()` when intentionally retaining an event. `END` may reference a destroyed handle; check `isDestroyed()` before accessing native body state. Listeners may alter bodies and joints, but must not recursively step, clear or close the world during delivery. Remove a persistent listener when its owner no longer needs it.

## Query the scene

Queries accept world meters. Convert a screen point before picking. Allocate the output array and vector once when picking repeatedly:

```java
Vector2f mouseWorld = physics.world()
        .toWorld(240, 120, new Vector2f());
RigidBody2D[] picked = new RigidBody2D[8];
int count = physics.world()
        .queryPoint(mouseWorld.x, mouseWorld.y, picked);
for (int index = 0; index < Math.min(count, picked.length); index++)
    System.out.println(picked[index].getMotionType());
```

`queryPoint` checks supported rigid outlines. `queryBounds(minX, minY, maxX, maxY, output)` returns conservative rigid AABB candidates, useful before a more precise check. Both report the total match count even when the output fills; clamp traversal as above. Slots beyond the number written may still contain older results. Sensors participate, and order is unspecified.

Import `PhysicsRayHit2D` for a closest-hit segment:

```java
PhysicsRayHit2D hit = new PhysicsRayHit2D(); // Reuse across casts.
if (physics.world().raycast(0, 0, 12, 0, hit))
    System.out.println("Hit at " + hit.getX() + ", " + hit.getY());
```

The hit location is meters and its fraction runs from segment start to end. A miss clears the destination. A saved result's body may later be destroyed. These query APIs enumerate rigid bodies, including sensors; they do not return soft meshes.

## Hang a pendulum

Import `PhysicsJoint2D`. A pivot holds a shared anchor while allowing rotation. Joint anchors use **world** coordinates, so an anchor body's `getX()` and `getY()` are convenient:

```java
RigidBody2D anchor = physics.rigid(new Circle(492, 92, 8))
        .motion(MotionType2D.STATIC);
RigidBody2D pendulum = physics.rigid(new Rectangle(480, 100, 40, 200));
PhysicsJoint2D hinge = physics.world()
        .createPivotJoint(anchor, pendulum, anchor.getX(), anchor.getY());
pendulum.addAngularImpulse(0.5f);
```

As an alternative to that hinge, a distance joint can keep two body-local attachment points between minimum and maximum meter distances:

```java
hinge.close();
PhysicsJoint2D rope = physics.world()
        .createDistanceJoint(anchor, pendulum, anchor.getX(), anchor.getY(), pendulum.getX(), pendulum.getY(), 1, 2);
rope.close();
```

At least one attached body must be dynamic. Connected bodies still collide, so choose non-overlapping anchor geometry. Close a joint to remove it early. Closing either body automatically destroys its joints; closing the world destroys all remaining joints and bodies.

## Add a deformable panel

Import `Polygon` and `SoftBody2D`. This convex four-corner mesh is pinned along its top edge:

```java
Polygon clothShape = new Polygon(new Vector2f(600, 80), new Vector2f(760, 80),
        new Vector2f(760, 240), new Vector2f(600, 240));
SoftBody2D cloth = physics.soft(clothShape)
        .mass(2)
        .compliance(0.01f)
        .friction(0.5f)
        .pin(0, true)
        .pin(1, true);
physics.update(1f / 60f);
```

Smaller compliance makes edges stiffer; zero requests inextensible edges. Pin indices follow the original perimeter; the final internal vertex is the center. Rendering reads the shape's updated `points()` perimeter, not a circle's original radius or a rectangle's original dimensions. Do not edit attached soft geometry or replace its vertices.

Soft bodies are planar deformable meshes, with dynamic and static modes; kinematic motion is unsupported. They collide with rigid geometry, but not other soft bodies. Circles receive extra edge/corner coverage; other rigid shapes use native vertex-sampled contacts. Rigid contact listeners, point/bounds queries and raycasts do not enumerate soft meshes. This is not volumetric pressure or out-of-plane cloth simulation.

## Finish the scene

Close the coordinator once when leaving the scene. It owns the world, all bodies, joints and native simulation resources. `ball.close()` or `cloth.close()` removes an individual body early. Shape objects are retained for synchronization and are not GPU resources themselves; your renderer has its own lifecycle.

All world access belongs to the thread that created it, even with native workers configured. Keep gameplay, queries and cleanup on that thread. Closing is idempotent; other operations on destroyed body handles fail. Shared Jolt runtime initialization stays loaded for later worlds.

Defaults are sufficient for the small examples. Configure body, pair, contact and listener-event capacities before building a larger scene. Capacity exhaustion fails the world rather than silently accepting a partial step; dispose it and create a suitably sized world. Do not continue using a failed world.



The 17 Java examples were compiled and run against the pinned source, with 51 native behavior assertions. The playground was also rendered and checked on Windows. See the [physics source](https://github.com/tehnewb/Valthorne/tree/f4f21e3480185ab8a70c480bdb0c31c260b727f3/src/main/java/valthorne/math/physics) for implementation details.

---

[← StateMachine](StateMachine) · [Introduction →](Home)

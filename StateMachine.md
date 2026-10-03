[← PropertySet](PropertySet) · [Introduction →](Home)
Use a state machine when an actor should have one active behavior at a time: idle, running, attacking, or dead. Define the behaviors and transition rules once, start a state, and call `update(delta)` from your game loop.

These examples use Java 25 and the published `io.github.tehnewb:Valthorne:1.0.0.0` dependency. All 16 state-package source files match that release.

Put statement recipes inside the setup, input-handler, or update methods described below. They reuse `scout` and `machine`. Add optional state definitions and rules during setup, before starting your normal update loop and before freezing the graph.

## Make a scout switch between idle and running

The first example has two states:

```mermaid
stateDiagram-v2
    [*] --> Idle
    Idle --> Run: moving
    Run --> Idle: not moving
```

Keep each actor's changing values in its own data object. Put this class in `ScoutData.java`; the later recipes reuse its additional attack and menu fields.

```java
/**
 * Per-scout mutable data for the state-machine recipes.
 * Each scout owns one instance. Callbacks change these values on the game thread;
 * a renderer can use the animation name to select the matching animation.
 */
public final class ScoutData {
    public boolean moving; // Whether movement input is active.
    public float speed = 120f; // Movement speed in world units per second.
    public float distance; // Total distance moved by the running update.
    public int completedRuns; // Running states exited so far.
    public String animation = "idle"; // Animation selected by the active behavior.
    public boolean canAttack = true; // Whether gameplay currently permits an attack.
    public int attacks; // Number of accepted attack transitions.
    public int health = 100; // Remaining health; zero or less means dead.
    public boolean menuOpen; // Whether the menu should pause this actor.
}
```

Use these imports for the recipes:

```java
import valthorne.state.StateMachine;
import valthorne.state.StateGraph;
import valthorne.state.StateMachineManager;
```

Create the machine and define its behaviors during setup:

```java
ScoutData scout = new ScoutData();
StateMachine<ScoutData> machine = new StateMachine<>(scout);

machine.state("Idle")
        .onEnter(ctx -> ctx.data().animation = "idle");
machine.state("Run")
        .onEnter(ctx -> ctx.data().animation = "run")
        .onUpdate((ctx, delta) -> ctx.data().distance += ctx.data().speed * delta)
        .onExit(ctx -> ctx.data().completedRuns++);
```

`ctx.data()` is this machine's scout. `onEnter` runs when the state is entered, `onUpdate` runs while it is active, and `onExit` runs when it is left. The context is reused; it is a live view rather than a saved event record.

Next, connect the states. Define named states before referring to them in rules; names are case-sensitive.

```java
machine.from("Idle")
        .when(ctx -> ctx.data().moving)
        .to("Run");
machine.from("Run")
        .unless(ctx -> ctx.data().moving)
        .to("Idle");
```

A guard answers whether a transition is allowed now. Keep it read-only. `to(...)` registers the rule; an unfinished builder does not register anything.

Start the behavior once:

```java
machine.start("Idle");
```

In your application's `update(float delta)`, pass elapsed seconds:

```java
machine.update(delta);
```

Your input code changes `scout.moving`. For example, these two simulated frames enter Run and then move 12 units:

```java
scout.moving = true;
machine.update(0.1f);
machine.update(0.1f);
```

The current state's update runs before rule selection. The first frame updates Idle and enters Run; Run's movement callback starts on the next frame. By default, the machine takes at most one automatic transition per update.

## Attack only when requested

Add these definitions during setup when you want the attack feature. Entry chooses the animation; the transition action counts accepted attacks once.

```java
machine.state("Attack")
        .onEnter(ctx -> ctx.data().animation = "attack");

machine.from("Idle")
        .on("attack")
        .when(ctx -> ctx.data().canAttack)
        .priority(10)
        .then(ctx -> ctx.data().attacks++)
        .to("Attack");
machine.from("Run")
        .on("attack")
        .when(ctx -> ctx.data().canAttack)
        .priority(10)
        .then(ctx -> ctx.data().attacks++)
        .to("Attack");
machine.from("Attack")
        .after(500)
        .milliseconds()
        .to("Idle");
```

Fire the event from an attack-button press. It is processed by the next update; this zero-time update demonstrates that an event can trigger a transition without advancing the timer:

```java
machine.fire("attack");
machine.update(0f);
```

The transition order is **source exit → transition action → destination entry**. Priority `10` lets an eligible attack beat the ordinary movement rules' default priority of `0`.

Triggers are pending flags, not a FIFO queue. Repeated fires of the same event coalesce. If its guard blocks the rule, the event remains pending until an eligible rule consumes it or you call `clearTriggers()`. Avoid firing every frame when you intend one press. `on("attack")` registers the name; firing an unknown name is an error.

The attack's duration is time spent in Attack, supplied by updates:

```java
machine.update(0.5f);
```

This returns to Idle after 500 milliseconds. The timer resets on entry. Extra time from a large frame is not transferred to the destination, and the destination does not receive another state update in that call. This is useful for minimum state durations, not exact animation-frame scheduling.

## Give death precedence over ordinary actions

A global rule can apply from any state:

```java
machine.state("Dead")
        .onEnter(ctx -> ctx.data().animation = "dead");
machine.any()
        .when(ctx -> ctx.data().health <= 0)
        .priority(100)
        .reason("health depleted")
        .to("Dead");
```

For example:

```java
scout.health = 0;
machine.update(0f);
```

Dead wins over an eligible attack or movement transition. Global and local rules compete using the same priority rules: higher wins; equal priorities use earlier registration order. Global rules are not automatically stronger. Self-targeting rules are skipped, so this rule does not repeatedly re-enter Dead.

Rule selection happens after the current state's update. This death rule does not prevent the source state's update from running in the frame that enters Dead.

## Pause for a menu

For direct menu open/close handlers:

```java
machine.pause();
machine.update(delta);
machine.resume();
```

Pause retains the current state and its timer. It does not exit the state. Resume continues it and does not start a stopped machine.

If the menu flag is already part of your data, configure the condition once instead:

```java
machine.pauseIf(ctx -> ctx.data().menuOpen)
        .continueIf(ctx -> !ctx.data().menuOpen);
```

Keep calling `update(delta)` while paused: the machine still checks lifecycle conditions. `pauseIf` alone does not automatically resume when its condition becomes false; pair it with `continueIf` or call `resume()` yourself. An `endIf` condition is also checked while paused.

For slow motion:

```java
machine.timeScale(0.5f);
```

State callbacks and timed rules now use half-speed time. A scale of zero blocks state updates and automatic transitions while still evaluating lifecycle conditions. This differs from `update(0f)`, which can still process transitions at a nonzero scale.

## Start a new round

Reset your actor's gameplay data yourself, then restart the machine:

```java
scout.health = 100;
machine.restart("Idle");
```

Restart clears pending events and the timer, then invokes the initial state's entry callback. It skips the previous state's exit callback. When you need normal departure/cleanup, use `stop()` first: stop invokes exit and retains pending events. `reset()` is a silent runtime reset; it retains the definitions and configuration.

## Reuse the same behavior for many scouts

Freeze the definitions after all states and rules are configured:

```java
StateGraph<ScoutData> graph = machine.freeze();
ScoutData secondScout = new ScoutData();
StateMachine<ScoutData> secondMachine = graph.create(secondScout);
secondMachine.start("Idle");
```

The machines share callbacks and rules, with independent data, current states, timers, and pending events. New graph-created machines start stopped. Configure per-machine pause conditions and time scaling on each runtime as needed; those controls are not copied from the template.

Freezing prevents edits to definitions. Shared callbacks should access `ctx.data()`, as above, instead of capturing one specific scout or storing per-scout mutable fields inside a shared `State` implementation.

## Update a group from one place

```java
StateMachineManager manager = new StateMachineManager(2);
manager.add(machine);
manager.add(secondMachine);
manager.update(delta);
```

Use this manager call in place of separately updating those machines, so each receives one frame delta. Registration does not start a machine. Machines update in registration order; additions made by a callback wait until the next manager update.

Removal only unregisters a machine; it does not stop it:

```java
manager.remove(secondMachine);
machine.stop();
manager.removeStopped();
```

There are no background threads or native resources to dispose. Use the manager and its machines on their owning game thread. Normal registered transitions reuse their metadata; user callbacks can still allocate.

## Move a larger behavior into its own class

When a behavior becomes too large for a lambda, implement `State<ScoutData>` in a separate `ScoutRunState.java` file. Override only the lifecycle methods you need. This implementation keeps actor data in the context, so its behavior object can be shared safely.

```java
import valthorne.state.State;
import valthorne.state.StateContext;

/**
 * Running behavior that selects an animation, advances distance, and records exits.
 * Holds no per-actor mutable state; all changing values belong to the supplied context.
 */
public final class ScoutRunState implements State<ScoutData> {
    @Override
    public void onEnter(StateContext<ScoutData> ctx) {
        ctx.data().animation = "run";
    }

    @Override
    public void onUpdate(StateContext<ScoutData> ctx, float delta) {
        ctx.data().distance += ctx.data().speed * delta;
    }

    @Override
    public void onExit(StateContext<ScoutData> ctx) {
        ctx.data().completedRuns++;
    }
}
```

Use the object with the state-identity overloads of `start`, `from`, and `to`. For example, an independent machine can run it directly:

```java
ScoutData runnerData = new ScoutData();
StateMachine<ScoutData> runner = new StateMachine<>(runnerData);
ScoutRunState run = new ScoutRunState();
runner.start(run);
runner.update(0.1f);
runner.stop();
```

This moves 12 units and invokes the exit callback once when stopped.

Configure graph structure outside callbacks. Do not recursively update the machine or change lifecycle from an entry, exit, transition action, or lifecycle listener. Those callbacks may fire already registered events. Exceptions propagate, and side effects are not rolled back: if exit/action throws, the source remains current and its winning event was already consumed; if entry throws, the destination is already committed.

All 21 Java blocks were compiled and exercised against the published dependency above, with 81 behavior checks. See the [state source package](https://github.com/tehnewb/Valthorne/tree/main/src/main/java/valthorne/state) for the underlying APIs.

---

[← PropertySet](PropertySet) · [Introduction →](Home)

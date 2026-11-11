[← Audio](Audio) · [Textures and Sprites →](Textures-and-Sprites)

`Tick` runs an action after accumulated update time reaches an interval. Use it for periodic rewards, cooldowns, delayed messages, or small timed sequences. These examples target **1.6.1.0** and extend the [Getting Started](Getting-Started) application.

Ticks have no background thread or wall clock. Your application must call `update(delta)`; JGL does not automatically update them. Time values use seconds unless the fluent schedule explicitly selects another unit.

## Repeat an action five times

Import `valthorne.tick.Tick`. Add these fields:

```java
private int coins; // Coins awarded by this example.
private final Tick reward = new Tick()
        .delay(1f)
        .repeat(5)
        .callback(tick -> coins++); // One coin per accepted interval.
```

In `init`:

```java
reward.start();
```

In `update(float delta)`:

```java
reward.update(delta);
```

The first coin arrives after one accumulated second. `repeat(5)` means **five total callbacks**, not five extra repeats; the tick then stops. `tick.getIterations()` is one-based inside the callback. Display `coins` using your own HUD; the timer itself draws nothing.

For unlimited repetition, use `repeat(-1)` or omit `repeat` when constructing the tick. Configure/start once, rather than recreating it every frame.

## Show a message after a delay

As a separate timer, add:

```java
private boolean messageVisible; // Whether the delayed message should be drawn.
private final Tick reminder = new Tick()
        .delay(2f)
        .repeat(1)
        .callback(tick -> messageVisible = true); // One delayed action.
```

Start `reminder` in `init`, and call `reminder.update(delta)` in `update`. If using it alongside `reward`, update both exactly once. A delay alone repeats indefinitely; `repeat(1)` makes it one-shot.

When the same message should be scheduled again, clear your own `messageVisible` flag and call `reminder.restart()`. This reuses the configuration with fresh timer progress.

## Pause, resume, or cancel

Use the corresponding line in each menu/action callback:

```java
reward.pause();
reward.resume();
reward.end();
```

Pause retains progress. Resume continues that progress. End stops the timer and invokes its end listener; `stop()` is an alias. These are separate actions, not three calls to perform together.

To replay the five rewards from a fresh timer run:

```java
reward.restart();
```

`start()` retains previous timing/counters/schedule progress. After exhausting the five-callback limit, starting again will not award another five; use `restart()`. Restart resets the timer, not your application's `coins` field. `reset()` clears timer progress and leaves it stopped without lifecycle notifications.

## Pause with game state

Add `private boolean gamePaused; // Pause state controlled by your application.`. Before starting `reward` in `init`, configure:

```java
reward.pauseIf(tick -> gamePaused)
        .continueIf(tick -> !gamePaused);
```

Keep calling `reward.update(delta)` even while it is paused. That call checks whether it can continue. If your gameplay update returns early when paused, update the tick **before** that return. Previously paused updates do not accumulate reward time; the update that automatically resumes accepts its own delta.

For a reusable timer tied to a scene, add an `endIf` condition using your scene's active flag. Ending requires an explicit start/restart later; it is not a pause that can automatically continue.

## Gate time or discard an interval

Add `private boolean rewardsEnabled = true; // Whether reward time may advance.`. Before starting:

```java
reward.runIf(tick -> rewardsEnabled);
```

When false, the tick remains running but accepts no callback time. It retains earlier partial progress. This is useful when a timer should only count active gameplay.

For a due action that should be discarded rather than deferred, add `private boolean inventoryFull; // Whether this reward interval should be skipped.` and configure:

```java
reward.skipIf(tick -> inventoryFull);
```

A skipped interval consumes time without running the callback or increasing accepted iterations. It increases `getSkippedIterations()`, so five accepted rewards may take longer if some are skipped. Use a run gate to freeze the interval; use a skip to consume it.

Conditions are predicates that may be checked repeatedly within one update. Keep them read-only and inexpensive. Multiple `runIf` registrations require **all** conditions; repeated end/pause/continue/skip conditions match **any** condition. End/iteration limits take priority over pause; pause takes priority over automatic continuation.

## Run a timed pause/resume sequence

Use this as an alternative to condition-driven pausing. Start with the basic `reward` timer, without the earlier `pauseIf` and `continueIf` conditions; otherwise automatic continuation can shorten the scheduled pause. Before starting it, replace its finite repetition limit and add a schedule:

```java
reward.repeat(-1)
        .after(3).seconds().thenPause()
        .after(2).seconds().thenContinue()
        .after(2).seconds().thenStop();
```

It runs for three update seconds, pauses for two, resumes for two, then stops. Each wait begins **after the preceding scheduled action**, so the stop is at seven seconds from the sequence's start, not at two seconds.

Schedule waits use **unscaled update time** and continue during a pause. Keep updating the tick for a timed resume to happen. They also advance when a run gate blocks callback time or `timeScale(0)` freezes it. Stopping freezes the schedule; `restart()` replays it from the first step.

`pauseIf` can block a scheduled continuation. That one-shot continuation request is consumed rather than retried; a `continueIf` condition can still resume on a later update. Finite iteration limits/end conditions can stop a tick before later scheduled actions occur.

## Schedule a custom follow-up

For the reminder's visible message, add this in `init` **before starting**, and remove its `repeat(1)` limit so it can reach the later schedule step:

```java
reminder.repeat(-1)
        .after(3).seconds().then(tick -> messageVisible = false)
        .after(0).seconds().thenStop();
```

The original reminder callback shows the message at two seconds; the custom step hides it at three seconds and the zero-wait stop ends the timer before another regular callback. Scheduled custom actions can run while paused.

Other units are `milliseconds()`, `minutes()`, and `hours()`. `after(amount)` produces an `After` unit selector; selecting a unit produces a `DelayedAction`. Finish it with a terminal action to register the step. Each builder is single-use; merely calling `after` does not schedule anything.

`clearSchedule()` removes scheduled steps without stopping the regular callback timer or clearing its conditions. To cancel the whole timer, use `end()` instead.

## Observe completion

Add `private boolean rewardFinished; // Whether the current reward run has ended.` and configure before starting:

```java
reward.onStart(tick -> rewardFinished = false)
        .onEnd(tick -> rewardFinished = true);
```

These notifications run after the state change. End notifications occur for natural limits and explicit cancellation; they do not by themselves distinguish those causes. `onPause` and `onContinue` can notify pause-related UI. `reset()` is silent, and `restart()` replaces the run without an end notification for the old one.

`getProgress()` reports 0–1 progress toward the next interval, not progress through the entire repetition count. `getRemaining()` is remaining **scaled timer time**, not a wall-clock promise. For lifecycle checks, `isRunning()`, `isPaused()`, and `isStopped()` correspond to the public `State` enum.

## Manage several timers together

Import `valthorne.tick.TickManager` and add:

```java
private final TickManager timers = new TickManager(); // Application-owned collection of timers.
```

In `init`, register the timers and start them:

```java
timers.add(reward);
timers.add(reminder);
reward.start();
reminder.start();
```

Replace the individual timer updates with this single statement in `update`:

```java
timers.update(delta);
```

Do not also update the individual ticks; that would give them time twice. Registration does not start a tick. Updates run in registration order, including paused ticks. Stopped ticks remain registered so they can be restarted.

When an owned screen leaves, put this in its cleanup/disposal action:

```java
reward.end();
reminder.end();
timers.clear();
```

Ticks own no native resources and have no dispose method. Manager removal/clear only releases registrations; it does **not** stop ticks. `removeStopped()` explicitly discards stopped registrations when you no longer need to restart them. If the screen borrows shared timers, remove only its own registrations and let their owner decide whether to stop them.

## Advanced: slow frames and time scaling

By default, a timer processes at most one interval per update. A large delta discards additional missed whole intervals but retains the fractional remainder. This avoids a burst of actions after a stall.

For work that must catch up, configure before starting:

```java
reward.catchUp(true)
        .maxTicksPerUpdate(4);
```

It can process four due intervals per update, retaining remaining backlog for later updates. Skipped intervals consume this budget too. Choose a small bound for expensive callbacks; catch-up is not an automatic fixed-step physics system.

`timeScale(0.5f)` makes callback time advance at half speed. Zero freezes callback time/execution while conditions and unscaled schedules still work. `delay(0f)` means one callback per eligible update, even with delta zero; it does not mean an infinitely fast loop. Catch-up never produces multiple zero-delay callbacks in one update.

## Advanced: action boundaries and callback safety

- Schedule boundaries split a frame: a delayed resume credits only its running portion to callback time. A callback due exactly at a positive-time boundary runs before the scheduled action, subject to the shared per-update callback budget. Zero-wait actions run before accepting additional time.
- `maxActionsPerUpdate` separately bounds scheduled actions (default 64). Unprocessed schedule time is retained when that budget is exhausted. Starting retains progress; resetting/restarting rewinds all definitions, including steps added later.
- Lifecycle/timing/schedule changes from a callback interrupt that update's remaining work. Exceptions propagate, and committed intervals/iterations/actions are not rolled back. Do not recursively call `update` on the same tick or manager.
- A manager defers new registrations until its next update. Removing a tick before its turn skips it; removing the currently executing tick does not interrupt its catch-up work—end that tick too if necessary.
- Update/configure a tick and its manager on one owning thread. Deltas, delays, scale, and schedule durations must be finite and nonnegative; work limits must be positive. Register callbacks/conditions/schedules outside hot loops. Normal timer/manager updates allocate no objects of their own; your callbacks still can.
- Schedule definitions retain their callbacks for replay until cleared or the tick is released. `TickConditions`, `TickSchedule`, `ScheduledAction`, and `ActionKind` are implementation types; use the public fluent API rather than constructing them.

[Tick source](https://github.com/tehnewb/Valthorne/blob/main/src/main/java/valthorne/tick/Tick.java) · [Tick package](https://github.com/tehnewb/Valthorne/tree/main/src/main/java/valthorne/tick)

[← Audio](Audio) · [Textures and Sprites →](Textures-and-Sprites)

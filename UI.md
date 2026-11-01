[← Lighting](Lighting) · [PropertySet →](PropertySet)

Build a screen once in `init()`, update it each frame, and let `UIRoot` draw it. The root also routes mouse and keyboard input to its children.

![Expedition settings](https://raw.githubusercontent.com/wiki/tehnewb/Valthorne/images/ui-settings.png)

![Inventory and health HUD](https://raw.githubusercontent.com/wiki/tehnewb/Valthorne/images/ui-inventory.png)

[Download the runnable UI examples](https://raw.githubusercontent.com/wiki/tehnewb/Valthorne/examples/valthorne-ui-examples.zip). The project includes these two screens and a browsable gallery covering all 65 public concrete UI nodes. Each gallery example has its own small construction recipe so you can copy the control you need.

The examples use Java 25 and the published `io.github.tehnewb:Valthorne:1.5.0.3` dependency. See the download's README for launch instructions.

## Your first screen

Start with an `Application` as shown in [Getting Started](Getting-Started). Add these imports:

```java
import valthorne.Window;
import valthorne.graphics.Color;
import valthorne.ui.UIRoot;
import valthorne.ui.nodes.nano.NanoButton;
import valthorne.ui.nodes.nano.NanoLabel;
import valthorne.ui.nodes.nano.NanoPanel;
import valthorne.ui.nodes.nano.NanoCheckbox;
import valthorne.ui.nodes.nano.NanoTextField;
import valthorne.ui.nodes.nano.NanoSlider;
import valthorne.ui.nodes.nano.NanoProgressBar;
import valthorne.ui.nodes.nano.NanoModal;
import valthorne.ui.theme.ProfessionalTheme;
```

Keep the screen's state in fields:

```java

private UIRoot ui; // Owns the node tree and UI rendering resources.
private ProfessionalTheme theme; // Owns the external theme's font and skins.
private NanoLabel message; // Shows feedback from the button.
private NanoPanel panel; // Groups the screen's controls.
private NanoButton start; // Main action control.
private final Color background = new Color(0xFF0B1420); // Reused clear color.
```

Put this in `init()`. A panel groups the label and button. Its column layout places the children one after another; padding and gap provide spacing.

```java
ui = new UIRoot();
theme = new ProfessionalTheme();
ui.setTheme(theme.create());

panel = new NanoPanel();
panel.getLayout()
        .absolute()
        .left(24)
        .top(24)
        .width(320)
        .height(180)
        .padding(20)
        .gap(12)
        .column();

message = new NanoLabel("Ready for the trail");
message.getLayout()
        .fillWidth()
        .height(28);
panel.add(message);

start = new NanoButton("Begin expedition")
        .action(button -> message.text("Ready to depart!"));
start.getLayout()
        .fillWidth()
        .height(44);
panel.add(start);
ui.add(panel);
ui.layout();
```

In `update(float delta)`:

```java
ui.update(delta);
```

In `render()` (using the application window's `Window` class):

```java
Window.clear(background);
ui.draw();
```

In `dispose()`, release the root first, then the theme whose resources it borrowed:

```java
ui.dispose();
theme.close();
```

You do not need to begin a batch, create a NanoVG context, or wire the button directly to window events. The root handles those parts.

## Choose a control

Use a button for an action, a checkbox for a boolean, a slider for a range, and a text field for editable text. Update labels or game state in their callbacks rather than rebuilding the screen every frame.

These optional recipes go after the first screen's setup in `init()`. Make the panel taller to accommodate more controls:

```java
panel.getLayout().height(400);
```

A slider supplies its current value to a callback:

```java
NanoSlider volume = new NanoSlider(0, 100, 65)
        .stepSize(5)
        .action(slider -> message.text("Volume: " + (int) slider.getValue() + "%"));
volume.getLayout()
        .fillWidth()
        .height(32);
panel.add(volume);
```

A checkbox stores an on/off value. A text field stores editable text:

```java
NanoCheckbox shake = new NanoCheckbox()
        .checked(true)
        .action(box -> message.text(box.isChecked() ? "Camera shake enabled" : "Camera shake disabled"));
shake.getLayout()
        .width(24)
        .height(24);
panel.add(shake);

NanoTextField callsign = new NanoTextField("Explorer callsign")
        .text("Rowan");
callsign.getLayout()
        .fillWidth()
        .height(40);
panel.add(callsign);
```

Read `shake.isChecked()` and `callsign.getText()` when your game needs their values.

A progress bar displays state. Keep a reference to it in your game and call `progress(newHealth)` when health changes:

```java
NanoProgressBar health = new NanoProgressBar(0, 100)
        .progress(78);
health.getLayout()
        .fillWidth()
        .height(24);
panel.add(health);
```

The download demonstrates settings feedback, item-selection feedback, and a med-kit button that updates a health gauge. Its volume slider changes the displayed percentage; it does not control an audio engine. Settings remain in memory for that run.

## Layout and styling

Use `row()` or `column()` for flowing content. Give children `fillWidth()` where they should use the available width. Use `absolute()`, `left()`, and `top()` for deliberately positioned elements such as HUD cards. The expedition screens are authored at 1000 by 680; their fixed card positions are a design choice, not a responsive-layout recipe.

`ProfessionalTheme` supplies a complete starting appearance. Named theme rules let several controls share one visual style; the download's `ExpeditionSkin.java` shows the dark cards, amber actions, and typography used above.

For example, give the main action a shared amber style:

```java
ui.getTheme().rule(NanoButton.class, "primary")
        .set(NanoButton.BACKGROUND_COLOR_KEY, new Color(0xFFF4BE68))
        .set(NanoButton.TEXT_COLOR_KEY, new Color(0xFF152030));
start.setStyleName("primary");
```

## Open a dialog

Create an overlay once and open it from a button. The modal uses the root to scope input and focus; dismiss it through `close()` or Escape.

```java
NanoModal dialog = new NanoModal(ui);
dialog.getDialog().getLayout()
        .width(360)
        .height(180)
        .padding(20);
dialog.content(new NanoButton("Close").action(button -> dialog.close()));

NanoButton open = new NanoButton("Open dialog")
        .action(button -> dialog.open());
open.getLayout()
        .fillWidth()
        .height(44);
panel.add(open);
```

When adding or changing layout at runtime, call `ui.layout()` before you need the new bounds. `ui.update(delta)` also processes dirty layout during the normal frame cycle.

## Standard and Nano nodes

Standard nodes such as `Button` and `Panel` use the regular UI drawing path. Their `NanoButton` and `NanoPanel` counterparts use NanoVG. Both participate in the same node tree, layout, theme, focus, and input system. You can mix them in one root.

Start with the family used by the screen you are adapting. The gallery includes both families, containers, tables, trees, file controls, windows, menus, overlays, images, and links. Internal helper nodes appear through their owning widgets and are identified in the coverage manifest.

The native rendering and interaction checks were run on Windows. See the [UI source package](https://github.com/tehnewb/Valthorne/tree/main/src/main/java/valthorne/ui) for the underlying APIs.

---

[← Lighting](Lighting) · [PropertySet →](PropertySet)

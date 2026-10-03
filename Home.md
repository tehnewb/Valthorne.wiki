<p align="center">
  <img src="https://raw.githubusercontent.com/tehnewb/Valthorne/main/images/banner.png" alt="Valthorne" width="640" />
</p>

## What is Valthorne?

Valthorne is an open-source Java library for making 2D desktop games. It provides graphics, audio, input, user interfaces, and tools for organizing game behavior. You write the rules of your game and use Valthorne to handle the common work around them: opening a window, drawing a level, playing a sound, or responding to a button press.

The library targets Windows, macOS, and Linux and uses Java 25. It can be used for platformers, top-down games, puzzles, and other 2D projects. Its interface controls are also useful for building tools to go with a game, such as a resource browser or a settings editor.

To set up a project and open your first window, follow [Getting Started](Getting-Started).

- [Where Valthorne fits](#where-valthorne-fits)
- [What it offers](#what-it-offers)
- [Performance and control](#performance-and-control)
- [Project links](#project-links)

## Where Valthorne fits

A game needs several systems working together. The diagram below groups Valthorne's main features by the jobs they help with. Your game decides when and how to use them.

![Overview of Valthorne: your game uses graphics and maps, animation and effects, interfaces and input, audio, scenes and behavior, and assets and files to run on Windows, macOS, or Linux.](https://raw.githubusercontent.com/wiki/tehnewb/Valthorne/images/valthorne-overview.png)

For example, entering a level might involve loading its map and images, placing the camera, starting background music, and showing the player's health. Valthorne supplies tools for each of those tasks; you decide what the level contains and what happens during play.

## What it offers

### Graphics and maps

Draw images, shapes, and text, with control over their position, size, rotation, color, and transparency. [Cameras](https://github.com/tehnewb/Valthorne/tree/main/src/main/java/valthorne/camera) let you move around a larger world and zoom in or out. [Screen scaling](https://github.com/tehnewb/Valthorne/tree/main/src/main/java/valthorne/viewport) helps the view fit different window sizes, including whole-number scaling for pixel art.

You can load maps made in [Tiled](https://github.com/tehnewb/Valthorne/tree/main/src/main/java/valthorne/graphics/map/tiled) and [LDtk](https://github.com/tehnewb/Valthorne/tree/main/src/main/java/valthorne/graphics/map/ldtk), draw their tile layers, and read the information attached to levels and objects. Animated tiles are supported for Tiled maps.

### Animation and effects

[Animation](https://github.com/tehnewb/Valthorne/tree/main/src/main/java/valthorne/graphics/animation) controls how a sequence of images plays, including its timing, direction, and repetition. [Particles](https://github.com/tehnewb/Valthorne/tree/main/src/main/java/valthorne/graphics/particle) can be configured for effects such as sparks, smoke, and rain. [Lighting](https://github.com/tehnewb/Valthorne/tree/main/src/main/java/valthorne/graphics/lighting2d) adds lights and shadows to a scene, while [image effects](https://github.com/tehnewb/Valthorne/tree/main/src/main/java/valthorne/graphics/shader) provide blur, glow, outlines, flashes, and water-like distortion.

[Text rendering](https://github.com/tehnewb/Valthorne/tree/main/src/main/java/valthorne/graphics/font) includes bitmap fonts and scalable letter outlines, along with options for styled and animated lettering.

### Menus and interfaces

The [interface system](https://github.com/tehnewb/Valthorne/tree/main/src/main/java/valthorne/ui) includes the controls you would expect for game menus: buttons, text fields, sliders, checkboxes, progress bars, and tooltips. It also has tables, trees, scrolling lists, color pickers, file browsers, and movable windows for more involved interfaces.

Layouts handle positioning and sizing, and [themes](https://github.com/tehnewb/Valthorne/tree/main/src/main/java/valthorne/ui/theme) keep controls visually consistent. Keyboard navigation, focus, text selection, clipboard operations, and dragging are handled by the interface tools.

### Sound and music

[Audio](https://github.com/tehnewb/Valthorne/tree/main/src/main/java/valthorne/audio) supports WAV, OGG, and MP3, with both buffered and streaming playback. You can play short effects or longer music tracks, adjust volume, loop playback, pause, and seek. Ambient sound areas let a sound fade as the listener moves away from a place in the world.

### Game behavior and resources

[Scenes](https://github.com/tehnewb/Valthorne/tree/main/src/main/java/valthorne/scene) help organize menus, levels, and other screens. [Timers](https://github.com/tehnewb/Valthorne/tree/main/src/main/java/valthorne/tick) handle delays and repeating actions. [State-based behavior](https://github.com/tehnewb/Valthorne/tree/main/src/main/java/valthorne/state) lets you describe changes such as an enemy switching from patrolling to chasing. Keyboard, mouse, and [event handling](https://github.com/tehnewb/Valthorne/tree/main/src/main/java/valthorne/event) connect these systems to player actions.

[Asset loading](https://github.com/tehnewb/Valthorne/tree/main/src/main/java/valthorne/asset) supports background work, caching, and progress reporting for images, fonts, sounds, and maps. There are also tools for [working with files](https://github.com/tehnewb/Valthorne/tree/main/src/main/java/valthorne/io/file), [storing game properties](https://github.com/tehnewb/Valthorne/tree/main/src/main/java/valthorne/utility/properties), and [compressing data](https://github.com/tehnewb/Valthorne/tree/main/src/main/java/valthorne/compression).

## Performance and control

Valthorne is designed to reduce work that would otherwise be repeated every frame. It groups drawing operations, caches reusable results, and reuses memory where practical. You control which systems your game uses, when they update, and how resources are managed.

## Project links

The [source repository](https://github.com/tehnewb/Valthorne) contains the library and its release information. Use [GitHub issues](https://github.com/tehnewb/Valthorne/issues) for bug reports and [Discord](https://discord.gg/APqcDzppDv) for questions and discussion. Valthorne is distributed under the [Apache 2.0 license](https://github.com/tehnewb/Valthorne/blob/main/LICENSE).

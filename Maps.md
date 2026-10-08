[← Shaders](Shaders) · [Fonts →](Fonts)

Valthorne can load maps from **Tiled** and **LDtk**, then draw their tile layers through a `TextureBatch`. Map objects, entities, properties, and collision markers become data for your game logic; loading a map does not automatically create actors or physics bodies.

These examples target **1.2.2.0** and extend `MyGame` from [Getting Started](Getting-Started#3-create-the-application). Choose either editor recipe. Start with a small finite orthogonal map, untransformed layers, and a single image tileset. The examples deliberately avoid features with known rendering limitations in this release.

## Use the Mountain pack's sample scene

If you own RafaelMatos's [Epic RPG World — The Depths of the Mountain](https://rafaelmatos.itch.io/epic-rpg-world-the-depths-of-the-mountain), you can use the included **V1.5.1 `TiledMap Editor/Sample Scene2.tmx`** as a larger example. It contains a 50 × 30 map of 32-pixel tiles: a stone chamber, raised platforms, and a glowing green shrine.

![Native tile-layer rendering of the prepared Sample Scene2](https://raw.githubusercontent.com/wiki/tehnewb/Valthorne/images/mountain-tile-layers.png)

This is Valthorne **1.2.2.0** rendering the scene's supported tile layers. It is not the complete scene shown in Tiled: decorative object layers and one image-collection tile are omitted. The original scene cannot load unchanged because `Atlas-props-sprites.tsx` is an image collection, and this release requires a single atlas image per tileset ([issue #55](https://github.com/tehnewb/Valthorne/issues/55)).

Download [Prepare-MountainScene.ps1](https://raw.githubusercontent.com/wiki/tehnewb/Valthorne/examples/Prepare-MountainScene.ps1). From your game project's root, run it with `-PackRoot` pointing to the **inner** `Epic RPG World - The dephs of the Mountain V1.5.1` folder—the folder containing `TiledMap Editor`, `Tilesets`, and `Props`. For example, in PowerShell: `./Prepare-MountainScene.ps1 -PackRoot "C:/path/to/Epic RPG World - The dephs of the Mountain V1.5.1"`. It writes a local prepared copy under `assets/maps/mountain` and preserves the original pack.

The script copies the three atlas TSX files and their three PNG dependencies while keeping their relative folders. It removes the unsupported collection reference and the three object layers, then clears the one affected `props` tile at editor column 20, row 13 (zero-based). Every other tile remains in its original position. No map or pack artwork is included in the script download; run it only with your own licensed copy.

Use the Tiled imports and fields below. In `init()`, replace the beginner map initialization with:

```java
tiledData = new TiledMapLoader().load(TiledMapParameters.fromPath("assets/maps/mountain/TiledMap Editor/Sample Scene2-valthorne.tmx"));
tiledMap = new TiledMap(tiledData);
tiledBatch = new TextureBatch(1000);
```

Keep the same `update()`, `render()`, and `dispose()` calls from the Tiled recipe. The full scene is 1600 × 960 drawing units; use a window of that size to reproduce the unscaled capture, or use your [Camera](Camera) and [Viewport](Viewport) to fit it. If you draw a selected layer, use this scene's names: `ground`, `ground2`, `plats`, `wall-details`, and `props`.

The artwork and original sample map belong to RafaelMatos. Purchase/download the pack from its official page; its source images, TSX files, and sample maps are not redistributed here.

## Example files

The [example map bundle](https://raw.githubusercontent.com/wiki/tehnewb/Valthorne/examples/maps-examples.zip) contains original Tiled and LDtk importer fixtures and their image dependencies. Extract its `assets/maps` folder into your game project's root, keeping relative paths intact. The beginner maps contain an 8 × 6 grid of 16-pixel tiles, with grass, walls, a path, water, and a player-start marker. The LDtk JSON is a focused importer example, not a complete editor-schema project; editor import/save roundtrips were not tested. Create your own full project in the editor when authoring game levels. Separate diagnostic files in the bundle are for recognizing release limitations and are not needed by the first recipes.

![Actual native output of the Tiled and LDtk example maps](https://raw.githubusercontent.com/wiki/tehnewb/Valthorne/images/maps-comparison.png)

These are actual rendered tile layers, enlarged three times for readability. Entity/object markers are metadata and are not drawn automatically. The working LDtk fixture uses a single-row sheet; the bundle also includes a multi-row diagnostic exposing a source-row problem described below.

Paths in these recipes are filesystem paths relative to your game's launch directory. Keep the map, tileset definitions, and image files together as authored. [Assets](Assets) explains caching and background loading; [Textures and Sprites](Textures-and-Sprites) explains batching and images.

## Load and draw a Tiled map

Save your map as **TMX XML**, with tile-layer data encoded as **CSV**. This loader supports external TSX tileset definitions and image dependencies. Tiled's JSON export is a different format and is not accepted by the TMX loader.

Add these imports to `MyGame.java`:

```java
import valthorne.graphics.map.tiled.TiledMap;
import valthorne.graphics.map.tiled.TiledMapData;
import valthorne.graphics.map.tiled.TiledMapLoader;
import valthorne.graphics.map.tiled.TiledMapParameters;
import valthorne.graphics.texture.TextureBatch;
```

Add fields before the methods:

```java
private TiledMapData tiledData; // Parsed map and decoded CPU images owned here.
private TiledMap tiledMap; // Runtime map owning uploaded tileset textures.
private TextureBatch tiledBatch; // Application-owned drawing resources.
```

Put this in `init()`:

```java
tiledData = new TiledMapLoader().load(TiledMapParameters.fromPath("assets/maps/example.tmx"));
tiledMap = new TiledMap(tiledData);
tiledBatch = new TextureBatch(1000);
```

Loading produces CPU-side map data and decoded images. Constructing `TiledMap` uploads tilesets, so that step belongs in `init()` or another callback on the OpenGL thread. The batch does not own the map.

Put this in `update(float delta)`:

```java
tiledMap.update(delta);
```

This advances Tiled tile animations using elapsed seconds. Static maps can still use the same update call. The bundled water tile alternates with another tile every 200 milliseconds.

Replace the body of `render()` with:

```java
Window.clear(Color.NAVY);
tiledBatch.begin();
tiledMap.render(tiledBatch);
tiledBatch.end();
```

Keep the skeleton's `Window` and `Color` imports. The finite map draws from the bottom-left, converting editor rows into Y-up drawing positions. A 16-pixel tile occupies 16 drawing units by default. Apply your [Camera](Camera) projection and [Viewport](Viewport) before opening the batch.

Put this in `dispose()`:

```java
tiledBatch.dispose();
tiledMap.dispose();
tiledData.dispose();
```

Dispose the runtime map before its CPU data. The map owns its GPU tileset textures; those textures borrow the decoded images held by `tiledData`. Releasing one does not release the other. Do not separately dispose textures returned by the map's tilesets while the map uses them.

### Draw selected layers

Inside an existing batch session, replace the full-map draw with:

```java
tiledMap.renderLayers(tiledBatch, "Ground");
```

Use exact layer names from the editor. For a background/player/foreground sequence, draw the intended map layers, draw your player sprite through the same batch, then draw the remaining layers. Avoid drawing the full map again afterward, which would redraw those layers.

For a larger finite map, this alternative draws only a selected tile rectangle:

```java
tiledMap.render(tiledBatch, 0, 0, 7, 5);
```

The bounds are inclusive tile coordinates, not world pixels, with Y measured from the bottom for finite maps. Derive a visible rectangle from your view when useful; the map does not automatically select tile ranges from your camera. Resolve metadata during setup or game events, rather than allocating query results for every cell every frame.

### Read tile properties

Add `import valthorne.graphics.map.tiled.TileDefinition;`. To inspect a wall at the bottom-left of the bundled `Ground` layer, use in setup or collision-query logic:

```java
TileDefinition wall = tiledMap.getTileDefinition("Ground", 0, 0);
boolean blocked = wall != null && "true".equals(wall.properties().get("solid"));
```

The bundled wall tile has a `solid` boolean property. Tiled properties are exposed here as strings. A missing definition/property is normal; validate or supply defaults for your game's required metadata. A GID is a map-global tile ID, whereas a tile definition's ID is local to its tileset.

This tells your game which cell is solid. It does not prevent movement by itself. Your collision system must compare the player's bounds with the relevant cells and resolve motion. Tile definitions can also retain object shapes authored in the tileset; those shapes remain metadata until you build the corresponding collision representation.

### Find a player-start object

Add these imports:

```java
import valthorne.graphics.map.tiled.MapLayer;
import valthorne.graphics.map.tiled.TiledObject;
import valthorne.graphics.map.tiled.TiledObjectMapLayer;
```

Add these fields for the spawn location; the LDtk alternative below can reuse them:

```java
private float spawnX; // Player's initial X in untransformed map coordinates.
private float spawnY; // Player's initial Y in untransformed map coordinates.
```

After constructing the Tiled map in `init()`, read the named point object:

```java
MapLayer markers = tiledMap.getLayer("Markers");
if (markers instanceof TiledObjectMapLayer objects) {
    for (TiledObject object : objects.getObjects()) {
        if ("PlayerSpawn".equals(object.name())) {
            spawnX = object.x();
            spawnY = tiledMap.getHeight() * tiledMap.getTileHeight() - object.y();
            break;
        }
    }
}
```

Tiled object positions retain the editor's top-left coordinates. This point-object conversion assumes a finite map with no origin/scale change or layer offset. Rectangular objects need their height accounted for; tile objects have different anchoring. Apply the corresponding map/layer transform before using positions in a transformed world.

Object layers, including tile objects and text objects, are not drawn by `TiledMap.render`. Read them to create your own actors, triggers, labels, or collision shapes. Use names/custom properties for this recipe; the loader reads object `type` but does not recognize `class` from Tiled 1.9 exports ([issue #45](https://github.com/tehnewb/Valthorne/issues/45)).

## Load and draw an LDtk project

Use the project's **`.ldtk` JSON file** with its referenced images. External level files (`.ldtkl`) are resolved relative to the project/level file that references them. Keep these dependencies at their authored locations.

Add these imports:

```java
import valthorne.graphics.map.ldtk.LdtkLoader;
import valthorne.graphics.map.ldtk.LdtkMap;
import valthorne.graphics.map.ldtk.LdtkParameters;
import valthorne.graphics.map.ldtk.LdtkProject;
```

Also import `TextureBatch` as in the Tiled recipe. Add fields:

```java
private LdtkProject project; // Parsed project and decoded CPU images owned here.
private LdtkMap ldtkMap; // Runtime renderer owning uploaded GPU images.
private TextureBatch ldtkBatch; // Application-owned drawing resources.
```

Put this in `init()`:

```java
project = new LdtkLoader().load(LdtkParameters.fromPath("assets/maps/example.ldtk"));
ldtkMap = project.asMap();
ldtkBatch = new TextureBatch(1000);
```

The project contains definitions, levels, tile placements, entities, fields, and IntGrid data. `asMap()` creates GPU textures for its renderer and belongs on the OpenGL thread. Reuse the returned map instead of calling `asMap()` every frame.

Replace the body of `render()` with:

```java
Window.clear(Color.NAVY);
ldtkBatch.begin();
ldtkMap.render(ldtkBatch, "Level_0");
ldtkBatch.end();
```

Use the exact level identifier. The renderer draws that level's background image, if present, followed by tile layers in LDtk's stacking order. To render all project levels in their world placement, use `ldtkMap.render(ldtkBatch)` instead. Missing level/layer names produce no draw, so check required names during initialization.

There is no LDtk tile-animation update method in this renderer. Grid and auto-layer tiles are the placements baked into the project; IntGrid-only data and entities are not drawn. A stored background color is metadata; the recipe clears the screen explicitly.

Put this in `dispose()`:

```java
ldtkBatch.dispose();
ldtkMap.dispose();
project.dispose();
```

The renderer owns GPU tileset/background textures and borrows the project's decoded images. Dispose the renderer first, then the project. If [Assets](Assets) owns either parsed map object, unload it through that owner once its GPU renderer is disposed; do not dispose borrowed cached data independently.

### Inspect a layer or entity

Add these imports:

```java
import valthorne.graphics.map.ldtk.LdtkLevel;
import valthorne.graphics.map.ldtk.LdtkLayer;
import valthorne.graphics.map.ldtk.LdtkEntity;
import valthorne.graphics.map.ldtk.LdtkField;
```

After loading the project, find required layers:

```java
LdtkLevel level = project.level("Level_0");
if (level == null)
    throw new IllegalStateException("Missing Level_0.");
LdtkLayer entities = level.layer("Entities");
if (entities == null)
    throw new IllegalStateException("Missing Entities layer.");
```

The identifiers are editor-defined. Validate required levels/layers once, so a typo fails clearly. To draw only a tile layer, use this inside an existing drawing session:

```java
ldtkMap.renderLayer(ldtkBatch, project.level("Level_0"), "Ground");
```

Reuse the validated level in a larger application. This single-layer call does not draw the level background or entity actors.

Using `spawnX` and `spawnY` fields as above, inspect the bundled player-start entity during initialization:

```java
LdtkLevel spawnLevel = project.level("Level_0");
LdtkLayer spawnLayer = spawnLevel.layer("Entities");
for (LdtkEntity entity : spawnLayer.entities()) {
    if ("PlayerSpawn".equals(entity.identifier())) {
        spawnX = entity.x() - entity.pivotX() * entity.width();
        spawnY = spawnLevel.height() - entity.y() - (1f - entity.pivotY()) * entity.height();
        LdtkField health = entity.field("Health");
        int startingHealth = health == null ? 100 : health.asInt(100);
        break;
    }
}
```

This converts the entity's pivot position into a bottom-left rectangle position for the single untransformed level at world origin, with zero layer offsets. Fields preserve their declared type and decoded value; conversion helpers accept fallbacks. Your game creates the actual player using this metadata. For other levels, include world placement, total layer offsets, and the renderer's origin/scale transformation.

### Use IntGrid for collision markers

The bundled `Collision` layer uses value one for a solid cell. Query it in game logic:

```java
LdtkLayer collision = project.level("Level_0").layer("Collision");
boolean blocked = collision != null && collision.intGridAt(0, 5) == 1;
```

IntGrid columns/rows use LDtk's top-left convention, so row five is the bottom row in this six-row example. `intGridAt` reads one cell without copying the whole array; out-of-range coordinates return zero. `intGrid()` returns a new array snapshot, so avoid calling it repeatedly in a hot collision loop.

Convert your player's world position back into the relevant level/layer cell coordinates before querying. IntGrid values are collision inputs for your own movement or physics system; they do not create colliders automatically.

## Move or scale the rendered map

For the bundled Tiled map, add this after runtime construction as an optional placement change:

```java
tiledMap.setBounds(40f, 30f, 256f, 192f);
```

It places the map's lower-left at `(40, 30)` and doubles its 128 × 96 native extent. `LdtkMap` also exposes `setBounds(x, y, width, height)` for the combined project extent. Keep world-to-map metadata/collision conversions consistent with these transforms. Prefer camera movement when you want to scroll the view without moving map geometry.

## Supported paths and release limitations

- **Tiled:** use finite orthogonal TMX and image-based tilesets. CSV and Base64 tile data are decoded; Base64 supports uncompressed, gzip, or zlib payloads. XML tile-element encoding and zstd compression are unsupported. Only tile layers are drawn by the runtime map. Groups are skipped; image layers are parsed but not drawn by this renderer. Isometric/staggered/hexagonal layout is not implemented by its rectangular grid drawing.
- **Tiled transforms:** the current renderer strips tile GID flip flags while selecting the tile but does not apply those flips ([issue #47](https://github.com/tehnewb/Valthorne/issues/47)). Tile-layer opacity and offsets are also not applied during drawing ([issue #48](https://github.com/tehnewb/Valthorne/issues/48)). Prepare unflipped tiles, zero offsets, and full opacity for the first recipe. Infinite chunks are parsed, but the default render call draws nothing when map width and height are zero ([issue #49](https://github.com/tehnewb/Valthorne/issues/49)). Explicit ranges avoid that empty-range problem; chunk-coordinate handling still needs care and is outside this beginner path.
- **LDtk:** embedded/external levels, tile/auto-layer placements, fields, entities, IntGrid, and referenced images are parsed. The renderer uses level/world placement, layer offsets/opacity, and tile flip metadata. It does not run editor auto-layer rules or create actors from entities at runtime.
- **LDtk source rows:** Valthorne 1.2.2.0 uses editor top-origin source Y directly against vertically flipped loaded pixels. Multi-row sheets can select the wrong tileset row ([issue #46](https://github.com/tehnewb/Valthorne/issues/46)); background crop coordinates have the same concern, though crops were not tested here. The bundled working project uses a one-row tilesheet and no background crop. Use the included multi-row diagnostic to recognize this limitation before importing a larger project.

Load and upload once, reuse batches/renderers, and release them through their owners. When a map appears empty, check its path/dependencies, exact layer/level names, visibility, the active batch scope, projection, and format restrictions above.

Editor file-format references: [Tiled TMX format](https://doc.mapeditor.org/en/stable/reference/tmx-map-format/) and [LDtk JSON documentation](https://ldtk.io/json/). These describe editor formats; the release-specific support and limitations above come from Valthorne's implementation and validated examples.

[Tiled package](https://github.com/tehnewb/Valthorne/tree/main/src/main/java/valthorne/graphics/map/tiled) · [LDtk package](https://github.com/tehnewb/Valthorne/tree/main/src/main/java/valthorne/graphics/map/ldtk)

[← Shaders](Shaders) · [Fonts →](Fonts)

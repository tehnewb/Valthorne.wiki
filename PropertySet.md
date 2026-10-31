[← UI](UI) · [StateMachine →](StateMachine)
Use `PropertySet` for named settings or metadata that can contain different value types. A `PropertyValue` wraps each value and provides convenient conversions. For frequently used game state, read settings once into ordinary fields instead of looking them up every frame.

These examples use Java 25 and the published `io.github.tehnewb:Valthorne:1.5.0.0` dependency. The five package types are `PropertySet`, `PropertyValue`, `PropertyTextOptions`, `PropertySetIO`, and `PropertySetTextIO`.

## Start with game settings

The snippets build on the same settings set, in page order. Put statements inside a method; no window or JGL initialization is needed. Add the imports for the recipes you use:

```java
import java.io.IOException;
import java.io.StringReader;
import java.io.StringWriter;
import java.nio.charset.StandardCharsets;
import java.nio.file.Files;
import java.nio.file.Path;
import java.time.Duration;
import java.util.ArrayList;
import java.util.List;
import java.util.Map;
import valthorne.utility.properties.PropertySet;
import valthorne.utility.properties.PropertySetIO;
import valthorne.utility.properties.PropertySetTextIO;
import valthorne.utility.properties.PropertyTextOptions;
import valthorne.utility.properties.PropertyValue;
```

Store normal Java values, then request their actual types when reading them:

```java
PropertySet settings = new PropertySet(Map.of(
        "music.volume", 0.7f,
        "fullscreen", true,
        "player.name", "Rowan"));

float musicVolume = settings.getRequired("music.volume", Float.class)
        .value();
boolean fullscreen = settings.getRequired("fullscreen", Boolean.class)
        .value();
String playerName = settings.getRequired("player.name", String.class)
        .value();
```

`getRequired` reports a missing property with `IllegalArgumentException`. Supplying a class also checks the stored type: use `Integer.class` for an integer value, rather than `int.class`. It performs a cast, not a conversion.

## Let an optional setting use a default

```java
int maxLives = settings.getOrDefault("max.lives", 3)
        .asInt();
```

This returns `3` when the property is absent. It does not insert the fallback into the set, and it does not replace an existing value that has the wrong type or cannot be converted.

For optional text, make the missing case explicit:

```java
PropertyValue<String> nickname = settings.get("nickname", String.class);
String displayName = nickname == null ? playerName : nickname.value();
```

## Apply changes from a settings screen

```java
settings.set("music.volume", 0.4f);
float adjustedVolume = settings.getRequired("music.volume", Float.class)
        .value();

settings.set("temporary.score", 120);
settings.remove("temporary.score");
```

`set` adds a name or replaces its previous wrapper. A previously retained wrapper still contains the old value. `remove` returns the removed wrapper, or `null` if the name was absent. Names and values must be non-null; use `remove` to represent an absent setting.

Use non-empty property names when saving text. Empty names are accepted in memory but cannot currently round-trip through the text codec.

## Convert imported text into usable values

Use a `PropertyValue` conversion when the input is stored as text:

```java
settings.set("enemy.count", " 12 ");
settings.set("auto.save", "yes");
settings.set("respawn.delay", "PT5S");

int enemyCount = settings.getRequired("enemy.count")
        .asInt();
boolean autoSave = settings.getRequired("auto.save")
        .asBoolean();
Duration respawnDelay = settings.getRequired("respawn.delay")
        .asDuration();
```

These produce `12`, `true`, and five seconds. Text conversions generally trim surrounding whitespace; `asString()` preserves it. Boolean conversion also recognizes `true/false`, `yes/no`, `on/off`, and `1/0`, ignoring case. Invalid text raises a conversion exception instead of silently using a default. Numeric narrowing follows Java rules; `asInt()` can discard a numeric value's fractional part.

`get("enemy.count", Integer.class)` would fail here because the stored value is a `String`. Convert with `asInt()` when that is what you intend.

## Store an enum setting by name

Put this enum in its own `Difficulty.java` file:

```java
/**
 * Difficulty names used by the example's editable game settings.
 */
public enum Difficulty {
    EASY,
    NORMAL,
    HARD
}
```

Store the name as a string so both codecs can persist it:

```java
settings.set("difficulty", Difficulty.NORMAL.name());
Difficulty difficulty = settings.getRequired("difficulty")
        .asEnum(Difficulty.class);
```

`asEnum` matches names without regard to case. The set can hold an enum object in memory, but the file codecs do not serialize arbitrary enum objects.

## Keep a snapshot or make a separate set

`asMap()` captures the current entries in an immutable map. Later `set` or `remove` calls do not change those entries:

```java
Map<String, PropertyValue<?>> snapshot = settings.asMap();
settings.set("music.volume", 0.2f);
float previousVolume = snapshot.get("music.volume")
        .asFloat();
```

Here `previousVolume` remains `0.4f`. To copy the entries into a separate set, unwrap their values:

```java
PropertySet copy = new PropertySet();
for (Map.Entry<String, PropertyValue<?>> entry : settings.asMap().entrySet())
    copy.set(entry.getKey(), entry.getValue().value());

copy.set("player.name", "Mira");
```

The original player name remains Rowan. Do not pass `settings.asMap()` directly to the map constructor: its values are wrappers, and the constructor would wrap those wrappers again. The same raw-entry loop can apply another set's overrides; later assignments replace earlier names.

Snapshots and copies share references to mutable values. For example:

```java
ArrayList<String> loadout = new ArrayList<>(List.of("Compass"));
PropertySet session = new PropertySet();
session.set("loadout", loadout);
Map<String, PropertyValue<?>> sessionSnapshot = session.asMap();
loadout.add("Lantern");
```

The snapshot's loadout now contains both items. It is a shallow snapshot, not a deep copy. Lists are useful in memory but are not supported by these file codecs. `PropertySet` is not thread-safe; keep it on one thread or provide synchronization when sharing it.

## Save editable settings

Comments explain units or allowed values without becoming stored properties:

```java
PropertyTextOptions comments = new PropertyTextOptions(
        List.of("Expedition settings"),
        Map.of("music.volume", "0.0 to 1.0"));
String editableText = settings.toText(comments);
```

For the volume entry, the generated text includes:

```text
music.volume:float=0.2 # 0.0 to 1.0
```

The format is `name:type=value`, with names sorted for stable diffs. This is Valthorne's typed text format. The codecs escape separators, comment markers, tabs, and line breaks. Header and entry comments must each occupy a single line, and comments are not retained when loading.

Encode first, then write the UTF-8 text. This lets unsupported-value errors occur before the destination file is opened:

```java
Path textFile = Path.of("settings.vprops");
Files.writeString(textFile, editableText, StandardCharsets.UTF_8);
PropertySet loadedSettings = PropertySet.readText(textFile);
```

Handle or propagate `IOException` in the surrounding method. File writing creates or replaces the destination; encoding first does not make the filesystem write atomic.

## Use bytes for a compact saved record

```java
byte[] encoded = settings.toBytes();
PropertySet restored = PropertySet.fromBytes(encoded);

Path binaryFile = Path.of("settings.vprp");
Files.write(binaryFile, encoded);
PropertySet loadedBinary = PropertySet.read(binaryFile);
```

Binary data carries a format header and a type tag per value. Reads reject malformed or truncated data with `IOException`.

Both codecs support strings, primitive wrapper values, big integers/decimals, UUIDs, paths, URIs/URLs, the supported Java time types, locales, currencies, and character sets. Custom objects, arrays, lists, maps, and enum objects are not serialized. A conversion such as `asDuration()` does not change the stored type: an imported duration string is still saved as a string until you replace it with a `Duration` value.

## Fit an existing reader or writer

The convenience methods delegate to `PropertySetIO` and `PropertySetTextIO`. You can call those codecs directly when your application already owns an IO pipeline:

```java
StringWriter writer = new StringWriter();
PropertySetTextIO.write(settings, writer, comments);
PropertySet throughReader = PropertySetTextIO.read(new StringReader(writer.toString()));
PropertySet throughBinaryCodec = PropertySetIO.fromBytes(PropertySetIO.toBytes(settings));
```

Caller-supplied readers, writers, and streams remain open. Your application controls their lifetime and flushes its character writer when required. The path overloads open and close their own resources. The set and its value wrappers have no native resources to dispose.

## Current file-format limits

Use nonempty property names. In the tested release, an empty name can be stored and written, but cannot be read back from text ([issue #58](https://github.com/tehnewb/Valthorne/issues/58)).

The direct path-writing helpers can truncate an existing file before reporting an unsupported value ([issue #59](https://github.com/tehnewb/Valthorne/issues/59)). The examples above encode first so validation finishes before opening the destination. A filesystem failure can still interrupt the subsequent write.

All 15 Java blocks were compiled against the published version shown above, with 102 behavior checks covering the examples and codec boundaries. See the [properties source package](https://github.com/tehnewb/Valthorne/tree/main/src/main/java/valthorne/utility/properties) for the underlying APIs.

---

[← UI](UI) · [StateMachine →](StateMachine)

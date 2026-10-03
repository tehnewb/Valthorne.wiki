[← Introduction](Home) · [JGL and JGLConfiguration →](JGL-and-JGLConfiguration)

This guide takes you from an empty Java project to a running Valthorne window. You can use either Gradle or Maven; both examples use Valthorne **1.0.0.0** from Maven Central.

1. [Install Java](#1-install-java)
2. [Add Valthorne](#2-add-valthorne)
3. [Create the application](#3-create-the-application)
4. [Run it](#4-run-it)
5. [Understand the application lifecycle](#5-understand-the-application-lifecycle)

## 1. Install Java

Install a **JDK 25** distribution, such as [Eclipse Temurin](https://adoptium.net/temurin/releases/?version=25). Make sure your IDE's project SDK and build tool also use JDK 25.

Check your terminal with:

```shell
java -version
javac -version
```

Both should report version 25. If they don't, update your `JAVA_HOME` and `PATH`, then open a new terminal. The JDK includes the compiler needed to build your game.

Valthorne is a desktop library for Windows, macOS, and Linux. Its published dependency includes the native libraries it needs, so Gradle or Maven will download those along with the Java library.

## 2. Add Valthorne

Create a project folder, for example `my-valthorne-game`, and choose one of the following build tools. The files shown here belong in your own game project.

### Gradle

Use **Gradle 9.1.0 or later** for Java 25 support. The example below uses the Groovy build format (`build.gradle`).

Create `settings.gradle` in the project folder:

```groovy
rootProject.name = 'my-valthorne-game'
```

Create `build.gradle` beside it:

```groovy
plugins {
    id 'application'
}

repositories {
    mavenCentral()
}

dependencies {
    implementation 'io.github.tehnewb:Valthorne:1.0.0.0'
}

java {
    toolchain {
        languageVersion = JavaLanguageVersion.of(25)
    }
}

application {
    mainClass = 'MyGame'

    if (System.getProperty('os.name').startsWith('Mac')) {
        applicationDefaultJvmArgs = ['-XstartOnFirstThread']
    }
}
```

The `application` plugin adds the task that launches your game. `mainClass` names the class containing your `main` method, which we'll create next. The macOS option makes sure window creation runs on the process's first thread.

If your IDE created a Gradle wrapper (`gradlew` and `gradlew.bat`), use it to run the project. If you started with an empty folder, [install Gradle](https://docs.gradle.org/current/userguide/installation.html) and generate the wrapper from that folder:

```shell
gradle wrapper --gradle-version 9.3.1
```

The wrapper lets you use the same Gradle version whenever you build this project. If you already have a wrapper, check its version with `./gradlew --version` on macOS/Linux or `.\gradlew.bat --version` in Windows PowerShell.

### Maven

Use Maven 3.9 or later, running on JDK 25. If Maven isn't installed, follow the [Maven installation instructions](https://maven.apache.org/install.html). Check which Java installation Maven uses with:

```shell
mvn -version
```

Create this `pom.xml` in your project folder:

```xml
<?xml version="1.0" encoding="UTF-8"?>
<project xmlns="http://maven.apache.org/POM/4.0.0"
         xmlns:xsi="http://www.w3.org/2001/XMLSchema-instance"
         xsi:schemaLocation="http://maven.apache.org/POM/4.0.0 https://maven.apache.org/xsd/maven-4.0.0.xsd">
    <modelVersion>4.0.0</modelVersion>

    <groupId>example</groupId>
    <artifactId>my-valthorne-game</artifactId>
    <version>1.0-SNAPSHOT</version>

    <properties>
        <maven.compiler.release>25</maven.compiler.release>
        <project.build.sourceEncoding>UTF-8</project.build.sourceEncoding>
    </properties>

    <dependencies>
        <dependency>
            <groupId>io.github.tehnewb</groupId>
            <artifactId>Valthorne</artifactId>
            <version>1.0.0.0</version>
        </dependency>
    </dependencies>

    <build>
        <plugins>
            <plugin>
                <groupId>org.apache.maven.plugins</groupId>
                <artifactId>maven-compiler-plugin</artifactId>
                <version>3.14.1</version>
            </plugin>
            <plugin>
                <groupId>org.apache.maven.plugins</groupId>
                <artifactId>maven-dependency-plugin</artifactId>
                <version>3.8.1</version>
            </plugin>
        </plugins>
    </build>
</project>
```

Maven uses Maven Central by default. The compiler plugin builds the application for Java 25, and the dependency plugin lets us copy its runtime libraries when launching from a terminal.

If you're adding Valthorne to an existing Maven project, merge the dependency, Java version, and plugin settings into its existing sections.

## 3. Create the application

Both build tools look for Java source files under `src/main/java`. Create that directory and add a file named `MyGame.java`:

```java
import valthorne.Application;
import valthorne.JGL;
import valthorne.Keyboard;
import valthorne.Window;
import valthorne.graphics.Color;

/**
 * A first Valthorne application with a navy background and simple held-key
 * input. Hold Space for black; press Escape to close through normal cleanup.
 * JGL manages updates, rendering, and shutdown on the main application thread.
 */
public final class MyGame implements Application {

    /**
     * Opens the game window and runs the application until it closes.
     *
     * @param args unused command-line arguments
     */
    public static void main(String[] args) {
        /*
         * Start the application on the main thread so window creation and
         * the rendering loop share the same thread.
         */
        JGL.init(new MyGame(), "My Valthorne Game", 1280, 720);
    }

    @Override
    public void init() {
        // Load assets and create rendering resources here.
    }

    @Override
    public void update(float delta) {
        if (Keyboard.isKeyDown(Keyboard.ESCAPE)) Window.requestClose();
    }

    @Override
    public void render() {
        Window.clear(Keyboard.isKeyDown(Keyboard.SPACE) ? Color.BLACK : Color.NAVY);
    }

    @Override
    public void dispose() {
        // Release resources your application created here.
    }
}
```

`Keyboard.isKeyDown(...)` reads held input after JGL processes native events. The Space action is continuous, so polling fits it. Escape requests normal shutdown; holding it briefly can request closing more than once without creating multiple cleanup calls. Use release events for toggles that must happen once per action, as shown on the input page.

`Application` defines the four callbacks Valthorne uses to run your game. Passing `new MyGame()` to `JGL.init` gives it the application to run. The remaining arguments set the window title and its initial width and height.

This example has no package declaration. If you place the class in a package, use its full name when launching it. For example, a class in `example.game` would use `example.game.MyGame` as Gradle's `mainClass` and as the class name in the Java commands below.

You can create `src/main/resources` alongside the Java directory when you start adding images, sounds, or other assets.

## 4. Run it

Run these commands from your game project's root folder. The first build needs an internet connection to download dependencies.

### With Gradle

In Windows PowerShell:

```powershell
.\gradlew.bat run
```

On macOS or Linux:

```shell
./gradlew run
```

The Gradle configuration above applies the required macOS launch option automatically.

### With Maven

Compile the application and copy its runtime dependencies:

```shell
mvn compile dependency:copy-dependencies
```

Then launch it using the command for your operating system.

**Windows:**

```powershell
java -cp "target/classes;target/dependency/*" MyGame
```

**Linux:**

```shell
java -cp "target/classes:target/dependency/*" MyGame
```

**macOS:**

```shell
java -XstartOnFirstThread -cp "target/classes:target/dependency/*" MyGame
```

The classpath contains your compiled application and its downloaded libraries. Windows separates the two locations with a semicolon; macOS and Linux use a colon.

### From an IDE

Import the project using its Gradle or Maven build file, let dependency synchronization finish, and run the `main` method in `MyGame`. Use JDK 25 for the run configuration. On macOS, add `-XstartOnFirstThread` to the **VM options** when running the class directly.

You should see a 1280 × 720 window titled **My Valthorne Game** with a navy background. Hold Space to turn it black, then release Space to return to navy. Press Escape or close the window to end the application through normal cleanup. This gives you a visible input check before adding images or other resources.

## 5. Understand the application lifecycle

Once `JGL.init` starts, it runs the application's loop. The call returns after the window closes and shutdown finishes.

| Method | When it runs | What belongs here |
| --- | --- | --- |
| `init()` | Once, after the window and enabled native systems are initialized. | Create rendering resources, load assets, and set up the initial game state. |
| `update(float delta)` | Once per frame, before rendering. | Handle gameplay, advance timers, and update positions. |
| `render()` | Once per frame, after updating. | Clear the previous frame and draw the current one. |
| `dispose()` | During shutdown, after successful application initialization. | Release textures, fonts, sounds, and other resources owned by your game. |

`delta` is the elapsed time in **seconds**, not milliseconds. At around 60 frames per second, it will usually be close to `0.0167`. Movement and other time-based behavior can use that value to account for the time between frames.

Create graphics resources inside `init()`, when the graphics context is ready. The constructor runs before `JGL.init` has created the window, so it is too early for graphics operations. Clear the window at the start of `render()`, then draw your content. Release your application's resources in `dispose()`; Valthorne handles shutting down its own window and native systems.

## If something doesn't work

| Problem | Check |
| --- | --- |
| Java reports an unsupported class version, or compilation rejects release 25. | Check `java -version`, `javac -version`, the build tool's Java version, and your IDE's project SDK. Use JDK 25 throughout. |
| Gradle fails before compiling the application. | Check the wrapper version. Java 25 support starts with Gradle 9.1.0. |
| The IDE cannot resolve `valthorne` imports. | Reload the Gradle or Maven project and check that dependency downloads succeeded. The artifact name is `Valthorne`, with a capital V. |
| Java cannot find `MyGame`. | Build first, run from the project root, and check the class name and package. |
| Startup fails on macOS. | Add `-XstartOnFirstThread` to the JVM's options, before the class name. |
| Startup reports a missing native library or graphics initialization failure. | Run with the complete runtime classpath and check that your graphics drivers and platform are compatible. Copying only the Valthorne JAR is insufficient. |

For the underlying APIs, see [Application](https://github.com/tehnewb/Valthorne/blob/main/src/main/java/valthorne/Application.java), [JGL](https://github.com/tehnewb/Valthorne/blob/main/src/main/java/valthorne/JGL.java), and [Window](https://github.com/tehnewb/Valthorne/blob/main/src/main/java/valthorne/Window.java). Build-tool references: [Gradle's Java compatibility table](https://docs.gradle.org/current/userguide/compatibility.html) and [Maven's compiler release setting](https://maven.apache.org/plugins/maven-compiler-plugin/examples/set-compiler-release.html).

[← Introduction](Home)

# Painterly

A live wallpaper for macOS with swappable brushstroke scenes, built with Swift and Metal. Early work in progress.

## Build and test

You need macOS 15 or later and Swift 6.3 or later. The Command Line Tools are enough to build and run the app. Running the tests needs Xcode.

```sh
swift build
swift test
```

To build the app and open it:

```sh
scripts/package.sh
open build/Painterly.app
```

It covers your desktop picture until you quit, and doesn't change your wallpaper setting. Pause or quit it from the paintbrush in the menu bar. It stops drawing by itself while other windows cover the artwork, and while the screen is asleep or locked. Choose how big the artwork is under Size, or drag the slider there for anything in between. Lakeside changes with the seasons, following the date and the hemisphere your time zone is in. Choose one under Season to keep it all year. Lakeside and Koi Pond also follow the time of day. Choose sunrise, day, sunset or night under Time of Day to keep it that way. Choose 60, 30 or 15 frames a second under Frame Rate. Low Power Mode always uses 15. Choose Open at Login to have it start by itself. While developing, `swift run Painterly` starts it without packaging, and Control-C stops it.

To add scenes of your own, choose Scene > Open Scenes Folder and put `.metal` files there. They show up in the Scene menu. After editing one, choose it again to see the changes. If there's a mistake in it, Painterly tells you which line and keeps showing what it had. [Dusk.metal](Sources/Painterly/Scenes/Dusk.metal) is an example, and [Scene.metal](Sources/Painterly/Shaders/Scene.metal) shows what a scene can use.

A scene can also have parts that people turn on and off in the Scene menu. Add a line like this one to the scene, then check `sailingBoat` in an `if`. It shows up as Sailing Boat, and starts on.

```metal
constant bool sailingBoat [[function_constant(0)]];
```

You can also save a single frame as a PNG:

```sh
swift run Painterly snapshot --screen 1470x956 --seconds 12
```

Run `swift run Painterly --help` to see all the options.

Inspired by [koi-wallpaper](https://github.com/sunlesspluto/koi-wallpaper).

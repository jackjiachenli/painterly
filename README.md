# Painterly

A live wallpaper for macOS with swappable brushstroke scenes, built with Swift and Metal. Early work in progress.

## Build and test

You need macOS 15 or later and Swift 6.3 or later. The Command Line Tools are enough to build and run the app. Running the tests needs Xcode.

```sh
swift build
swift test
```

There is no wallpaper window yet, but you can render a scene to a PNG:

```sh
swift run Painterly snapshot --screen 1470x956 --seconds 12
```

Run `swift run Painterly` to see all the options.

Inspired by [koi-wallpaper](https://github.com/sunlesspluto/koi-wallpaper).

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

It covers your desktop picture until you quit, and doesn't change your wallpaper setting. Pause or quit it from the paintbrush in the menu bar. When Reduce Motion is on in System Settings → Accessibility → Display, Painterly shows a still frame. You can still change scenes. Turning Reduce Motion off resumes animation unless you paused it. It stops drawing by itself while other windows cover the artwork, and while the screen is asleep or locked. The paintbrush menu shows “Playing” or explains why animation is paused or slowed. It updates while the menu is open. If windows cover the artwork on only some displays, the menu shows how many, and the others keep playing.

Choose how big the artwork is under Size, or drag the slider there for anything in between. Lakeside changes with the seasons, following the date and the hemisphere your time zone is in. Choose one under Season to keep it all year. Lakeside and Koi Pond also follow the time of day. Choose sunrise, day, sunset or night under Time of Day to keep it that way. It draws 30 frames a second, and you can choose 60 or 15 under Frame Rate. Low Power Mode always uses 15. Choose Open at Login to have it start by itself. While developing, `swift run Painterly` starts it without packaging, and Control-C stops it.

To add scenes of your own, choose Scene > Open Scenes Folder and put `.metal` files there. They show up in the Scene menu. Save the scene you're watching and the wallpaper updates within a second. If there's a mistake, the last working version stays on screen. Click the warning triangle in the menu bar and choose Show Mistake to see what went wrong. [Making scenes](docs/making-scenes.md) explains how, with a small scene to start from.

You can also save a single frame as a PNG:

```sh
swift run Painterly snapshot --screen 1470x956 --seconds 12
```

Run `swift run Painterly --help` to see all the options.

Inspired by [koi-wallpaper](https://github.com/sunlesspluto/koi-wallpaper).

# Making scenes

A scene is one text file ending in `.metal`. It's written in the Metal Shading Language, which looks a lot like C. You don't need Xcode, or to build Painterly yourself.

![The template scene at sunset](template.jpg)

## Start from the template

1. In the Painterly menu, choose Scene > Open Scenes Folder.
2. Copy [Template.metal](Template.metal) into that folder, and name it after your scene.
3. Choose your scene in the Scene menu.
4. Change something in the file and save it. The wallpaper updates within a second. If Painterly is paused, it picks up your changes when you resume.

If there's a mistake, the last working version stays on screen and a warning triangle appears in the menu bar. Choose Show Mistake in the menu to see what went wrong. Save the fix and the triangle disappears.

## How it works

The artwork is a grid of cells with one brushstroke in each. For every cell, in every frame, Painterly calls your `scene` function and asks what that stroke looks like:

```metal
Stroke scene(float2 p, constant SceneInput &in) {
    Stroke stroke;
    stroke.colour = float3(0.1, 0.3, 0.5);
    return stroke;
}
```

That's a whole scene, though a plain blue one. The function only ever decides one stroke, so you don't draw a hill. You ask whether `p` is inside the hill, and pick the colour to match.

**Where the stroke is.** `p` is the middle of the cell. `(0, 0)` is the top left, and y gets bigger going down. The shorter side of the artwork is always 1 long, and `in.extent` is the full size, so a wide screen might be `(1.6, 1)`. Measure from the middle, `0.5 * in.extent`, to keep things centred on any screen.

**What it looks like.** A `Stroke` has these parts, and everything but the colour can be left out:

| Part | What it does |
| --- | --- |
| `colour` | Red, green and blue, each from 0 to 1 |
| `length`, `thickness` | 0 to 1, where 1 reaches across the cell |
| `angle` | How far it's turned clockwise, in radians. 0 is level, and `M_PI_2_F` is upright |
| `squareness` | 0 is an oval, 1 is a rectangle |

## Movement

`in.loop(10.0)` goes from 0 to 1 every 10 seconds, then starts again. A negative number goes backwards. For something that swings back and forth, use a sine:

```metal
float swing = sin(2.0 * M_PI_F * in.loop(10.0));
```

Always use `in.loop` for time. It makes sure nothing jumps, however long the wallpaper has been running.

## Time of day and seasons

- `in.hour` goes from 0 to 24. The sun always rises at 6 and sets at 18, and Painterly stretches the day to suit the season. Use it and your scene gets the Time of Day menu.
- `in.season` is `Season::summer`, `Season::autumn`, `Season::winter` or `Season::spring`, and `in.seasonProgress` goes from 0 to 1 as it passes. Use them and your scene gets the Season menu. Make each season end looking the way the next one starts.

## Parts people can turn off

Put a line like this at the top of the file, then check `mist` with an `if`:

```metal
constant bool mist [[function_constant(0)]];
```

It appears in the Scene menu as Mist, and starts on. A name like `sailingBoat` shows up as Sailing Boat. Give each one its own number.

## Koi

Painterly moves the fish and the ripples, and the scene paints them. Mention `in.pond` and they start swimming. [Koi Pond.metal](../Sources/Painterly/Scenes/Koi%20Pond.metal) shows how to draw them, and [Scene.metal](../Sources/Painterly/Shaders/Scene.metal) lists everything a scene is given.

## Making it look painted

- Keep most of the picture dark, with a few bright spots. They seem to glow.
- Avoid smooth, flat areas. Vary the colour and angle a little almost everywhere, as `unevenness` does in the template.
- Move slowly. Small movements are enough on a wallpaper.
- Give moving things a soft edge about one stroke wide, using `smoothstep`. With a hard edge, strokes flash on and off.
- Anything smaller than a stroke flickers, so leave it out.
- Drag the Size slider to check that it looks right both small and filling the screen.

If you've built Painterly from source, you can also save a picture at any hour and season without changing your wallpaper:

```sh
swift run Painterly snapshot --scene MyScene.metal --hour 19 --season autumn
```

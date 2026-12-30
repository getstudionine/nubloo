# Drift

Live wallpapers and desktop widgets for Mac, by [studio nine](https://getstudionine.com). The wallpaper follows the real sun, moon and weather, and the widgets match it.

![The Northern setup: an aurora over a lake with dark green widgets and a matching dock](previews/northern.jpg)

> Drift is in development, so there is no download yet. You can build it yourself, see below.

## Setups

A setup changes the wallpaper and the widgets together, in one click from the menu bar.

| Golden Hour | Midnight |
|---|---|
| ![Sunset hills with apricot and cream widgets](previews/golden-hour.jpg) | ![A night sky with stars, the moon and dark blue widgets](previews/midnight.jpg) |
| Sunset hills, warm colours | Stars and the real moon, quiet dark colours |

The dock in these pictures is [Cooper](https://getstudionine.com/cooper), a separate app. The pictures use sample data.

## Widgets

31 widgets for time, calendar, weather, music, battery and your Mac, in 11 styles.

![Drift's widgets: clocks, calendars, weather, music players, batteries and gauges](previews/widgets.jpg)

Pick them in Widget Studio, change the style, colour and type, and drag them where you want them. Surprise Me makes a new mix, and Go Back brings the last desktop back.

![Widget Studio, with styles and colours at the top and the widgets by group](previews/studio.jpg)

## Wallpapers

- **Sky:** the sun, the moon and the weather where you are, through the day.
- **Aurora:** northern lights that take the colour of your music.
- **Your own pictures:** add them from the menu.

The wallpaper stops while windows cover it and while the Mac is asleep or locked. In Low Power Mode or with Reduce Motion on, it draws once a minute.

## Privacy

- Drift has no account.
- It works out roughly where you are from your time zone, and doesn't ask for your location.
- The weather comes from [Open-Meteo](https://open-meteo.com), which gets that rough place.
- The Up Next widget asks to read your calendar. Your events stay on your Mac.

## Build it

You need a Mac with Apple silicon, macOS 14 or later, and Xcode or its Command Line Tools.

```sh
git clone https://github.com/getstudionine/drift.git
cd drift
scripts/build-app.sh --run
```

This builds `build/Drift.app` and opens it. Drift lives in the menu bar. To run the checks:

```sh
swift run DriftChecks
```

## Licence

© 2026 studio nine. All rights reserved.

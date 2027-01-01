# Nubloo

Live wallpapers and desktop widgets for Mac, by [studio nine](https://getstudionine.com). The wallpaper follows the real sun, moon and weather, and the widgets match it.

![The Northern setup: an aurora over a lake with dark green widgets and a matching dock](previews/northern.jpg)

> Nubloo is in development, so there is no download yet. You can build it yourself, see below.

## Setups

A setup changes the wallpaper and the widgets together, in one click from the menu bar.

| Golden Hour | Midnight |
|---|---|
| ![Sunset hills with apricot and cream widgets](previews/golden-hour.jpg) | ![A night sky with stars, the moon and dark blue widgets](previews/midnight.jpg) |
| Sunset hills, warm colours | Stars and the real moon, quiet dark colours |

The dock in these pictures is [Cooper](https://getstudionine.com/cooper), a separate app. The pictures use sample data.

## Widgets

42 widgets for time, calendar, weather, music, battery, photos and your Mac, in 12 styles.

![Nubloo's widgets: clocks, calendars, weather, music players, batteries and gauges](previews/widgets.jpg)

Pick them in the Widget Picker, change the style, colour and type, and drag them where you want them. Match Widgets to Wallpaper makes a set in the colours of your picture, and Put My Widgets Back undoes it.

## Pulse

Light rises from the bottom of the wallpaper with the bass, voices and drums of the song that is playing, in the colour of its cover. It works with any app that plays sound. Pulse is off until you turn it on, and needs macOS 14.2 or later.

## Wallpapers

- **Sky:** the sun, the moon and the weather where you are, through the day.
- **Aurora:** northern lights that take the colour of your music.
- **Photos:** the photos of the day, and places from Wikimedia Commons. Each one is downloaded when you choose it.
- **Your own pictures:** add them in the window or from the menu. They stay on your Mac.

The wallpaper stops while windows cover it and while the Mac is asleep or locked. In Low Power Mode or with Reduce Motion on, it draws once a minute.

## Privacy

- Nubloo has no account.
- It works out roughly where you are from your time zone, and doesn't ask for your location.
- The weather comes from [Open-Meteo](https://open-meteo.com), which gets that rough place.
- The photos come from Bing and [Wikimedia Commons](https://commons.wikimedia.org).
- Pulse asks to hear what your Mac plays. It listens only while a song plays and the wallpaper is in sight, and the sound is never kept or sent anywhere.
- The Up Next widget asks to read your calendar. Your events stay on your Mac.

## Build it

You need a Mac with Apple silicon, macOS 14 or later, and Xcode or its Command Line Tools.

```sh
git clone https://github.com/getstudionine/nubloo.git
cd nubloo
scripts/build-app.sh --run
```

This builds `build/Nubloo.app` and opens it. Nubloo lives in the menu bar. To run the checks:

```sh
swift run NublooChecks
```

## Licence

© 2027 studio nine. All rights reserved.

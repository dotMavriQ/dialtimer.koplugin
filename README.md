# dialtimer

A countdown timer for KOReader that you read at a glance: a black wedge that shrinks back to 12 o'clock as time runs out. With Pomodoro.

The idea comes from the red-disc desk timers, the Time Timer being the best known. I kept not buying one, so I made one for my Kindle.

- **Dial.** Tap it to start or pause. It holds 60 minutes, and minutes count up anti-clockwise, so 15 minutes is the top-left quarter.
- **Presets.** 5, 10, 15, 25, 45 and 60 minutes.
- **Pomodoro.** 25 minutes of focus, 5 minutes of break, 15 after every fourth focus.
- **Updates.** How often the dial moves: Smooth (every 5 seconds), Balanced (every 15, the default) or Frugal (once a minute).

The device is kept awake while a timer runs and allowed to sleep again when it stops.

## Install

1. Exit KOReader so the device shows up as a drive.
2. Copy this folder to `koreader/plugins/dialtimer.koplugin`.
3. Start KOReader and open **Tools → Dial timer**. You can also bind **Dial timer** to a gesture.

To remove it, delete the folder.

## Easy on e-ink

An e-ink screen uses no power to hold a picture, only to change it. So the dial is solid black and is redrawn on its own with the fast black-and-white refresh, every 15 seconds on Balanced. The minutes under it change once a minute. In the last two minutes the dial moves every 5 seconds, except on Frugal. A full refresh every 5 minutes clears the ghosting the fast one leaves behind.

## Develop

KOReader has a desktop build that runs the same Lua in a window. Unpack a release tarball (`koreader-linux-x86_64-*.tar.xz` from [koreader/koreader](https://github.com/koreader/koreader/releases)) into `koreader-desktop/`, then:

```
test/run.sh        # a window at Paperwhite proportions, opens the timer
test/run.sh auto   # headless: a 3-minute timer, logs every screen refresh
test/run.sh kindle # headless: pretends to be a Kindle, checks keep-awake and sleep handling
```

`test/render_disc.lua` draws the dial at full Paperwhite resolution to PNG files.

## Tested on

KOReader v2026.07.1 on a Kindle Paperwhite (11th generation), and in KOReader's desktop build at the same proportions.

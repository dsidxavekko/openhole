# OpenHole

[![Tests](https://github.com/dsidxavekko/openhole/actions/workflows/test.yml/badge.svg)](https://github.com/dsidxavekko/openhole/actions/workflows/test.yml)
[![Release](https://img.shields.io/github/v/release/dsidxavekko/openhole)](https://github.com/dsidxavekko/openhole/releases/latest)
[![License: MIT](https://img.shields.io/badge/license-MIT-blue.svg)](LICENSE)

You are a hole in the ground. Swallow people, cars, trees and whole buildings, grow, and
eat a procedurally generated city before the clock runs out.

An open source game in the spirit of hole.io, made with Godot 4.7 for Android, and it also
runs on PC and in the browser. It works offline, with no ads, no tracking and no purchases,
in English and Ukrainian.

**[Download the APK](https://github.com/dsidxavekko/openhole/releases/latest)** ·
**[Play in the browser](https://dsidxavekko.itch.io/openhole)**

<p>
  <img src="docs/screenshots/menu.png" width="190" alt="Main menu with the game modes">
  <img src="docs/screenshots/match.png" width="190" alt="A building breaking apart into the hole">
  <img src="docs/screenshots/port.png" width="190" alt="The Port map: container stacks falling into the hole">
  <img src="docs/screenshots/team.png" width="190" alt="Team mode, 3v3, with the confetti effect">
</p>

## Modes
| Mode | Goal |
|---|---|
| **Classic** | 2 minutes against bots, the biggest hole wins. Eaten holes come back. |
| **Solo** | Alone in the city: eat as much of it as you can in 2 minutes. |
| **Battle** | Last hole standing while the safe zone shrinks. |
| **Team** | 2v2 or 3v3 with bots on both sides, the team with more points wins. |
| **Daily challenge** | Solo in a city that is the same for everyone that day, with a twist of the day. |
| **Friend's code** | The same city as your friend, with their result to beat. |

## Shift: swap the roles
<img src="docs/screenshots/shift.png" width="190" align="right" alt="Shift: the hole turns small, fast and dangerous">

One button turns the hunted into the hunter. For 3.5 seconds your hole:
- becomes small and fast, and nobody can eat it;
- swallows **any** other hole it dives into, however big (a shield still protects);
- gets nothing from the city, and its other power-ups wait.

Then it takes 8 seconds to recharge. A hole eaten this way implodes and cracks the buildings
around it, and several in a row build a chain worth up to +100 % points. Bots on Normal and
Hard have a Shift of their own.

The mechanic was made for [GitHub Game Off 2026](https://itch.io/jam/game-off-2026), whose
theme was SHIFT.

<br clear="right">

## What else is in the city
- **Everything falls apart.** Buildings, buses, rocks and trees break into chunks. A hole too
  small for a skyscraper can still bite pieces off it.
- **Chain explosions:** gas cylinders, fuel barrels and petrol stations blow up, wreck the block
  and set each other off.
- **Eight maps:** day city, suburb, night, Mexico City, winter, a railway with an edible train,
  a port with container stacks and ships, and an airport where planes land and take off.
- **Surprises:** a golden truck, a meteor or a giant robot in every match with rivals.
- **Weather:** some matches bring fog, rain or a wind that speeds up the traffic. Now and then a
  hurricane crosses the city and blows points out of every hole it covers, unless you Shift.
- **Best-moment replay:** after a match, watch five seconds of your biggest bite or finest kill,
  and save it as an animated GIF, or share it straight from the phone.
- **A ghost of your best run** to race in Solo and the Daily challenge.
- **Six power-ups:** magnet, speed, giant, shield, extra time and freeze.
- **Perks** before a match, if you want one: a longer Shift, a head start or a stronger magnet.
  They keep separate records.
- **Goals:** daily missions, a weekly challenge, a crown on the leader with a bounty,
  15 achievements (three of them secret), and skins, trails and swallow effects to unlock.
- **Living skins:** a maw with spinning teeth and grabbing tongues, an eye that watches your
  next meal, a swirling black hole and an octopus.

## Controls
| | Move | Shift | Pause |
|---|---|---|---|
| Touch | drag anywhere | SHIFT button | pause button, Back |
| Keyboard | WASD or arrows | Shift | Esc, P |
| Gamepad | left stick or D-pad | X, RB or right trigger | Start |

Joystick size and sensitivity, a left-handed layout, screen flashes, camera shake and
vibration can be changed in the settings. On phones, Medium graphics aim for a steady 60 FPS,
and Low (30 FPS) is there for weaker devices.

## Install
Get the APK from [Releases](https://github.com/dsidxavekko/openhole/releases/latest) and allow
installing from unknown sources when Android asks. It needs an arm64 phone.

Versions since 0.6.0 update in place and keep your records. Versions 0.5.5 and older had a
different signature: uninstall them first, which erases the local save.

What changed in each version is listed in [Releases](https://github.com/dsidxavekko/openhole/releases).

## Build
You need Godot 4.7. An Android build also needs the matching export templates, the Android SDK
build-tools, JDK 17+ and a debug keystore. The Makefile looks in the usual places; override them
with `make GODOT=... ANDROID_HOME=... KEYSTORE=...`.

```sh
make run-pc   # play on PC
make test     # load check and headless logic tests
make smoke    # a full bot-driven match without graphics, MODE=classic|solo|battle|daily|team
make apk      # debug APK in build/openhole.apk
make install  # install and launch it on a connected phone
make web      # browser build in out/web; make serve-web to try it
```

Screenshots for development:

```sh
godot --path . --rendering-driver opengl3 -- --screenshot=menu.png
godot --path . --rendering-driver opengl3 -- --autoplay --mode=classic --theme=port --screenshot=match.png --shot-delay=18
godot --path . --rendering-driver opengl3 -- --autoplay --mode=classic --weather=fog --screenshot=fog.png
godot --path . --rendering-driver opengl3 -- --autoplay --mode=classic --replay --gif   # saves the best moment to user://exports
```

## How it works
**Swallowing.** The ground is one solid collider, and the holes are cut out in its shader. An
object that fits and overlaps a hole stops colliding with the ground, tips over towards the
middle and falls. Below the surface it counts as eaten.

**Falling apart.** `Fracture` cuts a model into irregular chunks with random planes on worker
threads. `Demolition` swaps a building for its chunks and remembers which chunk rests on which,
so when the hole takes the lower ones, the upper ones come down.

**The code.** Scenes are nearly empty and everything is built from scripts. `scripts/game.gd`
runs a match, with its parts in `scripts/game/`; `scripts/core/` holds pure rules covered by
headless tests; `scripts/world/` builds the city. All sounds and music are synthesised in code,
so there are no audio files.

## License
Code: MIT, see [LICENSE](LICENSE). 3D models: Kenney, CC0. Font: Rubik, SIL OFL 1.1. Details
are in [CREDITS.md](CREDITS.md).

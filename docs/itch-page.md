# itch.io page text (ready to paste)

**Title:** OpenHole

**Tagline:** You are a hole eating a city. One button and the hunted becomes the hunter.

---

## Description

OpenHole is an open-source hole-eating city game, built for GitHub Game Off 2026.

You are a hole in the ground. Swallow people, cars, trees and whole buildings, grow
bigger and eat a procedurally generated city before the clock runs out. Buildings
break into chunks and collapse into you; bigger holes hunt smaller ones.

Then press **SHIFT**.

For 3.5 seconds your hole turns small and fast. Nobody can eat you. You eat nothing
of the city. But you swallow **any** hole you dive into, however big it is. The
giant that was chasing you a second ago is now your prey, and the bots nearby
freeze in surprise before they run.

After that you are a normal hole again and must wait 8 seconds for the next Shift.
Choose the moment well.

**Modes:** Classic (2 minutes vs bots, biggest hole wins), Solo, Battle (last hole
standing, the safe zone shrinks), Team (2v2 or 3v3) and a Daily challenge. Shift works
in all of them. Send a friend the code of your result and they can try to beat it.

**Maps:** a sunny day city, a warm suburb, a moonlit night city, sandy
**Mexico City** with terracotta low-rise blocks and a low golden sun, a snowy winter, a
**Railway** with an edible train, a **Port** with container stacks
and ships, and the new **Airport**, where planes land and take off. Cars, people
and props take their colours from the map, and every Daily challenge picks one.

## Theme: SHIFT

We read SHIFT as a **shift of roles**. In a hole-eating game size decides everything:
the big one hunts and the small one hides. Shift turns that around on purpose.
Being small becomes the dangerous state, and you pay for it:

- you shrink to 0.45× your size and move 25 % faster;
- you cannot be eaten, and the Battle zone cannot hurt you;
- you swallow any hole once you reach its inner half (shielded holes are still safe);
- you eat nothing of the city, so you stop growing while shifted;
- your other power-ups are paused until Shift ends;
- then 8 seconds of cooldown.

It is a button, not a random pick-up. You decide when to swap sides.

And the bots know it too: on **Normal** difficulty they shift sparingly (about
once per half a minute), and on **Hard** they use it freely — they slip away from
a bigger hole at the last moment, or dive into one that got careless. In Classic
the bot you shift-eat comes back out for revenge and hunts you for a while. Land
a Shift kill yourself and the game drops into a short slow-motion close-up, while
the swallowed hole implodes into a shockwave that cracks nearby buildings and
throws chunks around. Every hole-vs-hole kill shows up in a kill feed, kills in
quick succession build a swap chain worth up to +100 % points, the results screen
counts your Shifts, Shift kills, biggest bite and best combo, and three Shift
kills unlock the purple **Phase** skin. The very first match teaches Shift: a
bigger hole appears close by and time slows down until you press the button.

## What's new since launch

- **v0.10.0** — living skins (a toothy maw with grabbing tongues, an eye, a black hole,
  an octopus), chain explosions, a replay of your best moment, an Airport map where
  planes land and take off, and many more colours for cars and houses.
- **v0.9.0** — much smoother play; friend's codes, a ghost of your best run, a Team
  mode, a Port map, mid-match events (golden truck, meteor, giant robot), perks, and
  trails and swallow effects to unlock.
- **v0.8.5** — a Railway map with a train you can eat wagon by wagon, a crown on
  the leader with a bounty for eating it, a weekly challenge that unlocks two
  skins, and music with its own volume slider.
- **v0.8.1** — fixes from your feedback: buildings that hide your hole turn
  see-through, the results screen fits in fullscreen, the first Shift hint is
  readable on white sidewalks, Easy and Normal bots start slower, and a shifted
  hole can catch the biggest ones.
- **v0.8.0** — every Daily now has a twist (Sprint, No power-ups, Power rain or
  Head start) and three missions. New instant power-ups: Time (+10 s) and
  Freeze (bots stop for 3 s). A Winter map, a copyable result code,
  joystick size and sensitivity settings, and Battle fixes (bonuses and bots stay
  inside the shrinking zone, no false win after being eliminated).
- **v0.7.0** — the Low graphics preset now targets weaker phones: 30 FPS,
  no dynamic shadows, simpler ground and half as many particles. Changes apply
  immediately in a match. If the frame rate stays low, the game suggests Low
  once without switching automatically. A Shift blast no longer cuts building
  meshes synchronously, and the final volume adjustment is saved reliably.
- **v0.6.5** — a bug-fix pass: the kill feed could freeze a match in Battle and
  Classic, both map arrows in Settings walked forward, chunks of a building that
  fell beside the hole could stay hanging in the air, and a Shift that is worth
  no points still counted towards the Solo medal. The SHIFT button label is
  translated, the skin grid no longer jumps and the volume slider writes to the
  save file far less often.
- **v0.6.0** — a how-to-play sheet on first launch, a stats screen with 15
  achievements and a daily streak, graphics quality presets for phones, a
  left-handed layout and a screen-flash toggle; Solo counts the city by value
  and awards medals; bots have three rival personalities and big holes no
  longer move faster than everyone else.
- **v0.5.5** — a Shift kill implodes into a shockwave that cracks buildings and
  throws chunks; the first match teaches Shift with a bigger hole and slow motion;
  the results screen shows your biggest bite, best combo and best swap chain;
  gamepad support and keyboard/gamepad menu navigation.
- **v0.5.0** — bots on Normal shift too (sparingly); shift-eaten bots in Classic
  come back out for revenge; quick Shift kills build a swap chain worth up to
  +100 % points; a one-time SHIFT hint in the first match; the Daily card counts
  your Shifts; new sounds for combos, collapses and respawns.
- **v0.4.0** — Mexico City map; buildings pick models that fit their height instead
  of being stretched; map colour palettes for cars, people, props and debris.
- **v0.3.x** — night map; detailed streets (zebra crossings, tiles, manholes);
  juicier swallowing (bursts, shrinking fall, softer dust); bots hunt breakable
  buildings and slide along walls; the city percentage now counts whole objects;
  no more chunks hanging in mid-air; smoother play on phones.
- **v0.3.0** — Shift for Hard bots, slow-motion Shift kills, kill feed, Shift stats
  on the results screen, Phase skin.

## Controls

- **Touch:** drag anywhere to move (floating joystick). **SHIFT** button in the bottom-left corner.
- **PC / browser:** WASD or arrow keys to move (mouse drag works too). **Shift** key to shift.
- **Gamepad:** left stick or D-pad to move, X / RB / right trigger for Shift, Start to pause; the menus work with the D-pad and A / B.

## Credits

- Code: MIT license. Source: <https://github.com/dsidxavekko/openhole>
- 3D models: [Kenney](https://kenney.nl) (CC0)
- Font: Rubik (SIL Open Font License 1.1)
- Sound effects are synthesised in code
- Made with Godot Engine 4.7

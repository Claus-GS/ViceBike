# Vice Bike 0.7.1

Wheelies with a balance meter, bunny hops, flips and spins, a trick combo score and a manual gearbox for motorbikes,
quads and bicycles in GTA VI story mode. Needs ViceHook 0.24.0 or newer. The gears need `ViceShift.asi` from Vice
Shift 1.5.0 or newer in the mods folder beside `ViceHook.dll`; the rest works without it.
https://github.com/Claus-GS/ViceBike

| Pad | Keyboard | |
|---|---|---|
| Throttle, then left stick up and down in one quick stroke | | Kickstart, on a bike whose engine is off |
| Throttle + left stick back | | Wheelie (first or second gear on a motorbike) |
| Brake + left stick forward | | Stoppie |
| Left stick back / forward, throttle, brake | | Keep the balance meter's needle in the middle |
| R3 (right stick pressed in), held then let go | `key_hop` | Bunny hop (the menu turns it off) |
| Left stick in the air | | Back / front flip, spin left / right |
| R1 + left stick left / right in the air | | Barrel roll |
| Circle / Square | Page Up / Page Down | Shift up / down |
| L1, held | `key_clutch` | Clutch: let it out with the revs up for a clutch-up wheelie |
| R1 + D-pad down held half a second | F11 | Menu |

- **The guide** (as the mod comes; "Game's own wheelie, the dial as a guide" in the menu): the wheelie and the
  stoppie are the game's own and the mod pushes nothing. Once the front is up the dial shows where the nose
  really is, from 6 degrees at DOWN to 62 at OVER, and a green spot where the wheelie is at its best at the speed
  you are going: about 44 degrees up to 30 km/h, 37 at 55, 30 at 80 and 24 from 100 (measured on a Sanchez: over
  that angle the game gives the bike less and less drive). Keep the dot in the green and the wheelie keeps
  pulling; it scores more there too. Turn the guide off for the wheelie the mod carries itself:
- **Wheelies and stoppies** (the mod's own, with the guide off): once the front is up a balance meter shows (a small round dial just right of the bike;
  `meter_x` and `meter_y` in `config.lua` move it), with a **green spot** where the bike
  balances just now. The spot goes with the speed, like a gauge: the faster the wheelie, the further up the meter
  it is and the higher the nose rides; slow down and it comes back down. Keep the needle on it. The **stick** is
  the quick correction (a flick counts at once), and pushed forward it pulls the front down. Ride it like a real one: the **throttle**
  carries it (more lifts the front and gathers speed, less drops it and slows; what holds the needle still is about
  what holds the speed), the **brake**
  (or Cross) brings it down fast when it is going over, and the **stick** only trims. Wide open it goes over the
  back in about two seconds. A **stoppie** goes by the same rules the other way round: the brake with the stick
  forward starts and carries it, the throttle lets it down, and its spot comes down the meter as the bike slows. It gets livelier the longer you hold it. Off the back end the bike loops out (a bail;
  `loop_out = false` only drops the front); off the front end the front comes down gently. The **wheelie difficulty**
  slider in the menu (1 to 10, 5 by default) is how hard it is to keep: at 1 a wheelie holds by itself on the
  throttle, at 10 it is all yours and the needle is lively.
- **Bunny hop**: (`hop_flick = true` in `config.lua`: a flick of the left stick back and at once forward hops
  too, the quicker the higher.) Hold R3 to preload
  (a bar shows) and let go to pop. Works from a wheelie, and just after a ramp's lip for
  a bigger jump.
- **Air tricks**: flips, spins and barrel rolls. Let go of the stick and the bike finishes the turn and lines itself
  up for the landing (`air_assist`). A clean landing is held steady; a perfect one scores a bonus. Landing crooked is
  a bail.
- **Combo score**: every trick adds points and one to the multiplier; the same trick again is worth less. A wheelie
  between jumps keeps the combo going. On the ground it banks after a moment; a bail loses it. Your best is kept.
- **Kickstart**: a motorbike or quad you get on has its engine off, whatever you press. Touch the throttle and a
  small dial shows where the balance meter is; the left stick is the kick lever: up, then down in one quick
  stroke is a kick (a slow push is none). How many it takes isn't shown: one or two on a bike in good shape, up
  to four on a wreck, always one on a bike you switched off in the last minute and a half. A bike left running
  needs none: one you got off with the exit button (Triangle, `pad_exit`) tapped, one you were thrown off, one
  you took from its rider. Hold the button as you get off and the bike counts as switched off. (`kick_stick = "right"` puts the kick on the right stick, where it moves the
  camera too.) `kickstart = false`
  (or the menu) leaves the game's own start. If the game doesn't keep the engine off, the mod gives the
  kickstart up and says so in `ViceHook.log`.
- **Gears** on motorbikes (6) and quads (5): a real limiter in each gear, a quick shift, refused over-rev downshifts,
  short gears that pull harder, a clutch.
- The hop button and, with gears, the shift buttons and L1 are kept from the game (needs `ViceShift.asi`).

The menu's changes are kept, also through updates. `config.lua` has the starting values and what the menu doesn't
(buttons, keys, `skip_models`). Save it while the game runs and the mod reloads. With Vice Shift installed too, it
leaves bikes, quads and bicycles to Vice Bike (Vice Shift 1.5.0 or newer).

If something's off, `ViceHook.log` in the mods folder has a line from `Vice Bike` saying why. `debug = true` logs
what the mod sees ten times a second.

MIT licence (LICENSE). A fan-made mod, not affiliated with Rockstar Games or Take-Two Interactive.

## If something feels wrong

The mod records every wheelie, hop and jump to `bikelog-<model>.csv` in this folder ("Record rides (for tuning)" in the
menu turns that off), and `ViceHook.log` gets a line for each wheelie saying how it ended. Send both with your report.

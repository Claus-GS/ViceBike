# Vice Bike

**Wheelies, bunny hops and air tricks** for motorbikes, quads and bicycles in GTA VI story mode on PC, with a
**balance meter** you keep centred to keep a wheelie going (like a skating game's manual), a **trick combo score**,
and a **manual gearbox** like [Vice Shift](https://github.com/Claus-GS/ViceShift)'s. A
[ViceHook](https://github.com/0x000NULL/vicehook) mod.

- **A guide for the game's own wheelie.** As the mod comes, the wheelie and the stoppie are the game's and the mod
  pushes nothing: a small round dial right of the bike shows the nose's real angle and, in green, the best angle
  at the speed you are going (as high as the nose can ride while the engine still pulls: lower the faster you
  go). `wheelie_guide = false`, or the menu, gives the wheelie the mod carries itself instead:
- **Wheelies and stoppies (the mod's own).** Throttle and the left stick pulled back bring the front up (in first or second); a hard
  brake with the stick pushed forward lifts the back. Once it's up, a balance meter shows: a small round
  dial just right of the bike. The needle drifts away from the middle by itself, faster the further out it is and the longer the wheelie
  lasts; the stick (back = more wheelie), the throttle and the brake push it back. The mod holds the bike at the
  angle the needle says. Off the back end you loop out, off the front end the front comes down gently.
- **Bunny hop.** Hold R3 (the right stick pressed in) to preload, let go to pop: a tap is a little hop, a full preload
  about a metre. It works out of a wheelie, and just after leaving a ramp's lip for more air.
- **Air tricks.** In the air the left stick flips the bike (back = backflip, forward = frontflip) and spins it
  (left / right); hold R1 and left / right rolls it instead. Let go and the bike finishes the turn you were in and
  lines itself up, wheels down, for the landing. The mod counts the turns: BACKFLIP, DOUBLE BACKFLIP, 360, 540,
  BARREL ROLL, BIG AIR...
- **Landings.** Clean, perfect (a bonus) or a bail. A clean landing is held steady for a moment, and the rider isn't
  thrown off by a hard one; a crooked landing still bails.
- **The combo.** Each trick adds its points and one to the multiplier; the same trick again in a combo is worth less.
  A wheelie between jumps keeps the combo alive. On the ground it banks after a moment (NICE, SICK, INSANE,
  LEGENDARY); a bail or a loop-out loses it. Your best is kept.
- **Kickstart.** Get on a motorbike or a quad and its engine is off. The throttle brings up a small dial; the
  left stick up, then down in one quick stroke is a kick. One or two kicks on a bike in good shape, up to four
  on a wreck, one on a bike you switched off a moment ago (Triangle held as you get off), none on a bike left running. The menu turns it off.
- **Gears** on motorbikes (6) and quads (5): a real limiter in each gear through the bike's own physics speed cap, a
  quick shift up, over-rev downshifts refused, short gears that pull harder, and a clutch on L1: rev it and let it
  out for a clutch-up wheelie. A small gear panel with a rev bar.
- In-game menu (F11, or R1 + D-pad down held), kept between sessions.

Bicycles get everything but the gears (they keep the game's pedalling).

## Requirements

- GTA VI (PC build 1.0.2.1) under a runner that ViceHook supports, and
  [ViceHook](https://github.com/0x000NULL/vicehook/releases) **0.24.0 or newer** with `ViceLua.asi` or ViceMenu.
- Nothing else: Vice Bike is a mod of its own, with its own native plugin, `ViceBike.asi` (in the zip), for the
  gears' limiter and for keeping its buttons from the game. Without the plugin the wheelies, hops and tricks all
  work and there are no gears.
- With [Vice Shift](https://github.com/Claus-GS/ViceShift) installed too: the two get on. Vice Shift leaves bikes,
  quads and bicycles alone while Vice Bike runs (from Vice Shift 1.5.0; an older one would run its own gears on them
  at the same time). With `ViceShift.asi` loaded as well, only one plugin can keep buttons from the game; if it is
  Vice Shift's, Vice Bike's buttons also do their usual job and the menu says so.

## Install

Close the game, then from a command prompt in ViceHook's folder:

```
install.bat -Mod path\to\ViceBike-0.8.0.zip
```

Or by hand: copy the zip's `asi\ViceBike.asi` into the mods folder and its `scripts\vice-bike` folder into the
mods folder's `scripts` folder, so you have `mods\ViceBike.asi` and `mods\scripts\vice-bike\main.lua`. Start the game; `ViceHook.log` should say:

```
Vice Bike 0.8.0 loaded: hop on R3 (bicycles R3), Circle up / Square down on motorbikes and quads, F11 opens the menu
Vice Bike: ViceShift.asi 1.5.0 is there: gears on motorbikes and quads, and the mod's buttons kept from the game
```

## Controls

| Pad | Keyboard | |
|---|---|---|
| Throttle + left stick back | | Wheelie |
| Brake + left stick forward | | Stoppie |
| Left stick, throttle, brake | | Keep the balance meter's needle in the middle |
| R3 (right stick pressed in), hold and let go | `key_hop` | Bunny hop (the menu turns it off) |
| Left stick, in the air | | Flip (back / forward), spin (left / right) |
| R1 + left stick left / right, in the air | | Barrel roll |
| Circle / Square | Page Up / Page Down | Shift up / down (motorbikes and quads) |
| L1, held | `key_clutch` | Clutch |
| R1 + D-pad down held half a second | F11 | Menu |

Every button and key can be changed in `config.lua`. If pulling the stick back pushes the front down on your pad,
set `invert_stick = true`.

## Settings

The menu has the ones you'll want to tune while riding, under three headings: the wheelie difficulty (one slider,
1 easy to 10 hard), hop height, flip and spin speed and the landing helps, the gears and the
clutch. `config.lua` (in `scripts\vice-bike`) has every setting with a
comment on each; save it while the game runs and the mod reloads.

## How it works

GTA VI gives a script no natives for a bike's wheelie or its rider's lean, and setting a vehicle's speed or rotation
fights the physics. So Vice Bike moves the bike the way a hand would: with small impulses
(`APPLY_FORCE_TO_ENTITY`), two equal and opposite ones at either end of the bike, which turn it about its middle
without moving it. It measures how fast the bike turns about each of its own axes from frame to frame and pushes it
towards the turning speed it wants. A hop
is one push straight up, and how high it went is learnt for each model. The gears are Vice Shift's: the plugin sets
the bike's own speed cap. [docs/HOW-IT-WORKS.md](docs/HOW-IT-WORKS.md) has the details.

## Status: first version, help wanted

0.3.0 follows two rides in the game (a quad on VODKA 0.5.5) and the second one's recording: the stick was read the
wrong way up, and 0.2.0 "learnt" its wheelie push backwards. It is tested offline against a stand-in bike
(`tests/support/bikesim.lua`), and the feel (balance point, needle speed, hop height) will want tuning on real bikes. Reports are
welcome: [open an issue](../../issues/new/choose) with the bike, your runner, the `Vice Bike` lines from
`ViceHook.log` and the ride recorder's file, `bikelog-<model>.csv` in the mod's folder (`record = true`, the default:
every frame of each wheelie, hop and jump, the newest 3000).

## Building and testing

`scripts/build.sh` lints, runs the tests and makes `dist/ViceBike-<version>.zip` (Lua 5.4, luacheck, zip). Just the
tests: `lua5.4 tools/test.lua`. No game needed: `tools/fake-game.lua` is ViceHook's stand-in for its Lua API, and
`tests/support/bikesim.lua` is a small rigid-body bike.

MIT licence. A fan-made mod, not affiliated with Rockstar Games or Take-Two Interactive.

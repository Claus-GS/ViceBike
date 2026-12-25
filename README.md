# Vice Wheelie

**Balance wheelies**, **stoppies**, a **bunny hop** on a flick of the stick and a **kickstart** for motorbikes, quads
and bicycles in GTA VI story mode on PC, as a [ViceHook](https://github.com/0x000NULL/vicehook) mod.

> [!IMPORTANT]
> **Vice Wheelie is now part of [ViceUnleashed](https://github.com/Claus-GS/ViceUnleashed)**, with manual gears and an ignition key for cars, rally stages, and a camera for helicopters and planes, all in one mod with one
> menu. Get [ViceUnleashed](https://github.com/Claus-GS/ViceUnleashed/releases/latest) instead, and take Vice Wheelie out before
> you install it (`ViceWheelie.asi` and `scripts\vice-wheelie` in the mods folder): the two can't run together.

<p align="center"><img src="docs/images/wheelie.webp" width="800" alt="Gameplay: a dirt bike pulled up into a long wheelie, with the balance dial beside the rider"></p>
<p align="center"><em>Front wheel up, and the needle kept on the green spot.</em></p>

<p align="center">
<img src="docs/images/wheelie-dial.jpg" width="32%" alt="A wheelie with the balance dial beside the bike">
<img src="docs/images/dial-closeup.jpg" width="32%" alt="The dial up close, its needle on the green spot">
<img src="docs/images/looped-out.jpg" width="32%" alt="Too far back: looped out">
</p>
<p align="center"><em>The dial beside the bike, the needle on the green 90 m in, and what too much throttle gets you.</em></p>

<p align="center"><img src="docs/images/kickstart.webp" width="800" alt="Gameplay: the rider kicks a dirt bike over and the kickstart display turns green"></p>
<p align="center"><em>The kickstart: left stick up, then down, and the engine runs.</em></p>

<p align="center"><b><a href="https://libertycity.net/files/gta-6/251134-vice-wheelie-balance-wheelies-stoppies.html">Download Vice Wheelie on LibertyCity</a></b> (1.3.0 for now), where the full ride plays as a video. <b><a href="../../releases/latest">1.5.2 is in Releases</a></b>.</p>

<p align="center"><sub>Filmed on an earlier build: the points under the dial are gone, and the kickstart's curved row of dots is now straight.</sub></p>

Throttle and the left stick pulled back bring the front wheel up. From there the wheelie is yours to keep: a dial
beside the bike shows a needle and a green spot, and the throttle, the brake and the stick keep the one on the
other, as in a skating game's manual. Give it too much and the bike loops out; too little and the front comes down.

- **A wheelie you ride, not one you hold a button for.** The throttle carries it (more lifts the front, less drops
  it), the brake brings it down and is the save when it is going over, and the stick trims it. The mod holds the
  bike at the angle the needle says, through the game's own physics.
- **It goes with the speed.** The green spot sits higher up the dial the faster you ride, and the nose rides
  higher with it. A wheelie can be ridden slow or fast: what holds the needle still follows the throttle you have
  been riding on.
- **It gets harder the longer it lasts.** The needle grows livelier by the second. One slider sets how hard the
  whole thing is, from 1 (it holds itself on the throttle) to 10 (all yours).
- **Stoppies**, by the same rules the other way round: a hard brake with the stick pushed forward lifts the back.
- **Each wheelie's length** shows when it is over, with your longest so far, or NEW BEST.
- **Or the game's own wheelie, with the dial as a guide.** Switch **Balance wheelies** off and the mod pushes
  nothing: the dial shows where the nose really is and, in green, the best angle at the speed you are going.
- **A bunny hop.** Flick the left stick from bottom to top, off a ramp's lip too for more air.
- **A kickstart.** A motorbike or a quad you get on has its engine off until you kick it over: hold the throttle,
  take the left stick up and flick it down. The lever shows on the screen, and it has a switch in the menu.
- **Controller or keyboard.** On the keyboard two keys, Z and T, lean the rider, and B hops.
- The dial is small, has no box behind it and sits just right of the bike, so your eyes stay on the wheelie.
- In-game menu (F11, or R1 + D-pad down held), kept between sessions. A line at its foot says what the row under
  the cursor does.
- Nothing of the mod's lies over the game's own screens: the pause menu, the map, the menus on D-pad down,
  left and right held, a fade to black.

Vice Wheelie grew out of Vice Bike and takes its place: the wheelie, the stoppie, the hop and the kickstart are
the ones from there, and what wasn't finished (air tricks, the trick score) is gone.

## Versions

| Version | Date | What's new |
|---|---|---|
| [1.5.2](../../releases/tag/v1.5.2) | 24 December 2026 | A bike can be walked backwards before its kick: hold the brake |
| [1.5.0](../../releases/tag/v1.5.0) | 24 December 2026 | The keyboard: Z and T balance wheelies and stoppies and kick the engine over, B hops. Gets along with other mods' menus, Xbox button names, lighter |
| [1.3.0](../../releases/tag/v1.3.0) | 24 December 2026 | Nothing of the mod's stays on the screen over the pause menu, the map or the menus on D-pad down, left and right |
| [1.2.0](../../releases/tag/v1.2.0) | 23 December 2026 | The bunny hop is on the left stick flick only. R3 is the game's look-behind button again |
| [1.1.0](../../releases/tag/v1.1.0) | 23 December 2026 | Flick the left stick from bottom to top for a bunny hop |
| [1.0.0](../../releases/tag/v1.0.0) | 23 December 2026 | The first Vice Wheelie: balance wheelies, stoppies, bunny hop and kickstart |

The full history is in [CHANGELOG.md](CHANGELOG.md).

## Help wanted: test it, improve it

Vice Wheelie is young, and it's built on a game whose insides are still being mapped. It needs more people riding it
on more bikes and more setups, and people making it better. **Testers and contributors are very welcome.**

- **Test it** and say what feels wrong or breaks: [open an issue](../../issues/new/choose) with the bike, your runner
  and pad, and the `Vice Wheelie` / `ViceWheelie.asi` lines from `ViceHook.log`. A short clip says the most.
- **Try the flick hop**: it is new and has only been tested offline so far. Say if it misses your flick, or hops when you
  didn't ask for it.
- **Tune the wheelie**: set `record = true` in `config.lua`, ride, and attach the `bikelog-<model>.csv` it writes.
  The mod's numbers come from files like that.
- **Improve it**: pull requests of any size are welcome: fixes, tuning, features, docs.
  [CONTRIBUTING.md](CONTRIBUTING.md) says how to build it and run the tests without the game.

## Requirements

- GTA VI (PC build 1.0.2.1) under a runner that ViceHook supports: VODKA, larp, VIctory or darner.
- [ViceHook](https://github.com/0x000NULL/vicehook/releases) **0.24.0 or newer**, with `ViceLua.asi` (installed by
  ViceHook's `install.bat`) or ViceMenu.
- A controller or a keyboard. On the keyboard two keys lean the rider and are the kickstart's lever (see Controls).
- Nothing else. Vice Wheelie is a mod of its own with its own small native plugin, `ViceWheelie.asi` (in the zip),
  which keeps the open menu's buttons from the game. The mod works without the plugin; those buttons then also do
  their usual job.
- Keeping buttons from the game needs a runner that reads the pad through SDL 3 (VODKA and larp do). **A DualSense under
  VODKA:** set VODKA's *Controls → Controller → PlayStation controller input* to **SDL**; on *Auto* or *Native*
  VODKA reads the pad from its raw reports and no plugin can keep a button from the game.
- It needs nothing from [Vice Shift](https://github.com/Claus-GS/ViceShift) and shares nothing with it. The two
  can be installed together; Vice Shift then runs its own gears on bikes, as it does without Vice Wheelie.

## Install

Close the game first.

**Coming from Vice Bike?** Take it out first: `install.bat -RemoveMod vice-bike`, or by hand delete
`ViceBike.asi` from the mods folder and the folder `scripts\vice-bike`. (If both are installed, Vice Wheelie waits
while Vice Bike is switched on and tells you once to take it out.) Vice Wheelie starts with its own settings.

**With ViceHook's installer** (recommended): download `ViceWheelie-<version>.zip` from
[LibertyCity](https://libertycity.net/files/gta-6/251134-vice-wheelie-balance-wheelies-stoppies.html) or from
[Releases](../../releases), then from a command prompt in ViceHook's folder:

```
install.bat -Mod path\to\ViceWheelie-1.5.2.zip
```

It installs into every mods folder it finds, and `install.bat -RemoveMod vice-wheelie` takes it out again. An
update keeps what you set in the menu; `config.lua` is replaced, so copy any edits you made to it first.

**By hand:** open the zip and copy

- `asi\ViceWheelie.asi` into the mods folder, the one with `ViceHook.dll` in it (for VODKA, `mods` next to
  `vodka.exe`);
- the `scripts\vice-wheelie` folder into that mods folder's `scripts` folder, so you end up with
  `mods\scripts\vice-wheelie\main.lua`.

Start the game. `ViceHook.log` in the mods folder should say, within a few seconds:

```
ViceWheelie.asi: 1.5.2 loaded, under ViceHook 0.24.0
Vice Wheelie 1.5.2 loaded: hop on the left stick's flick (button: none, bicycles none), kickstart on, F11 opens the menu; keyboard: lean back Z, forward T, hop B
Vice Wheelie: ViceWheelie.asi 1.5.2 is there
ViceWheelie.asi: the mod's buttons are kept from the game while it uses them (...)
Vice Wheelie: ViceWheelie.asi keeps the mod's buttons from the game
```

and, as you get on a bike, `Vice Wheelie: sanchez, motorbike (by name)` and
`Vice Wheelie: kickstart: sanchez takes 2 kicks (a new bike)`.

## Controls

| Pad | Keyboard | |
|---|---|---|
| Throttle + left stick back | Throttle + Z | Wheelie |
| Brake + left stick forward | Brake + T | Stoppie |
| Throttle, brake, left stick | Throttle held, Z (up) and T (down) | Keep the dial's needle on the green spot |
| Left stick flicked from bottom to top, off the brake | B held, then let go | Bunny hop |
| Throttle held, left stick up, then flicked down | Throttle held, T, then Z | Kickstart, on a bike you just got on |
| Brake | Brake | Before the kick: walk the bike backwards |
| R1 (Xbox: RB) + D-pad down held half a second | F11 | Menu |

On the keyboard the throttle and the brake are the game's own keys. In a wheelie hold the throttle down: it keeps the
needle still, **Z** takes it up and **T** down (in a stoppie the brake holds it, T takes it up and Z down). Let the
throttle go and the front comes down. The keys are `key_lean_back`, `key_lean_forward` and `key_hop` in `config.lua`.
Z, T and B are free in VODKA's default key bindings.

Every button and key can be changed in `config.lua`. If pulling the stick back pushes the front down on your pad,
set `invert_stick = true`.

## Riding a wheelie

1. Roll along, open the throttle wide and pull the left stick back. The front comes up and the dial shows, with the
   metres ridden in its middle.
2. Ease the throttle to about half. The needle (the bright dot) now moves by what you do, and runs away from the
   green spot by itself, faster the further off it is:
   - **more throttle** takes it up the dial (the nose up), **less** lets it down;
   - the **brake** (or Cross) brings it down: gently on the spot, hard when the needle is well over it;
   - the **stick** trims: held back it helps a little, pushed forward it pulls the front down fast, and a flick
     counts at once.
3. Keep the needle in the green. The spot moves up the dial as the bike gains speed and down as it slows, and the
   bike's nose follows the needle.
4. Off the top end of the dial (red) the bike loops out over its back wheel. Off the bottom end the front is set
   down and the wheelie is over; so is it when you slow to a walk, leave the ground for more than a moment, or lean
   over too far.

A stoppie is the same the other way round: brake hard with the stick pushed forward, and the brake carries it as
the throttle carries a wheelie. Its spot comes down the dial as the bike slows, so the back wheel is down as you
stop.

## The kickstart

Get on a motorbike or a quad and its engine is off, and stays off whatever you press. Hold the throttle and the
kick's display comes up where the balance dial sits: the word **KICK**, beside it the lever, a bright dot on a
straight row of dots that goes up and down with the left stick, and under them **LEFT STICK UP, THEN DOWN**. Take
the stick to the top, then flick it to the bottom in one quick stroke. That is a kick. The bike dips, the display
turns green, says **STARTED**, and the engine runs.

- A bike you have already been on this session starts on the first kick. A new one takes one to three: it says
  **AGAIN** after a kick that didn't start it.
- A slow push is no kick: it says **HARDER**, in red. Flick it.
- It happens every time you get on. The game doesn't tell a script whether a bike was left running, so the mod
  doesn't guess.
- Only on a bike you get on at a standstill. Bicycles have no engine.
- **On the keyboard** the lean keys are the lever: hold the throttle, press **T**, then **Z** within half a second. Too
  slow and it says **FASTER**.
- **Bikes need a kick to start** in the menu, under KICKSTART (or `kickstart = false` in `config.lua`), switches
  it off. The first time you sit on the throttle without kicking, a note says so.

Until the engine is kicked over there are no wheelies and no hops, and the mod keeps no button from the game. The
brake walks the bike backwards, the rider pushing with his feet, and no kick is spent: out of a wall or a ditch after
a fall.

## The menu

F11 opens it, or R1 and D-pad down held together for half a second on the pad; Up/Down and Left/Right (or the
D-pad and the mouse) work it; F11, Esc or Circle closes it. While it's open the D-pad, Cross and Circle work the
menu and not the game. What you change there is kept and survives updates. **Reset all settings** drops it again.

- **Vice Wheelie (everything)**: the whole mod on or off. Off, the game is as it comes and every button is its own.

Under WHEELIES:

- **Balance wheelies**: on, the wheelie is the mod's and you hold its balance on the dial. Off, the wheelie is the
  game's own, the mod pushes nothing and the dial is a guide (see below); the four rows under it then go from the
  page.
- **Wheelie start assist** and **Stoppie start assist**: on, full throttle with the stick pulled back lifts the
  front wheel for you (a hard brake with the stick pushed forward, the back wheel), and the dial takes it from
  there. Off, the mod doesn't lift it: you get it up yourself, and the dial takes it from there all the same.
- **Difficulty**: 1 to 10, higher is harder. 1 holds itself on the throttle, 5 forgives a little, 10 is all yours
  with a lively needle.
- **Flip over when too far back**: on, a needle off the top end of the dial loops the bike out over its back
  wheel. Off, the front only drops.

Under BUNNY HOP: **Bunny hop** and **Hop height** (metres). Under KICKSTART: **Bikes need a kick to start** (see
above). Under DISPLAY: **Balance dial** and **Wheelie length**, the two things the mod draws while you ride.

The line at the foot of the menu says what the row under the cursor does.

The mod draws nothing over the game's own screens: the pause menu, the map, the menus on D-pad down, left and right
held (Quick Navigation, the vehicle menu, the partner menu) and a screen faded to black. The mod's menu shuts when one
of them comes and doesn't open over it. For its pad buttons press R1 first, then D-pad down.

### The guide

With **Balance wheelies** off, the wheelie and the stoppie are the game's own and the mod pushes nothing. The dial
shows where the nose really is, from 6 degrees at its bottom end to 62 at its top, and the green is the best angle
at the speed you are going: as high as the nose can ride while the engine still drives the bike. That is about 44
degrees up to 30 km/h, 37 at 55, 30 at 80 and 24 from 100 (measured on a Sanchez: over that angle the game gives
the bike less and less drive). On the keyboard the lean keys do nothing in the guide.

## Settings file

`scripts\vice-wheelie\config.lua` holds the starting values, with a comment on each. It also has what the menu
doesn't: the buttons and keys, where the dial sits and how big it is (`meter_x`, `meter_y`, `hud_scale`), a dark
disc behind it (`meter_back`), the angle at the middle of each kind of bike's dial (`balance_point`), models to
leave alone (`skip_models`), models to take for a quad or a motorbike, and the ride recorder (`record`, for
reports and tuning). Save it while the game runs and the mod reloads.

## How it works

GTA VI gives a script no native for a bike's wheelie or its rider's lean, and setting a vehicle's speed or rotation
fights the physics. So Vice Wheelie moves the bike the way a hand would: with small impulses
(`APPLY_FORCE_TO_ENTITY`), two equal and opposite ones at either end of the bike, which turn it about its middle
without moving it. It reads where the bike's nose points each frame, works out how fast it is turning, and pushes
it towards the angle the needle asks for. The needle itself is a small model of a wheelie: the throttle lifts it,
the brake and the rider's weight bring it down, and it falls away from its balance faster the further off it is. A
hop is one push straight up, and how much the game makes of that push is learnt for each model. The kickstart asks
the game on every frame to keep the engine off (`SET_VEHICLE_ENGINE_ON`), and for a second and a half after the
kick to keep it on.

`ViceWheelie.asi` keeps the open menu's buttons (and a hop button, if one is set) from the game by filtering what the
game reads from SDL's `SDL_GetGamepadButton`. It stands in front of the hook ViceHook already has there, so ViceHook
and the mod still see the button, and it gets there by changing one address in that hook's relay: it patches no code,
the game's or anyone else's, and other plugins can stand in the same line.

[docs/HOW-IT-WORKS.md](docs/HOW-IT-WORKS.md) has the details, for anyone building on it.

## Known limits

- **Story mode only.**
- **In the air the bike is the game's.** There is no air control and there are no tricks: a hop or a jump ends the
  wheelie, and its length counts.
- **The rider doesn't move.** There is no animation for a wheelie the mod carries; the rider sits as the game has
  him.
- **Tuned on a few bikes** (a Sanchez most of all, an FCR, a quad). A bike that feels wrong may want another
  `balance_point`, or a report (see below).
- **The mod brings the front up only under 108 km/h.** Faster than that you get it up yourself.
- **The kickstart asks every time you get on**, also on a bike you left running a moment ago: the game doesn't say
  whether an engine runs. There is no kick animation; the bike dips instead.
- **No hop out of a wheelie**: there the stick keeps the balance. A button does it: `pad_hop = "rs"` in `config.lua`
  puts the hop on R3 as well.

## If something's off

| You see | It means |
|---|---|
| With a hop button set, the menu says *No ViceWheelie.asi: the hop button does its usual job too* | `ViceWheelie.asi` isn't next to `ViceHook.dll`, or the game wasn't restarted since it was copied in. Everything else works. |
| *ViceWheelie.asi isn't keeping the hop button* | `ViceHook.log` has a `ViceWheelie.asi` line saying why. Usually the runner doesn't read the pad through SDL 3. A DualSense under VODKA: set *PlayStation controller input* to *SDL* (see Requirements). |
| *Vice Bike is on too: this mod waits* | Vice Bike is still installed and switched on. Take it out (see Install). |
| *No controller: the game's own wheelie, the dial as a guide* | No pad is connected and `config.lua` has no lean keys, so the balance wheelie can't be ridden. |
| The bike won't start, the screen says KICK | That is the kickstart: hold the throttle, take the left stick to the top and flick it to the bottom. **Bikes need a kick to start** in the menu switches it off. |
| *Vice Wheelie is switched off* as you get on a bike | The menu's top row, **Vice Wheelie (everything)**, is off. F11, then Cross or Enter on that row. |
| No dial on a bike | `ViceHook.log` names each bike as you get on (`Vice Wheelie: sanchez, motorbike`). One the mod doesn't know by name is found by the way it leans into a few corners; to have it from the first metre, add its name to `bike_models` (or `quad_models`) in `config.lua`. |
| The front goes down when you pull back | Set `invert_stick = true` in `config.lua`. |
| The mod stopped | `ViceHook.log` has the error. Save `config.lua` (or reload Lua mods) to start it again. |
| F11 does nothing | Another window has the keyboard: click into the game. Or another mod uses F11: set `key_menu` in `config.lua` to a free key. |

When reporting a problem, please include the `Vice Wheelie` and `ViceWheelie.asi` lines from `ViceHook.log`, your
ViceHook version, your runner and the bike. For a wheelie or a hop that feels wrong, set `record = true` in
`config.lua`, ride it, and attach `bikelog-<model>.csv` from `scripts\vice-wheelie`: it holds what the bike did,
what the pad asked and what the mod pushed.

## Building from source

On Linux, WSL or MSYS2, with Lua 5.4, luacheck, g++, MinGW-w64 and zip:

```
scripts/build.sh
```

It checks the versions agree, lints, runs the offline tests (`lua5.4 tools/test.lua`, no game needed:
`tools/fake-game.lua` is ViceHook's stand-in game and `tests/support/bikesim.lua` a small rigid-body bike) and the
plugin's hook test, builds `ViceWheelie.asi`, and writes `dist/ViceWheelie-<version>.zip`. GitHub Actions runs the
same on every push and pull request; its Release workflow (run from the Actions tab, or for a pushed `v*` tag)
publishes the zip. [CONTRIBUTING.md](CONTRIBUTING.md) has more.

The plugin is one file, `plugin/ViceWheelie.cpp`, with no dependencies beyond Windows. Releases are built with
MinGW-w64.

## Credits

Made by Claus. Built on [ViceHook](https://github.com/0x000NULL/vicehook) by Ethan Aldrich.

## Licence

MIT, see [LICENSE](LICENSE). Third-party material in the repository is listed in [NOTICE.md](NOTICE.md).

Vice Wheelie is a fan-made mod, not made by, endorsed by or affiliated with Rockstar Games or Take-Two Interactive.

# Vice Wheelie 1.1.0

Balance wheelies and stoppies with a small round dial, a bunny hop and a kickstart, for motorbikes, quads and
bicycles in GTA VI story mode. Needs ViceHook 0.24.0 or newer and nothing else. Its own `ViceWheelie.asi`, in the mods folder beside
`ViceHook.dll`, keeps the hop button from the game's look-behind camera; everything else works without it.
https://github.com/Claus-GS/ViceWheelie

| Pad | Keyboard | |
|---|---|---|
| Throttle + left stick back | | Wheelie |
| Brake + left stick forward | | Stoppie |
| Throttle, brake, left stick | | Keep the dial's needle on the green spot |
| Left stick flicked from bottom to top, off the brake | | Bunny hop, full height |
| R3 (right stick pressed in), held then let go | `key_hop` | Bunny hop |
| Throttle held, left stick up, then flicked down | | Kickstart, on a bike you just got on |
| R1 + D-pad down held half a second | F11 | Menu |

- **The wheelie.** Full throttle with the left stick pulled back brings the front up, and a small round dial shows
  just right of the bike, with the metres ridden in its middle. From there the mod holds the bike at the angle the
  dial's needle says, and the needle is yours to keep on the **green spot**:
  - the **throttle** carries it: more lifts the front, less drops it. What holds the needle still is about what
    holds the bike's speed, and it follows the throttle you have been riding on, so a wheelie can be ridden slow
    or fast;
  - the **brake** (or Cross) brings the front down: gently on the spot, hard when the needle is well over it. It
    is the save when the bike is going over;
  - the **stick** trims: held back it helps a little, pushed forward it pulls the front down fast, and a flick
    counts at once.

  The spot goes with the speed: the faster the wheelie, the further up the dial it sits and the higher the nose
  rides. The needle gets livelier the longer the wheelie lasts. Off the dial's top end the bike loops out over its
  back wheel ("Flip over when too far back" in the menu: off, the front only drops); off the bottom end the front
  is set down and the wheelie is over.
- **The stoppie** is the same the other way round: a hard brake with the stick pushed forward lifts the back, the
  brake carries it, the throttle lets it down, and its spot comes down the dial as the bike slows.
- **Difficulty** (the menu's slider, 1 to 10, 5 as the mod comes; higher is harder): at 1 a wheelie holds itself
  on the throttle, at 10 it is all yours and the needle is lively.
- **Start assists** ("Wheelie start assist" and "Stoppie start assist" in the menu): on, the mod lifts the front
  (or the back) for you when you ask for it as above. Off, you get it up yourself and the dial takes it from
  there.
- **Each wheelie's length** stands for a moment under where the dial was when it is over, with your longest so far
  (kept between sessions), or NEW BEST. One that loops out, or goes over on its side, doesn't count.
- **The guide** ("Balance wheelies" switched off in the menu): the wheelie and the stoppie are the game's own
  and the mod pushes nothing. The dial shows where the nose really is, from 6 degrees at its bottom end
  to 62 at its top, and the green is the best angle at the speed you are going, as high as the nose can ride while
  the engine still drives the bike: about 44 degrees up to 30 km/h, 37 at 55, 30 at 80 and 24 from 100 (measured
  on a Sanchez). With no controller the mod always rides this way: the balance wheelie needs a stick.
- **Bunny hop.** Flick the left stick from its bottom straight to its top for a full hop (not in a wheelie or a
  stoppie, nor on the brake; `hop_flick = false` in `config.lua` turns it off). Or hold R3 to preload (a bar
  shows) and let go to pop: a tap is a small hop, a third of a second's hold the full one (the menu's slider sets
  its height). R3 works from a wheelie too, and both work just after leaving a ramp's lip for a higher jump. In the air the bike is the game's. The menu turns the hop off, and R3 is the game's again.
- **Kickstart.** A motorbike or a quad you get on has its engine off, whatever you press. Hold the throttle and
  the kick's display comes up where the balance dial sits: the word KICK, beside it the lever (a bright dot on a
  straight row of dots, up and down with the left stick), and under them LEFT STICK UP, THEN DOWN. Take the stick
  to the top, then flick it to the bottom in one quick stroke. The bike dips, the display turns green, says
  STARTED, and the engine runs. A bike you have been on this session starts on the first kick, a new one takes one
  to three (AGAIN); a slow push is no kick (HARDER, in red). It asks every time you get on, at a standstill and
  with the controller in your hands; on the keyboard bikes start as the game starts them. "Bikes need a kick to
  start" in the menu switches it off.
- **The menu** (F11, or R1 + D-pad down held half a second) has a line at its foot that says what the row under
  the cursor does. It shuts when the game is paused, and over the pause menu, the map or a screen faded to black
  the mod draws nothing.
- **ViceWheelie.asi** keeps R3 (and the open menu's buttons) from the game while you ride with the hop on; without
  it R3 also looks behind, as it always does. It goes through the hook ViceHook already has on the pad's buttons
  and changes no code of the game's. It needs a runner that reads the pad through SDL 3 (VODKA and larp do; a
  DualSense under VODKA: Controls, Controller, PlayStation controller input: SDL). It loads when the game starts.
- **Coming from Vice Bike?** Vice Wheelie takes its place: take out `ViceBike.asi` and the folder
  `scripts\vice-bike`. While Vice Bike is still there and switched on, Vice Wheelie waits and says so.

The menu's changes are kept, also through updates. `config.lua` has the starting values and what the menu doesn't
(buttons, keys, where the dial sits and how big it is, `skip_models`). Save it while the game runs and the mod
reloads.

## If something feels wrong

`ViceHook.log` in the mods folder has a line from `Vice Wheelie` saying what it found, and one for each wheelie
saying how it ended. For a report, set `record = true` in `config.lua`, ride, and send `bikelog-<model>.csv` from
this folder with those lines: it holds what the bike did and what the mod pushed.

MIT licence (LICENSE). A fan-made mod, not affiliated with Rockstar Games or Take-Two Interactive.

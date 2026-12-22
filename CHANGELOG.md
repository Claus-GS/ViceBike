# Changelog

## 0.13.0 (2026-12-22)

The tricks of 0.10.0 to 0.12.0 gone over again, from sweeps of jumps in the tests' bike.

- A let-go spin lands on the half turn it can still reach. Up to 0.12.1 a spin let go past 225 degrees went for the
  360 however little air was left: on a small jump it came back round as a whip, landed crooked for nothing, or was
  a bail. It now takes the 180 and lands backwards when the 360 is out of reach, and counts turning round against its
  spin as the time it takes. In 756 swept jumps (spins, with and without a flip): 60 bails and 14 landings that
  scored nothing, from 69 and 20, and none that got worse.
- A bike that lands backwards has its 180 counted, and one that lands forwards its 360: the spin is counted to match
  the way the bike landed. A 180 on a small jump could score FAKIE with no 180 (the count stopped at 133 degrees).
- A WHIP and a TABLETOP have to be thrown by the stick and brought back to under half of how far they went (and under
  30 degrees). A bike that a ramp sent crooked and the assist straightened scored a BIG WHIP, and one thrown 36
  degrees and left at 34 a WHIP.
- FAKIE is for a bike that turned round in the air: one already rolling backwards when it took off doesn't score it
  again, and with the stick let go it is landed the way it rolls instead of being spun round.

## 0.12.1 (2026-12-21)

- The kickstart's dial has no words any more: in its middle is the stick, a ring marked L3, with an arrow the way it has
  to go next (up, then down). The arrow back up is another kick, red is too slow, green is started.

## 0.12.0 (2026-12-21)

- Bonuses for two turns in one jump: a flip with a spin is also OFF-AXIS, a flip or a spin with a barrel roll is also
  a CORKSCREW, and all three together a TRIPLE THREAT. Each adds points and one more to the multiplier.

## 0.11.0 (2026-12-21)

- Two moves for smaller jumps: a WHIP (throw the nose 35 degrees or more to one side and bring it back before
  landing; from 75 a BIG WHIP) and a TABLETOP (the same with R1 held: the bike laid over 40 degrees or more).

## 0.10.0 (2026-12-21)

- Ride out a 180. A spin let go near a half turn (180, 540) now lands backwards instead of being a bail: the bike is
  held upright while it rolls backwards, the combo waits, and it scores FAKIE. A hop with another half turn brings it
  round: REVERT. "Land a 180 and ride it out backwards" in the menu (`ride_backwards`) turns it off.

## 0.9.8 (2026-12-21)

- The hop keeps its height after a hop on a ramp. The mod learns how strong the game makes its push from each hop,
  and took a ramp's own lift for it: after one hop on a ramp the next pushed only 0.71 times as hard. It now learns on
  flat ground only.

## 0.9.7 (2026-12-21)

- Flat spins: left / right in the air spins the bike about the line straight up from the ground, however its nose
  points, so a spin off a ramp no longer tips it on its side. Up to 0.9.6 it was about the bike's own up: in a
  recorded ride a spin off a ramp leant it over 40 and 77 degrees, and both ended in a bail.
- With `air_assist` ("Level the bike before it lands") flips and spins are kept level across, and while a spin is
  held near the ground the nose comes level.
- The spin counted for the 180, 360, 540 is the turn about that line too.

## 0.9.6 (2026-12-21)

- Straight flips: with the stick mostly back or forward, a little to one side no longer twists the flip (and a spin
  isn't tipped by a stick a little back). The smaller of the two counts from half the larger on, so a real diagonal
  still flips and spins at once. In recorded jumps the stick sat 0.35 to 0.4 to one side through every backflip.

## 0.9.5 (2026-12-21)

- Let go of the stick and the bike lands. The assist now works the landing out from the way the bike really points
  and makes one turn to it, wheels down and nose along the way it flies, taking the way round it is already
  turning when there is time for it. Up to 0.9.4 each axis went to its own nearest whole turn, which after a flip
  and a spin together left the bike crooked: in the tests' bike, a backflip with the stick a little to one side and
  then let go landed 6 times in 84, and now 84 in 84.
- The stick the other way stops a flip or a spin twice as hard as it builds up.
- Letting go upside down with under half a second of air is still a crash.

## 0.9.4 (2026-12-21)

- The hop on R3 no longer turns the camera to look behind, with `ViceShift.asi` loaded too (as on the author's
  PC): `ViceBike.asi` now keeps R3 from the game by joining Vice Shift's plugin's filter, in its relay, instead of
  the game's import tables (0.9.1), which this game doesn't use. No camera changes.

## 0.9.3 (2026-12-21)

- Air control by momentum, to feel natural: the stick pushes the bike's turning, which builds up while it is held
  and carries on when it is let go (fading a little); the stick the other way slows it. The assist leaves a
  let-go flip or spin alone while there is air for it, and only in the last 0.8 s before the ground eases it on
  (or back) to the nearest whole turn. Up to 0.9.2 the stick set the turning speed at once, and a let-go turn was
  pulled to the nearest whole one straight away.

## 0.9.2 (2026-12-21)

- The kickstart every time you get on a motorbike or a quad: one kick on a bike you've been on before this run,
  one to three at random on a new one. The guess at whether a bike was left running (from the exit button) is
  gone, and so is `pad_exit`: the game doesn't say, and the guess was wrong.

## 0.9.1 (2026-12-21)

- The bunny hop on R3 no longer turns the camera to look behind. With `ViceShift.asi` loaded too, `ViceBike.asi`
  couldn't keep R3 from the game (the two can't share SDL_GetGamepadButton's jump); it now filters the game's
  import table for that function instead, behind Vice Shift's filter. The Lua mod also blocks the game's
  look-back control while the hop is on R3.

## 0.9.0 (2026-12-21)

- No gears: the gearbox, the clutch, the limiter, the gear panel, their menu rows and their settings are gone
  (gears are Vice Shift's job). Circle, Square and L1 are the game's again on a bike. The mod sets no speed cap
  and no power multiplier any more, and `ViceBike.asi` only keeps the hop button (and the open menu's buttons)
  from the game.
- `config.lua` loses `gears_on`, `gears`, `quad_gears`, `top_speed`, `spacing`, `shift_time`,
  `protect_downshift`, `low_gear_pull`, `clutch`, `clutch_kick`, `limiter_buzz`, `units`, `pad_up`, `pad_down`,
  `pad_clutch`, `key_up`, `key_down` and `key_clutch`. The ride recorder's `cap` and `gear` columns are gone.

## 0.8.0 (2026-12-21)

- Vice Bike stands alone: its own native plugin, `ViceBike.asi`, in the zip, holds the gears' limiter and keeps
  the mod's buttons from the game. It needs nothing of Vice Shift's any more (up to 0.7.4 its gears used
  `ViceShift.asi`). The plugin began as a copy of Vice Shift's, with its own names on the event bus
  (`vicebike:hello`, `vicebike:plugin`, `vicebike:state`, `vicebike:cap_refused`).
- With `ViceShift.asi` loaded too, the two plugins don't both filter the pad's buttons (each over the other they
  would call each other for ever): Vice Bike's never hooks over another, and stays in line behind Vice Shift's if
  that one hooks over it. When it can't keep the buttons from the game, the menu says so.

## 0.7.4 (2026-12-21)

- Vice Shift's lettering: the dial, the trick score, the kickstart and the gear panel in Impact with a thin
  dark outline (deep sea green, where Vice Shift's is plum), and the menu's rows in Impact under an outlined
  VICE BIKE title. Plain text where ViceHook has no text styles.

## 0.7.3 (2026-12-21)

- The menu has its own colours, as Vice Shift's has since its new look (plum and hot pink): the same window in
  sea green, so the two aren't taken for each other. (`vh.ui.push_color`, where ViceHook has it.)

## 0.7.2 (2026-12-21)

The wheelie the mod carries (`wheelie_guide = false`):

- The rider chooses the speed. The throttle that holds the needle still goes to the rider's own, the mean of the
  last second (the stick held back counted in), between 0.3 and 0.95: a wheelie rides on a little throttle and
  slows down, or on a lot and gains, and is balanced with a little more or less than that. A steady throttle no
  longer takes the needle on up for good. The full throttle still lifts and shut still drops as before. (From
  the rides' recordings: the needle held on a half and more while the speed holds on a third, so a wheelie kept
  up always gained speed; and at 130 km/h on a steady three quarters the needle ran off the top.)
- The green spot goes on up with the speed over 94 km/h, to 144.

## 0.7.1 (2026-12-21)

- The kickstart asked for a kick on bikes got off and on again within seconds. Only the exit button held (0.4 s
  or longer) as the rider gets off counts as switching the engine off now; a tap, or two, leaves it running, as
  being thrown off does. The log says what was pressed at each exit.
- The dial is there from a wheelie's or a stoppie's first moment (the wheelie the mod carries): a stoppie on a
  short press of the brake was down again before its dial came up.

## 0.7.0 (2026-12-21)

- The guide. The wheelie and the stoppie are the game's own again and the mod pushes nothing while one is up;
  the dial shows the nose's real angle and, in green, the best angle at the speed the bike is going: as high as
  the nose can ride while the engine still pulls, which is lower the faster the bike (44 degrees up to 8 m/s, 37
  at 15, 30 at 22, 24 from 28, from a sanchez's recorded rides). A wheelie in the green scores more.
- "Game's own wheelie, the dial as a guide" in the menu (`wheelie_guide`) switches between it and the wheelie the
  mod carries itself, 0.6.1's ("draft one"), whose settings the menu shows only then.

## 0.6.1 (2026-12-21)

- The kickstart knows when it is needed. A bike left running wants no kick: one got off with the exit button
  pressed twice (the game's way of leaving the engine on), one the rider was thrown off, one taken from its
  rider. Got off with one press it was switched off and wants a kick again. (0.6.0 asked for a kick on every
  bike got on.)
- The kick is on the left stick: the right one moved the camera with every kick. `kick_stick = "right"` has it
  back.
- The hop is on R3 only. The flick of the left stick that hopped too is off (`hop_flick = true` has it back).
- The game gives a bike's health from 0 to 1, not to 1000 as the mod took it: 0.6.0 read every bike as a wreck
  and asked for up to four kicks. A bike in good shape is one or two again.

## 0.6.0 (2026-12-21)

- The kickstart. A motorbike or quad you get on has its engine off whatever is pressed. The throttle brings up a
  small dial where the balance meter is, and the right stick is the kick lever: up, then down in one quick stroke
  is a kick. One or two kicks on a bike in good shape, up to four on a wreck (the game's engine and body health),
  one on a bike that was running in the last minute and a half. "Kickstart" in the menu (`kickstart` in
  `config.lua`) turns it off. Not seen in the game yet: if the game doesn't keep the engine off the mod gives the
  kickstart up and the log says so.
- The menu's GEARS heading is ENGINE AND GEARS, and the line between the wheelie and the hop rows is gone (the
  headings divide them) so the page still fits the screen.

## 0.5.19 (2026-12-21)

- A stoppie goes by the wheelie's rules. Its green spot goes with the speed (up the meter while the bike is fast,
  down as it slows, so the back comes down as the bike stops; it stood in the middle), and starts within the
  needle's reach. The brake carries it as the throttle carries a wheelie: the needle stands still on half of it
  (was 0.3), more always lifts the back, and the throttle lets it down by how hard it is pressed and how far over
  the needle is (any throttle was 2.5 needles a second). It starts only with the stick pushed forward (a hard
  stop that tips the bike is none), and the mod's help brings the back up to just under the spot, less far the
  harder the difficulty.

## 0.5.18 (2026-12-21)

- More gas is more nose, at any difficulty. Under the green spot the needle's running away is now never more than
  a share of what the full throttle gives (half at the easy levels, three quarters at the top one), and the full
  throttle lifts the needle by no less than 0.85 a second at any speed (at speed it was down to 0.56). A ride on
  0.5.17 at difficulty 8 had the needle under the spot nearly half the time, and a third of the meter under it
  the running away beat the full throttle: the tilt couldn't keep up with the speed. Over the spot nothing is
  changed: the brake is still the save.
- The green spot doesn't run ahead of the bike: it starts within 0.15 of the needle (was 0.35) and moves at 0.35
  a second (was 0.6), which is still faster than the speed moves it.

## 0.5.17 (2026-12-21)

- The wheelie rides lower, so the throttle keeps driving the bike. A ride's recording has the game giving a bike
  at 10 to 15 m/s 5 m/s2 wide open with its nose under 35 degrees, 2.6 between 35 and 45 and 0.4 over 45: the
  meter's 20 to 70 degrees about 45 had the bike where it has no drive, and that is what slowed it. A motorbike's
  meter is now 14 to 50 degrees about 32 (a quad 30, a bicycle 32). A loop-out still carries the nose on up to
  where the bike goes over.
- The green spot is where the speed has it from the wheelie's first moment (no more than a third of the meter
  from the bike), and the mod's help brings the front up to just under it at that speed. Up to now the spot
  began at the bottom with the bike and crept up 0.4 needles a second, three seconds on its way at 100 km/h: it
  was seen climbing by the clock, not going with the speed. It follows the speed faster (0.6 a second) and
  jumps about less with the throttle (0.02 for each m/s2, was 0.05).

## 0.5.16 (2026-12-21)

- A wheelie kept in the green no longer slows the bike. From 0.5.2 the needle stood still (stick held back) on
  an eighth to a quarter of the throttle, less than the bike keeps its speed on in the game (a sanchez: a quarter
  when slow, a half from 12 m/s), so keeping the needle on the spot meant losing speed down to a crawl, and the
  green spot, which goes with the speed, stayed low. It now stands still on a little more than the bike holds
  its speed on: 0.46 of the throttle up to 8 m/s, 0.72 from 15, less 0.175 for the stick held back.

## 0.5.15 (2026-12-21)

- The wheelie rides as it did up to 0.5.10 again: 0.5.11's stick that tilted the bike at once is taken out
  (Claus liked the wheelie better before it). The stick is the trim it was: held back it helps a little, a move
  of it is a push that fades, forward it pulls the front down. The dial and the trick score stay as they are.

## 0.5.14 (2026-12-21)

- The dial has no dark disc behind it either: its dotted track, the green spot, the needle and the metres stand
  on the game's picture, the dots brighter for it. `meter_back = true` in config.lua puts the disc back.

## 0.5.13 (2026-12-21)

- The trick score has no dark panel behind it: the numbers and the names stand on the game's picture.

## 0.5.12 (2026-12-21)

- The trick score in the look of the dial: a small dark panel under it, right of the bike (it was big text
  across the middle of the screen), the points in white, the multiplier in green, the time left for the next
  trick a thin green line, the tricks' names in one dim line below. No orange.

## 0.5.11 (2026-12-21)

- The stick tilts the bike at once. Where the stick is moves the needle with it: 0.45 of the meter for the way
  from the middle to full back (some 11 degrees of nose on a motorbike) and as much down for the way forward. A
  pull lifts the nose there and then; too much gas and the nose going over is answered by letting the stick go
  or pushing it forward. Up to now a move of the stick was a small push that faded, and the throttle alone set
  how high the wheelie rode.

## 0.5.10 (2026-12-21)

- The ride recorder saves at most once a minute (and on leaving the bike), not every 20 seconds, and times its
  saves with a finer clock: the first save 0.5.8 timed in the game said 15 ms for 23 rows, which is one step of
  `vh.ticks` on Windows and says little.

## 0.5.9 (2026-12-21)

- The balance meter is a **small round dial just right of the bike**, not a bar at the bottom of the screen: the
  eyes stay on the wheelie. A dark disc with a faint rim like Vice Shift's panels, a dotted track round its edge
  (DOWN at the lower left, over the top, OVER at the lower right, red at both ends), the green spot and the
  needle as a bright dot on it, the metres in the middle. `meter_x` and `meter_y` in config.lua move it.
- Lighter still: the disc and the track are drawn once into a layer, so a frame of the meter is four things
  drawn where the bar was twelve.

## 0.5.8 (2026-12-21)

- Lighter on the game. The balance meter itself costs next to nothing (a dozen rectangles), but the ride recorder
  saved its whole file, half a megabyte by then, half a second after every wheelie: a possible hitch just as the
  meter went away. It now keeps a row every 30 ms and the newest thousand, and saves at most every 20 seconds,
  only while just riding. A save that takes 4 ms or more is said in `ViceHook.log`.
- "Record rides (for tuning)" in the menu turns the recorder off and on.

## 0.5.7 (2026-12-21)

- The bunny hop by a **flick of the left stick**: a quick pull back and at once a push forward, as a rider hops a
  bike. The quicker the flick the higher the hop. A stick held back and then pushed forward is a wheelie put
  down, not a hop, and the stick still forward after the flick doesn't front-flip the bike. R3 (hold and let go)
  still hops. `hop_flick = false` in config.lua turns the flick off.

## 0.5.6 (2026-12-21)

- The brake can be used a little in a wheelie. A light press hardly moves the needle, a full one on the green
  spot eases the front down, and it bites hard only when the needle is well over the spot, where it is the save.
  Up to 0.5.5 any touch of the brake was the full 2.5 needles a second: it put the wheelie down at once.

## 0.5.5 (2026-12-21)

- A mistake costs more the harder the difficulty: the further the needle is from the green spot the faster it
  runs away (past the amber there is little saving it without the brake), the needle gets lively sooner as the
  wheelie goes on, and the green is narrower. Difficulties 1 to 3 are as they were.

## 0.5.4 (2026-12-21)

- A wheelie is the rider's doing: it starts only with the stick pulled back. The front in the air off a jump or a
  bump no longer starts one.
- Harder to get up: the mod's help ends well under the green spot (lower the harder the difficulty), and from
  there the throttle has to carry it up, or it falls back. The needle comes alive sooner at a higher difficulty.
- Quicker to put down: a wheelie that has ended isn't caught again while the stick is still held back (0.5.3 and
  before lifted it straight back up), and the front comes down nearly twice as fast.
- No "Wheelie angle" slider. The meter is wide, from a low wheelie to a steep one (a motorbike: 20 to 70 degrees),
  and where on it the bike rides is the green spot's doing: low when slow, high when fast.

## 0.5.3 (2026-12-21)

- Turned off in its menu while on a bike, the mod left the menu's buttons (the D-pad and the face buttons) and the
  hop button kept from the game until it was turned on again: no eating, no weapon wheel. Nothing is kept from
  the game now once the mod has let go of the bike.

## 0.5.2 (2026-12-21)

- The green spot **goes with the speed**, like a gauge: faster and it moves up the meter (the nose rides higher),
  slow down and it comes back down, at once when the bike starts to gain or lose speed. 0.5.1 had it the other
  way round and wandering more than it followed the speed. The wander is small now.
- The throttle that holds the needle still is about the one the bike keeps its speed on (0.3 slow to 0.7 fast), so
  the mean throttle sets the speed: more and the wheelie gathers speed and climbs, less and it slows and comes
  down.
- The **stick** does more: a flick counts at once (about a third of the way to an end) and then fades, held back
  it helps a little, and pushed forward it pulls the front down, within half a second.

## 0.5.1 (2026-12-21)

- The **green spot moves**. Nobody rides a wheelie at one height: the spot, where the bike balances, sits to the
  back of the meter in a slow wheelie (the nose high) and to the front in a fast one (the nose low), and it
  wanders as the wheelie goes on, more at a higher difficulty. The needle runs away from the spot, not from the
  middle of the meter, so the rider follows it; the points are for being on it. The red ends stay where they are.
- A car is never taken for a motorbike. 0.3.2 to 0.5.0 took anything that leant 15 degrees both ways for one, and
  an Elegy driven over slopes got its gears from Vice Bike. Now a vehicle with doors is never one, the lean has
  to come with a turn as hard as it means and always the way it leans, and the old list in store.json is dropped.
- The recorder writes the spot.

## 0.5.0 (2026-12-20)

The menu, made plainer.

- One **wheelie difficulty** slider, 1 (holds itself on the throttle) to 10 (all yours), in place of the wheelie
  assist (easier upwards) and the balance difficulty (harder upwards), which ran against each other. A line under
  it says what the level is. The two old sliders' values in store.json become the level that rides the same.
- Headings (wheelies, hops and air tricks, gears), plainer names ("Wheelie angle", "Too far back flips you off",
  "Level the bike before it lands", "Number of gears"), and the two fine-tuning sliders (gear spread, clutch kick)
  are in config.lua only.

## 0.4.1 (2026-12-20)

- The green of the balance meter is no longer a crawl. In the 0.4.0 ride it was a quarter of the throttle and
  40 km/h in any gear. The throttle that holds the balance point is now one the bike keeps its speed or gains on,
  and it rises with the speed: half the throttle low in a gear, four fifths at its limiter, where it is time to
  shift up.
- The stick trims less (a stick held right back no longer makes up for a shut throttle).
- A bike the game's own wheelie carries far over the angle asked for comes back to it without sinking through.

## 0.4.0 (2026-12-20)

First version that rides right in the game, on motorbikes and a quad (wheelies of 20 seconds in the log).

- The wheelie is ridden like a real one: the throttle carries it (more lifts the front, a third holds it at the
  balance point, shut it drops), the brake (or Cross) brings it down fast, and the stick only trims. Wide open it
  goes over the back in about two seconds. Before, the stick was nearly all of it.
- The wheelie assist is 30 % by default (was 70): it forgives a little. 100 % still holds a wheelie by itself.
- The balance difficulty is gentler at its top end, now that the throttle has to be worked too.

## 0.3.2 (2026-12-20)

- Motorbikes got nothing: no gears, no wheelie, no hop. The game's own word for "the rider is on a bike"
  (`IS_PED_ON_ANY_BIKE`) is "no" for a Manchez and a Sanchez, and the mod went by it. Motorbikes are now known by
  name; one that isn't is found by the way it leans into its turns (both ways, a third of a second each) and kept
  in `store.json` (`bikes`); `bike_models` in `config.lua` names one from the first metre. The log says how each
  was known.
- `vicebike:alive` says whether Vice Bike is running the vehicle the player is on (`has`), so Vice Shift leaves it
  alone whatever it takes it for itself.

## 0.3.1 (2026-12-20)

- The turning pushes were aimed by the bike's own axes, but the game takes the place of a push along the world's:
  the wheelie's push only pitched a bike that faced north. Facing east or west it rolled the bike ("flips side to
  side"), facing south it pitched it the wrong way, and in the air a flip came out as a roll or a spin. Every push
  is now placed by where the bike's nose and side point in the world.
- A watch on the wheelie's pushes: if the bike rolls hard or runs from the angle asked for while pushed, the pushes
  rest for three seconds and the log says so.
- The recorder keeps the bike's heading and place (`hdg`, `x`, `y`) in place of the gains.

## 0.3.0 (2026-12-20)

From the recording of the second ride (a quad): what the game really does with the stick and the pushes.

- The stick was read the wrong way up: pulled back is under zero on ViceHook's pad. The mod took the pull that starts
  a wheelie for a push forward, ran the needle down and set the front down against the rider.
- Nothing is learnt about the pushes any more. 0.2.0 took the game's own lean for its push's doing, turned the pitch
  push round and threw the quad over (82 degrees at 6 rad/s); in the air it kept turning the pushes round. The gains
  are fixed from the recording, and what an older version kept in `store.json` (`tune`) is ignored.
- **Wheelie assist** (`balance_assist`, 70 % by default, a slider in the menu): the wheelie holds by itself while
  you stay on the throttle and the stick only leans it; let go and it comes down. 0 % is the balance as it was.
- The side-to-side twitch: no pitch push with the bike leaning over 30 degrees (a quad on one wheel only twists), a
  ground push is at most 0.4 m/s, a wheelie ends at 45 degrees of lean, and the speed cap no longer comes and goes
  with one frame of "air".
- A bike steeper than asked is brought back harder than one is lifted, so the game's own wheelie can't run on over.
- The hop is on **R3** (Cross is the brake), for bicycles too, and `hop = false` or the menu's "Bunny hop" turns it
  off and gives the button back to the game.
- Quads: every Blazer by name, and `quad_models` in `config.lua` for others (an unknown quad rides as a motorbike;
  the game has no native that tells them apart). The menu shows the gears of the bike you are on.

## 0.2.0 (2026-12-20)

The wheelie after its first ride in the game, where it popped the bike up, floated it and threw the rider.

- The pull that starts a wheelie no longer ends it. The same stick held back ran the needle off the end in half a
  second; the needle now starts where the bike is, takes the stick gently for the first second and runs away half as
  fast.
- Every push on the ground leads the bike to an angle (`pitchRamp`), with gravity's share carried, and is a fifth as
  hard at most. The ground's own gain is fitted while a wheelie is held, and a push the game takes the other way
  round is found within four degrees and turned round.
- A loop-out tips the bike over its balance point and lets go. It used to throw it over at 200 degrees a second.
- A stick still held back when the bike leaves the ground from a wheelie, a hop or a loop-out is no backflip, and the
  air control waits 0.15 s. A ramp's backflip is as before.
- No speed cap while the bike is in the air or hopping: the gear's limiter held the whole speed, falling too, so the
  bike floated.
- The hop no longer turns the front up first, and the landing assist only steadies a two-wheeler's lean.
- A stoppie needs the brake.
- The ride recorder: `bikelog-<model>.csv` in the mod's folder has every frame of each wheelie, hop and jump
  (`record = false` turns it off). A line in the log says how each wheelie ended.
- Frames the game skipped are counted in the frame time.

## 0.1.0 (2026-12-20)

The first version. Built and tested offline against a stand-in bike (`tests/support/bikesim.lua`); not yet ridden
in the game, so the feel will need tuning there.

- Wheelies and stoppies with a balance meter that you keep centred to keep them going, as in a skating game's manual.
  Throttle and the stick pulled back bring the front up, a hard brake and the stick forward lift the back.
- A bunny hop on Cross (Square on a bicycle): preload and pop, from a wheelie too, and off a ramp's lip.
- Air tricks on the left stick: backflips, frontflips, spins, and barrel rolls with R1. The bike finishes a turn you
  let go of and lines itself up for the landing.
- Landings judged: clean, perfect (a bonus) or a bail. Clean landings are held steady and the rider isn't thrown off.
- A trick combo score with a multiplier, wheelies linking jumps, and the best kept.
- A sequential gearbox for motorbikes and quads through Vice Shift's `ViceShift.asi`, with a clutch whose pop brings
  the front up.
- An in-game menu (F11, or R1 + D-pad down).

# How Vice Wheelie works

Notes for anyone reading the code or tuning it. `mod/main.lua` is the whole mod, `mod/config.lua` its settings and
`plugin/ViceWheelie.cpp` the small native plugin. The numbers come from rides recorded in the game (GTA VI build
1.0.2.1 under VODKA 0.5.5 with ViceHook 0.24.0), most of them on a Sanchez; the code is tested offline against a
stand-in game and a stand-in bike (the last section).

## What the game gives a script

- No natives for a bike's wheelie, its rider's lean, or a bunny hop.
- Setting an entity's speed or rotation every frame fights the physics. The mod never sets a speed, a rotation or
  an angular velocity.
- An impulse works: `APPLY_FORCE_TO_ENTITY` and `APPLY_FORCE_TO_ENTITY_CENTER_OF_MASS` with kind 1, scaled by the
  vehicle's mass, are a change of velocity that the physics takes like any other push.

## Reading the bike

Each frame the mod reads three points: the bike's middle and the points a metre ahead and a metre above it, in the
world (`GET_OFFSET_FROM_ENTITY_IN_WORLD_COORDS`). From those it has the bike's forward, up and right axes, its
pitch and its lean (`orient()`). Between two frames, for a small turn about the right axis the nose moves up as far
as the top moves back, and the same for the other two axes, so `turned()` gives how far the bike turned about each
of its own axes, and that over the frame's time is its turning speed.

`IS_ENTITY_IN_AIR` says whether all its wheels are off the ground (the height above the ground if that fails), and
`IS_VEHICLE_ON_ALL_WHEELS` whether one end is up. A jump in place far beyond the bike's speed (a respawn, a
teleport) throws the readings away.

A frame's length is the game's own frame time times the frames its timer says have passed: ViceHook's Lua tick can
come every second or third frame, and the turning speeds are worked out over the real time between two readings.

## Turning the bike

`pitchPush()` turns the bike about its middle without moving it: two equal and opposite impulses, one 0.75 m ahead
of the middle and one as far behind (0.55 m on a bicycle, 0.85 m on a quad), never more than 0.4 m/s at each end in
one frame, and none while the bike leans more than 30 degrees (on one wheel it would only twist).

**Where a push is made is along the world's axes.** `APPLY_FORCE_TO_ENTITY` takes the push itself in the bike's
axes (as its flag says) but the place it is made as an offset along the world's axes from the bike's middle,
whatever the second flag says. With the place given in the bike's own axes, 0.75 m "ahead" was 0.75 m north: the
push pitched a bike that faced north, rolled one that faced east or west and pitched one that faced south the
other way. So the nose's place is given as it points in the world.

Nothing about the pushes is learnt as the bike is ridden. On the ground a push of 1 m/s gives about 1.5 rad/s of
turning (1.2 to 2.5 on a quad in a ride's recording), but the bike's own lean, the rider and the ground turn it at
the same moments, and a fit that took their doing for the push's once turned the push round and threw the bike
over. Instead every push goes through `pitchRamp()`, which is built to hold with the game making half or twice as
much of a push as the mod thinks:

- it is after an angle, which moves towards the goal at a set rate and never runs more than 12 degrees ahead of the
  bike (30 when the bike is steeper than asked, as when the game's own wheelie carries it up): a bike that can't
  follow is never pushed harder for it;
- the push is for a turning acceleration: 30 for each radian still to go, less 9 for each rad/s of turning there is
  already, plus a share that builds up while the bike hangs short of the angle (what gravity takes: learnt in half
  a second, forgotten when the wheelie is over), at most 22 rad/s2.

Two watches stand over the pushes. If the bike rolls hard or runs away from the angle asked for while it is being
pushed, a fifth of a second long, the pushes rest for three seconds and the log says so. If a push is followed,
twice within a second, by a jump of over 25 rad/s in the bike's turning with nothing hit, the pushes are off until
the mod is loaded again (a game that takes them in some way the mod doesn't know). Nothing is turned round.

## The balance wheelie

A wheelie is the front 7 degrees up with the back wheel on the ground and the bike rolling; a stoppie the back up.
It starts only with the stick pulled back: the front in the air off a jump or a bump is none, and a wheelie that
has ended isn't caught again until the front has been down or the stick is pulled afresh. The assists make one:
the throttle over 80 % with the stick pulled back over half, between 7 and 108 km/h, brings the front up at up to
75 degrees a second; a brake over 70 % with the stick pushed forward, above 18 km/h, lifts the back.

The help brings the front up to a little under where the green spot is at this speed (0.05 of the dial at the easy
difficulties to 0.35 at the top one). There, or 0.6 s in, the needle takes over. The needle `b` runs from -1 (the
front falling back down) through 0 (`balance_point` degrees, 32 on a motorbike) to +1 (over the top), and the mod
holds the bike at the balance point plus 18 degrees for each whole needle: 14 to 50 degrees on a motorbike. (Not
steeper: in rides' recordings the game gives a bike with its nose over 35 degrees half its drive at 36 to 54 km/h,
and next to none over 45, so a steep wheelie only loses speed.) Each frame:

    db/dt = run - 3 * help * (b - spot) + 0.28 * difficulty * ease * (1 - help) * wobble
            + ease * (1 - 0.5 * help) * input
    run   = inst * (1 - help) * (b - spot); under the spot never more than (0.5 + 0.25 * hard) of what the full
            throttle gives: more gas is more nose at any difficulty
    spot  = -0.4 at 6 m/s and under to +0.4 at 26 m/s and on to +0.55 at 40, + 0.02 for each m/s2 gained, plus a
            wander of 0.03 to 0.12 (by the difficulty), starting within 0.15 of the needle, never faster than
            0.35 a second (a stoppie: -0.3 at 4 m/s to +0.3 at 20, and up with how hard the bike is slowing)
    inst  = (0.5 + 0.1 * (1 + 0.5 * hard) * seconds so far, up to 14) * (0.5 + 0.5 * difficulty)
            * (1 + 2.5 * hard * (b - spot)^2)      hard = 0 at difficulties 1 to 3, up to 1 at 10; the green is
            0.2 - 0.08 * hard each side of the spot
    input = push + weight - braking                                  (a stoppie: brake and throttle swapped)
    push  = over hold: max(2.0 * (1 - hold), 0.85) at the full throttle, the trigger's way there evenly
            under hold: down to -max(2.0 * hold, 1.44) with it shut
    braking = (0.9 + 2.0 * how far the needle is over the spot) * brake^1.4    (Cross is a brake of 0.7)
    weight = 0.35 * stick held back, 1.6 * stick pushed forward (it pulls the front down),
             + 0.75 * (stick - its mean of the last 0.4 s): a flick counts at once and fades
    help  = balance_assist / 100 on the throttle or with the stick back, 0 otherwise
    ease  = the wheelie's first second (half a second at the top difficulty), from a quarter up to 1

`difficulty` is `balance_difficulty`. It and `balance_assist` both come from the one `wheelie_difficulty` (1 to 10)
the menu has: 100/0.3, 70/0.3, 45/0.3, 35/0.6, 30/1.0 (5, as the mod comes), 20/1.2, 10/1.5, 5/1.8, 0/2.1, 0/2.5.
`config.lua` can still write either of the two itself.

The input is a real wheelie's: the engine carries it, the brake is the save, the rider's weight only trims. `hold`
is the throttle that keeps the needle still. It begins on about the throttle the bike keeps its speed on with the
stick held back (0.46 up to 8 m/s, 0.72 from 15: from a Sanchez's recorded rides, where the bike loses 2 m/s2 with
the throttle shut and gains 6 to 7 wide open when slow), and from the wheelie's second second it goes to the
rider's own: the mean of the throttle over the last second, the stick held back counted as the throttle it is
worth, between 0.3 and 0.95. So a wheelie rides on a little throttle (and slows) or a lot (and gains), and the
balance is kept with a little more or less than that. With one `hold` for everyone a needle kept up was a bike
gaining 1 to 3 m/s2: a wheelie could only get faster. The full throttle always lifts and shut always drops,
whatever `hold` is.

`inst * (b - spot)` is what makes it a balance: the needle runs away from the spot, faster the further off it is
and faster as the wheelie goes on. `wobble` is three slow sines, so it never rests. `help` takes so much of the
running away off and puts a pull to the spot in its place: at difficulty 1 a wheelie holds by itself on the
throttle and comes down when it is let go. `ease` is there because the pull that starts a wheelie is the same
stick held back: without it that pull alone ran the needle off the end in half a second.

The spot isn't in one place because nobody rides a wheelie at one height. It goes with the speed like a gauge, so
the rider follows it along the dial and the bike's nose goes with it.

A wheelie ends when the needle leaves the dial, the front is down, the bike slows under 3 km/h, leans over 45
degrees, or is off the ground for more than a quarter of a second (a bump is ridden through). Past +1 the bike
loops out: it is led on up at 90 degrees a second until it is past its own balance (76 degrees) or for 0.7 s, then
let go, and gravity takes it over; for 1.5 s after, nothing pushes the bike (`loop_out = false`: the front only
comes down). Otherwise the front is set down at up to 130 degrees a second (`soft_set_down`), so it doesn't slap
down.

A stoppie goes by the same rules the other way round. Its dial's middle is 0.6 of the wheelie's (about 19 degrees
on a motorbike, 8 each way), the brake carries it as the throttle carries a wheelie (the needle stands still on
half of it), the throttle lets it down, and its spot comes down the dial as the bike slows, so the back is down as
the bike stops.

`pad.ly` is under zero with the stick pulled back (in a ride's recording the game's own wheelie came up at -1).
`invert_stick` is for a pad read the other way up.

## The keyboard

A runner's keys give the game a throttle and a brake, all or nothing, and no lean. `KEYS` makes a stick of two keys:
the lean goes to its end at 8 a second and back at 12, and `wheelieTick` reads it in the stick's place. A throttle
that is only on or off can't balance a needle, so on the keys held means the holding throttle (the needle stands
still), and the key that lifts this end takes it on up to the full one. The holding throttle doesn't follow the rider
here, a lean key weighs less than a stick at its end (0.35 up, 0.9 down), and the key that brings this end down takes
the assist's help off, or an easy wheelie couldn't be put down with the throttle held. The start assists are always
on: with no stick the game has no wheelie of its own to be got up into. In the stand-in, a rider who sees the needle a
quarter of a second late keeps it up for 20 s at difficulty 5, about 8 s at 7 and 4 s at 10.

`S.keys` says who rides: the keys with no controller for a second, or from a press of a lean key until the left stick
is moved up or down.

## The guide

With `wheelie_guide`, and with no controller when `config.lua` has no lean keys, nothing in the last section runs:
`WH.guide()` only watches. A wheelie is the front 7 degrees up with the back on the ground for a quarter of a
second; the needle is the bike's real pitch on a dial from 6 to 62 degrees (a stoppie's 3 to 31), and the green
spot is `WH.ideal(speed)`: 44 degrees at 8 m/s and under, 37 at 15, 30 at 22, 24 from 28, 7 degrees each way,
moving at most 12 degrees a second. Those come from the drive a Sanchez had left, wide open, by speed and nose
angle in rides' recordings (the table is in the comment over `WH.GUIDE`): the faster the bike, the less the engine
has left and the lower the nose has to ride for it to go on pulling. Other bikes haven't been measured, and the
stoppie's green (10 to 18 degrees) is a first guess. No lift, no hold, no loop-out, no set-down. Every row the
recorder keeps in this mode is the game's own physics, which is what the table should be remade from.

When the wheelie changes hands (a controller plugged in or pulled out, the menu's switch) one that is up ends and
counts as far as it got.

## When a wheelie is over

`WH.result()` shows its length for 2.6 s under where the dial was, with the longest so far or NEW BEST. It counts
once it has lasted 0.8 s and gone a metre, and only when it is ridden out: a loop-out shows LOOPED OUT (a stoppie:
ENDO) and one that goes over on its side shows nothing. The two bests, a wheelie's and a stoppie's, are kept in
`store.json` (`best`). The line is drawn from the frame and not from the bike's tick, so a rider thrown off still
reads it.

## The hop

The hop is on the left stick's flick (below), which asks for the full hop at once. A key (`key_hop`, B) or a
button (`pad_hop`, none as the mod comes), held preloads (0.35 s for the full hop, a bar shows); let go on the ground, or within 0.18 s of
leaving it (a ramp's lip), and the bike gets an upward change of velocity of `sqrt(2 g h)`, where `h` is 30 % of
`hop_height` for a tap up to all of it (three quarters of that off a lip, on top of what the ramp gave), over two
frames (`APPLY_FORCE_TO_ENTITY_CENTER_OF_MASS`, in the world's axes). No turning push goes with it: the bike stays
as it is, and in the air it is the game's.

Three frames on, the mod compares the upward speed the bike got with what it asked for and scales the next hop by
it, kept for each model in `store.json` (`hop`): in the stand-in, a game that gives half of each push is hopping
the full height by the third hop. The log says the first three corrections. Only a hop from flat ground counts: on
a ramp the ramp lifts the bike too, and its lift was once taken for the push.

The left stick flicked from its bottom to its top (`FLICK`, `hop_flick`) asks for a full hop at once: both ends past
0.7, 180 ms at most between them, never more than 0.6 to a side on the way. The stick's other jobs come first: no
flick counts with a wheelie or a stoppie up or ended in the last 0.4 s (forward brings the front down), on the
brake (a stoppie), in the air, or until the kickstart is done with the engine (1.5 s after it fires). On the
throttle the flick's own pull can start a wheelie, so one younger than 0.25 s doesn't stop it.

With `pad_hop = "rs"` the hop's button is also the game's look-behind camera. The mod then asks the game not to
look back while the hop is on (`DISABLE_CONTROL_ACTION`), but the game doesn't always listen: that is what the plugin is for.

## The kickstart

A motorbike or a quad the rider is seen getting on (on foot one frame, in its driver's seat later) at a standstill
has its engine turned off: `SET_VEHICLE_ENGINE_ON(vehicle, false, true, true)`, on every frame, since the game
starts it again by itself otherwise. The throttle brings up the kick's display where the balance dial sits
(`KICK.draw`): the word KICK, beside it the lever's way, a straight row of dots from top to bottom with the lever
on it, a bright dot that goes where the stick goes, and under them what to do (`KICK.says`: LEFT STICK UP, THEN
DOWN; AGAIN after a kick that didn't start it; HARDER, in red, after a stroke too slow to be one; STARTED, all of
it green, as the engine fires). Its lettering is Bahnschrift, ViceHook's fonts 2 and 3. The left stick is the
lever: at its top, then at its bottom no more than 320 ms later, is a kick (`KICK.tick`). A bike already ridden
this run takes one, a new one one to three at random. On the last kick the
engine is turned on, and for 1.5 s more the game is asked on every frame to keep it on: the throttle, held all the
while, has asked the game for a start of its own, which otherwise runs on after the kick and takes the engine
through its starter once more. Each kick is one small push down on the bike (`APPLY_FORCE_TO_ENTITY_CENTER_OF_MASS`).

The game has no native that says whether an engine runs, so the mod never guesses whether a bike was left running:
it asks for the kick every time the rider gets on. What it can check, it does: a bike that drives off on the
throttle with its engine "off" is given up on (twice, and the kickstart is off for the run; the log says so).
Getting off a bike that wasn't started leaves its engine off and free to start by itself; switching the mod or the
kickstart off under the rider starts it. With no controller, or one nobody has touched in the quarter of a minute
before getting on (a rider on the keyboard), the two lean keys are the lever, forward and then back, with 450 ms for the
stroke instead of 320. Until the kick there are
no wheelies and no hops, and no button is kept from the game. Walking
the bike back is the game's own reverse, which it does only with the engine on, so while the brake is held at a
standstill the engine is on (at once, no starter), and off again when it is let go or the throttle is touched
(`KICK.walk`). A push by the mod, tried first, moved nothing in the game: up to 9 m/s² against wheels the brake holds.
The log says how far ("walked back 2.1 m, up to 1.5 m/s, the engine off again"). The first time ever that a rider sits on the throttle
without kicking, a note says whose kickstart it is and that the menu switches it off (`KICK.hint`; a note is one
line of some fifty letters).

## Which vehicles

Motorbikes, quads and bicycles are known by their spawn-list names (the lists are at the top of `main.lua`):
`IS_PED_ON_ANY_BIKE` said "no" for a Manchez and a Sanchez in a ride's log. A vehicle the mod took for no bike is
looked at again as it is ridden (`lookAgain()`): the game may say "bike" once the rider is seated, and a
two-wheeler leans into its turns with both wheels down. Leant over 20 degrees both ways, a third of a second each,
while it turns as hard as that lean means and always the way it leans, it is a motorbike from then on, kept in
`store.json` (`bikes`). A car is none of that: it has doors, and when it stands at such an angle it is on a slope.

## The plugin

`ViceWheelie.asi` does the one thing a Lua mod can't: it keeps the mod's buttons (the hop, the menu's while it is
open) from the game while they are the mod's. The Lua mod says which over ViceHook's event bus:

    Lua -> plugin  "vicewheelie:state"  {"hide": SDL_GamepadButton bits}, on every change and at least every
                                        200 ms. When they stop (the game paused, the mod off or failed) the
                                        buttons are the game's again after 0.4 s.
    Lua -> plugin  "vicewheelie:hello"  {}: asks for the next message
    Lua -> plugin  "vicewheelie:shown"  {"on": 1 = the mod drew something this frame}, on every change and a few
                                        times a second while on
    plugin -> Lua  "vicewheelie:plugin" {"version": 2, "build": "1.5.2", "hooked": bool, "pad": kind,
                                         "gradient": bool, "styled": bool}
    plugin -> Lua  "vicewheelie:hold"   {"buttons": bits}: a press of Options, Share or the touchpad is held back

The plugin filters what the game reads from `SDL_GetGamepadButton`: a held button whose bit is set comes back as
not pressed. ViceHook hooks that function itself with MinHook: a 5-byte jump at its start leads to a relay
(`jmp [rip+0]` and an address), and the address is ViceHook's detour. Another plugin may have put a jump of its
own there since, to a relay of its own.

**The plugin changes no code.** It gets into the line by changing one address: the one in the relay the jump leads
to. That address is pointed at a relay of the plugin's own, and the address that was there becomes the filter's
next. The game's read then goes: the jump, that relay, this filter, whatever the relay led to before, SDL. So the
filter stands in front of ViceHook's hook, and ViceHook (and the Lua mod) still see the button. The change is one
8-byte compare-and-swap of data that lies in one cache line: a thread on its way through reads the old address or
the new one, never half of each.

The plugin's relays are **records** of 64 bytes: the relay, a mark, the address the filter calls next from there,
and the filter's own address. While a record is in the line its relay leads to the filter. When the plugin leaves
that place (the line changed, or the plugin is unloaded) the relay is pointed at the record's next instead, and
stays so for the life of the process: whatever still leads to it goes on past, never into a place the plugin has
left or into a module that is gone. A new place gets a new record. So the filter is in a line at most once, and
nothing it left behind can make a circle. Records are never freed (256 at most, four pages).

Every two seconds (every half second while out of the line) the plugin looks at the line and moves when it is out
of it: the relay it stood in was set back or is gone, what came after it is gone, ViceHook hooked a fresh
`SDL3.dll`, or the line can be read to its end and the filter isn't in it. When another plugin's code stands in
front and the line can't be read past it, the filter stays where it is: hooked over, it is still in the line,
behind. Only if no read comes through it for ten seconds does it take that for being left out, and moves to the
front. Other plugins can stand in the same line the same way; one that keeps records like these is read through, so
each knows where it stands.

It never calls SDL itself: every SDL gamepad call takes SDL's joystick lock, and a call from the script thread can
hang the game.

Two things another plugin could do are met with care. One that sets its relay back each time this filter stands in
it is left alone after three tries. One that puts its own filter in front of this one again while it is also this
one's next has made the line a circle: the filter cuts such a read short (64 reads deep), stays exactly where it
is, and the log says to take that plugin out.

On a plugin reload (ViceHook's Insert key) every plugin's unload handler runs before any is unloaded; the plugin's
takes it out of the line and waits a moment for a read that was in the filter already to leave it. When the game
closes it touches nothing.

If the runner doesn't read the pad through SDL 3 there is no line to join: the plugin says so in `ViceHook.log`
after two minutes, the menu says a hop button, if one is set, isn't kept, and everything else works.

## The game's own screens, the menu and Vice Bike

Nothing of the mod's lies over the game's own screens (`SHY` in `main.lua`).

The pause menu and the map hold the game's scripts, and ViceHook runs its mods from one of them: no frame of the
mod's runs while they are up, and ViceHook shows the last picture it drew. So the picture has to be gone before the
screen comes. From the frame Options, Share or Escape is seen down nothing is drawn, until two seconds after it, or
until frames that had stopped come again. To make sure of it, the plugin holds a press of Options, Share or the
touchpad back from the game while the mod says it has something on the screen, for 250 ms at most.

The D-pad's down, left and right arrows, held, are Quick Navigation, the vehicle menu and the partner menu. The game
runs on under them; nothing is drawn from an arrow's first frame until it is let go, and 0.4 s more after a hold.
In the mod's own menu, and held after R1 to open it, the arrows are the mod's and the game doesn't get them.

As a second look at a pause: the game's own clock standing still for 150 ms is a pause
(the pause menu, the map): the buttons go back to the game, nothing runs and nothing is drawn, and the mod's menu,
if it was open, is shut (`DIAL.menuShut`) and stays shut until it is opened again with the game running; its key
and the pad's buttons don't open it over a pause. A screen faded to black (a respawn, a shop, a mission's cut:
`CAM::IS_SCREEN_FADED_OUT`, asked every 150 ms, `DIAL.fade`) is drawn over by nothing either: no dial, no hop bar,
no kick's display, and a wheelie's result from before the fade doesn't come back after it.

With the mod switched off in the menu, on foot or in a car it keeps no button but its open menu's (anything the mod holds, a
button or an engine, is given back the moment it stops using it). Switched off, it says so once in a run, the first
time the rider is then seen getting on a bike: the menu opens with its cursor on that switch, and a slip there
would otherwise never be noticed.

The menu is a ViceHook window with colours of its own (sea green). What it changes is kept in `store.json`
(`menu`) on top of `config.lua`. Its rows have short names that say what a thing is ("Balance wheelies", "Wheelie
start assist", "Bikes need a kick to start") under a heading each (WHEELIES, BUNNY HOP, KICKSTART, DISPLAY), and
what a row does is said in one line at the menu's foot for the row under the cursor (`DIAL.TIPS`, `DIAL.tip`).
ViceHook's window draws with the mod's own `vh.draw`, so `DIAL.window()` stands in for `vh.draw.text` and
`vh.draw.rect` while it draws: the rows come out in Impact, and the row under the cursor is known (its highlight
is drawn just before its label), which is what that line goes by. "Balance wheelies" is `wheelie_guide` the other
way round: ticked, the mod carries the wheelie.

Vice Bike, the mod this one grew out of, moves the same bikes and has the same menu keys. It says every half
second that it is there (`vicebike:alive`). While it is switched on Vice Wheelie leaves the bike to it, so the two
never push one bike, and tells the rider once to take it out. That is the only event of another mod's it listens
for, and it sends none but its own.

## The ride recorder

With `record = true` in `config.lua` (off as the mod comes, and not in the menu) `recTick()` keeps a row every
30 ms of each wheelie, lift, set-down and hop, and half a second before and after: the time, the mode, height,
speed, pitch and roll, the three turning speeds, the inputs, the needle and the spot, the angle `pitchRamp()` is
after and the push given. The newest thousand go to `bikelog-<model>.csv` in the mod's folder once the bike is back
to plain riding (at most once a minute) and on leaving the bike. `vh.write_file` writes the whole file each time,
which is why it is kept small and rare; a save that takes 4 ms or more is said in the log. One ride's file says
what the game made of each push, which the stand-in can only guess. Every number in this file's tables came from
such recordings.

## Testing without the game

`lua5.4 tools/test.lua` runs `tests/*.lua` against `tools/fake-game.lua` (ViceHook's stand-in for its Lua API) and
`tests/support/bikesim.lua`, a small rigid-body bike: it rolls along its nose, pitches up about either wheel with
gravity pulling it back down, flies, and takes the mod's pushes as changes of velocity (stronger or weaker on
request, for a game that makes more or less of them), and has an engine that can be off. The tests ride it:
wheelies at each difficulty, stoppies, hops, the kickstart, the guide, the menu, the game's own screens (a pause,
a fade), the events, a rider with no controller, Vice Bike beside it.

`plugin/test/hook_test.cpp` builds the plugin's source for the host with a stub `windows.h` and plays the line at
`SDL_GetGamepadButton`: ViceHook's hook, other plugins that hook over the jump or put a bare filter into a relay,
two copies of this plugin, a fresh `SDL3.dll`, plugin reloads in any order. After every step a read is sent down
the line and must end, must reach ViceHook's hook, and must never enter a module that is gone. Its last part does
that for some 18,000 random orders.

`scripts/build.sh` runs both, the linter and the build.

## Beside other mods, and what a frame costs

`SHY.menuTell` emits `menu_opened` and `menu_closed` with `{"by": "vice-wheelie"}`, ViceMenu's own two events, on ViceHook's
bus. Closed is said once the menu's buttons are up (`S.menuDrain`), and they are kept from the game until then. A mod
that loads while the menu is open (`mod_loaded`) is told again.

No frame rate may be lost to the mod. The pad and the clock are read once a frame (`FRAME.first`), the frame's length is
asked for only on a vehicle the rider drives, and the drawing's sizes only when something is drawn. `store.json` is
written only when he stands still, is off the bike or opens the pause menu (`SAVE`). `tests/test_others.lua` counts the
calls into ViceHook and the game and fails when a frame gets dearer: 7 on foot, 5 switched off, 20 riding, 32 in a
wheelie. Only `record = true` writes a file while riding: it is for reports and off as the mod comes.

## What's left

- The rider's own pose would need the game's animations, which nobody has mapped for GTA VI bikes yet: a wheelie
  and a kick have none. The same goes for tricks in the air, which is why this mod has none.
- The guide's table and the throttle that holds a wheelie were measured on a Sanchez. Other bikes ride by the same
  numbers.
- The engine sound is the game's.

# How Vice Bike works

Notes for anyone reading the code or tuning it. Vice Bike 0.8.0 is built on what Vice Shift found on GTA VI build
1.0.2.1 under VODKA and larp with ViceHook 0.24.0 (its `docs/HOW-IT-WORKS.md`), and tested offline; nothing here has
been measured on a bike in the game yet.

## What the game gives a script

- No natives for a bike's wheelie, its rider's lean, or a bunny hop.
- Setting an entity's speed every frame fights the physics (Vice Shift 1.0 learnt that on cars). The mod never sets a
  speed, a rotation or an angular velocity.
- An impulse works: `APPLY_FORCE_TO_ENTITY` and `APPLY_FORCE_TO_ENTITY_CENTER_OF_MASS` with kind 1, scaled by the
  vehicle's mass, are a change of velocity. Vice Shift's engine braking and handbrake assist push a car that way.

## Reading the bike

Each frame the mod reads three points: the bike's middle and the points a metre ahead and a metre above it, in the
world (`GET_OFFSET_FROM_ENTITY_IN_WORLD_COORDS`). From those it has the bike's forward, up and right axes, its pitch
and its lean. Between two frames, for a small turn about the right axis the nose moves up as far as the top moves
back, and the same for the other two axes, so `turned()` gives how far the bike turned about each of its own axes:
pitch (nose up), yaw (nose left) and roll (right side down), divided by the frame time for the turning speeds. In the
air these add up to the turns of a trick, so a backflip counts whatever the bike's heading or lean.

`IS_ENTITY_IN_AIR` says whether all its wheels are off the ground (`GET_ENTITY_HEIGHT_ABOVE_GROUND` if that fails),
and `IS_VEHICLE_ON_ALL_WHEELS` whether one end is up.

## Turning the bike

`rotPush()` turns the bike about its middle without moving it: two equal and opposite impulses in the bike's own
axes, one 0.75 m ahead of the middle and one as far behind (0.55 m on a bicycle, 0.85 m on a quad) for pitch and yaw,
one on each side for a roll. At most 0.45 m/s at each end in one frame in the air, 0.6 on the ground (where a weak
push is the game's doing, not a wish for a hard one).

**Where a push is made is along the world's axes.** `APPLY_FORCE_TO_ENTITY` takes the push itself in the bike's
axes (as its flag says) but the place it is made as a world-axis offset from the bike's middle, whatever the second
flag says. Up to 0.3.0 the place was given in the bike's axes (0.75 m "ahead" was 0.75 m north), so the pitch push
pitched a bike that faced north, rolled one that faced east or west and pitched one that faced south the other way:
the side-to-side flip of the first three rides, and why the turning "learnt" came out differently each time. Now the
bike's nose and right side are given as they point in the world (`orient()`), and the recorder keeps the heading
(`hdg`) so a ride shows it. If the pushes still don't hold the bike (it rolls hard, or runs from the angle asked
for, a fifth of a second long), they rest for three seconds and the log says so; nothing is turned round.

`steer()` asks for a turning speed about each axis it is given: the push is what takes the bike a share of the way
there in this frame (`quick` per second), divided by the axis's **gain**, the turning speed a push of 1 m/s gives.
The gain is 3 rad/s per m/s in the air and 1.5 on the ground, where a wheel is in the way and the bike turns about
it. Neither is learnt as the bike is ridden, and nor is which way a push turns it. 0.1.0 and 0.2.0 did learn them,
from the change in turning speed after each push; but in the game the bike's own lean (the stick pulled back brings
a quad's front up at about 0.4 rad/s by itself), the rider and the ground turn the bike at the same moments, and the
fit took their doing for the push's. On the second ride it turned the pitch push round before the first wheelie, the
controller then pushed the front up to hold it down, and the quad went to 82 degrees at 6 rad/s. That ride's
recording (`bikelog-blazer4.csv`) gives the real numbers: the push as written turns the nose up, 1.2 to 2.5 rad/s
for each m/s on the ground. The controller is built to hold with the game making half or twice as much of a push.

`pushCheck()` turns the pushes off until the mod is loaded again if a push was followed, twice within a second, by a
jump of over 25 rad/s in the bike's turning with nothing hit (a game that takes them in some other way).

## The guide

With `wheelie_guide` (the default since 0.7.0) nothing in the next section runs: `WH.guide()` only watches. A
wheelie is the front 7 degrees up with the back on the ground for a quarter of a second; the needle is the
pitch on a dial from 6 to 62 degrees (a stoppie's 3 to 31), the green spot `WH.ideal(speed)`: 44 degrees at 8 m/s
and under, 37 at 15, 30 at 22, 24 from 28, moving at most 12 degrees a second, 7 degrees each way. Those come
from the drive a sanchez had left, wide open, by speed and nose angle in rides' recordings (the table is in the
comment over `WH.GUIDE`); other bikes haven't been measured. No lift, no hold, no loop-out, no set-down: the
wheelie ends when the front is down, and a rider the game throws off is a bail. Every row recorded in this mode
is the game's own physics, which is what the table should be remade from.

## Wheelies, stoppies and the balance meter

(The wheelie the mod carries itself, `wheelie_guide = false`.)

A wheelie is the front 7 degrees up with the back wheel on the ground and the bike rolling; a stoppie the back up.
The game's own wheelie counts (a stoppie only with the brake on and the stick forward); the assists make one: throttle over 80 % with
the stick pulled back over half brings the front up at 75 degrees a second to
just under the balance point; a brake over 70 % with the stick pushed forward, above 5 m/s, lifts the back.

Every push on the ground goes through `pitchRamp()`: an angle it is after, moved towards the goal at a set rate and
never more than 12 degrees ahead of the bike, and a push from the error in angle, the turning speed and the error
summed (which ends up carrying gravity's share), at most 26 rad/s2. So the bike is led, not thrown: in the stand-in
no push is over 0.1 m/s at the game's guessed gain, and the bike never leaves the ground.

A wheelie starts only with the stick pulled back (the front in the air off a jump or a bump is none), and one that
has ended isn't caught again until the front has been down or the stick is pulled afresh. The mod's help brings the
front up to 0.05 (easy) to 0.35 (the top difficulty) of the meter under where the green spot is at this speed; there (or 0.6 s in) the meter takes over. Its needle
`b` runs from -1 (falling back down) through 0 (`balance_point` degrees, 32 on a motorbike) to +1 (over the top),
18 degrees each way on a motorbike: 14 to 50 (no steeper: a ride's recording has the game giving a bike with its
nose over 35 degrees half its drive at 10 to 15 m/s, and next to none over 45, so a steep wheelie only loses speed). Each frame:

    db/dt = run - 3 * help * (b - spot) + (1 - help) * wobble + ease * (1 - 0.5 * help) * input
    run   = inst * (1 - help) * (b - spot); under the spot never more than (0.5 + 0.25 * hard) of what the full
            throttle gives: more gas is more nose at any difficulty
    spot  = -0.4 at 6 m/s and under to +0.4 at 26 m/s and on to +0.55 at 40, + 0.02 for each m/s2 gained, plus a wander
            of 0.03 to 0.12 (by the difficulty), starting within 0.15 of the needle, never faster than 0.35 a
            second (a stoppie: -0.3 at 4 m/s to +0.3 at 20, and up with how hard the bike is slowing)
    inst  = (0.5 + 0.1 * (1 + 0.5 * hard) * seconds so far, up to 14) * (0.5 + 0.5 * balance_difficulty)
            * (1 + 2.5 * hard * (b - spot)^2)      hard = 0 at difficulties 1 to 3, up to 1 at 10; the green is
            0.2 - 0.08 * hard each side of the spot
    input = 2.0 * (throttle - hold) + weight - braking                     (a stoppie: brake and throttle swapped)
            over hold: the full throttle gives max(2.0 * (1 - hold), 0.85), the trigger's way there evenly
    braking = (0.9 + 2.0 * how far the needle is over the spot) * brake^1.4  (Cross is a brake of 0.7)
    hold  = 0.46 at 8 m/s and under to 0.72 at 15 m/s and over              (a stoppie: 0.5)
    weight = 0.35 * stick held back, 1.6 * stick pushed forward (it pulls the front down),
             + 0.75 * (stick - its mean of the last 0.4 s): a flick counts at once and fades
    help  = balance_assist / 100 on the throttle or with the stick back, 0 otherwise
    ease  = the wheelie's first second, from a quarter up to 1

`balance_assist` and `balance_difficulty` both come from the one `wheelie_difficulty` (1 to 10) the menu has:
100/0.3, 70/0.3, 45/0.3, 35/0.6, 30/1.0 (5, the default), 20/1.2, 10/1.5, 5/1.8, 0/2.1, 0/2.5. config.lua can still
write either of the two itself.

The input is a real wheelie's: the engine carries it (`hold` of the throttle holds the needle still; shut it
drops), the brake is the save (Cross counts too), the rider's weight only trims. `hold` begins on about the
throttle the bike keeps its speed on (0.46 up to 8 m/s, 0.72 from 15) and from the wheelie's second second goes
to the rider's own: the mean of his throttle over the last second, the stick held back counted as the throttle
it is worth, between 0.3 and 0.95. So a wheelie rides on a little throttle (and slows) or a lot (and gains), and
the balance is kept with a little more or less than that. The full throttle always lifts (0.85 a second at
least) and shut always drops (1.44 at least), whatever `hold` is. Up to 0.7.1 `hold` was fixed: a needle kept up
was a bike gaining 1 to 3 m/s2, and a steady three quarters of the throttle took the needle on up and over.
Up to 0.3.2 the stick was nearly all of it, and Claus found it "just balancing on the left joystick".

`inst * b` is what makes it a balance: the needle runs away from the middle, faster the further out it is, and
faster as the wheelie goes on. `wobble` is three slow sines, so it never rests. `help` is the wheelie assist: at the default 70 the needle is pulled to the middle
instead of running away, so a wheelie holds by itself on the throttle with the stick only leaning it (full back
settles near +0.4), and comes down when the throttle is let go. A wheelie that has ended isn't caught again on its way
down unless the stick is pulled back. `pad.ly` is under zero with the stick pulled back (the recording again: the
game's own wheelie came up at -1); up to 0.2.0 the mod read it the other way up and worked against the rider's pull.
The needle starts where the bike is (a little
short of the middle), and `ease` is there because the pull that starts a wheelie is the same stick held back: in
0.1.0 that pull alone ran the needle off the end in half a second. The mod holds the bike at the balance point plus
16 degrees for each whole needle. Past +1 the bike loops out: it is led on gently, 25 degrees past the balance point
or for 0.7 s, and let go, and gravity takes it over; the combo is lost (`loop_out = false`: it only comes down). For
1.5 s after, nothing pushes the bike and the air control is off. Past -1, or with the speed gone, the wheelie ends
and the front is set down at up to 70 degrees a second (`soft_set_down`), so it doesn't slap down.

A wheelie scores `wheelieRate` points a metre (10 on a motorbike, a stoppie twice that), half as much again with the
needle in the middle fifth. It joins the combo after 0.8 s as WHEELIE, with its distance in metres, and keeps the
combo waiting for as long as it lasts.

## The kickstart

A motorbike or quad the rider is seen getting on (never the one he is on when the mod loads, nor one rolling at
over 3 m/s) has `VEHICLE::SET_VEHICLE_ENGINE_ON(bike, false, true, true)` called on it each frame until it is
kicked over, then `(bike, true, true, false)` once. Meanwhile the mod does nothing else on the bike and keeps no
button from the game. The throttle over 0.2 shows the dial for five seconds: the arc with
the lever's dot, and in the middle an L3 with an arrow for the way the stick has to go next (`KICK.way`), no words. A kick is `vh.pad().ly` (`ry` with `kick_stick = "right"`) from past
0.6 one way to past 0.6 the other within 320 ms of leaving the first end; the first quick stroke fixes the
kick's direction and strokes the other way are the lever coming back. Kicks needed, every time the player gets on:
1 on a bike he has been on this run (by its handle, the last 25 kept), 1 + floor(random * 3) on a new one. The
game has no native for whether an engine runs; 0.6.1 to 0.9.1 guessed it from the exit button and were wrong, so
since 0.9.2 there is no guess. Each kick is a 0.5 m/s
push straight down. The engine call was first seen working on Dec 21 2026 (a sanchez), and the mod still checks: three
failed calls, or the bike 4 m/s faster than it was with 0.8 s of throttle behind it, and the kickstart is given
up on that bike (twice: for the run), the engine handed back running, and `ViceHook.log` says why. Leaving the
bike unstarted turns the engine off with the game's own start allowed again; turning the mod or the kickstart
off while sitting on it starts it.

## The hop

The hop button held preloads (0.35 s for the full hop, a bar shows); let go on the ground, or within 0.18 s of
leaving it (a ramp's lip), and the bike gets an upward change of velocity of `sqrt(2 g h)`, where `h` is 30 % of
`hop_height` for a tap up to all of it, three quarters of that off a lip, over two frames
(`APPLY_FORCE_TO_ENTITY_CENTER_OF_MASS`, in the world's axes).

Three frames on, the mod compares the upward speed the bike got with what it asked for and scales the next hop by
it, kept for each model in `store.json` (`hop`): in the stand-in, a game that gives half of each push is hopping the
full height by the third hop. The log says the first three corrections. Only a hop from
flat ground counts (since 0.9.8): on a ramp the ramp lifts the bike too.

## The air

A jump starts when the wheels leave the ground and counts once it lasts 0.25 s; the air control waits 0.15 s, so a
bump the game calls air mid-wheelie turns nothing. A stick held back when the bike leaves the ground out of a
wheelie, a lift, a loop-out or a hop is the wheelie's pull, not a wish for a backflip: the pitch stick counts again
once it is let go, or with over 1.2 s of air left (a ramp). With `air_control` the left stick
is a push on the bike's turning, by momentum (since 0.9.3): back / forward builds up a flip at 720 degrees a second
each second, up to `flip_speed` (330 degrees a second), left / right a spin (900, up to `spin_speed`), and with R1
held left / right a roll (720, up to `roll_speed`). Let go and the turn carries on, fading by a third a second; the
stick the other way slows it, twice as hard as it builds up. (Up to 0.9.2 the stick set the turning speed at once
and the assist pulled a let-go turn to a whole one straight away.)

The stick's smaller direction counts only from half the larger one (`AIR.straight`, since 0.9.6): pulled back and a
third to one side is a straight flip, and a diagonal is both.

Since 0.9.7 the rider steers a flip about the bike's side-to-side axis, a spin about the line straight up from the ground
and a roll about its length (`AIR.together` turns those into the bike's own axes, `AIR.apart` back), so a spin is flat
with the nose up too, and the trick counter counts the same three. With `air_assist` a small push brings the bike
level across while it isn't rolled.

With `air_assist`, the stick let go and under 0.8 s to the ground (from the height and the falling speed), the bike
turns to its landing: no lean, nose along the way it travels and a little down along the way it falls. That is one
turn about one axis (`AIR.toLanding`), from the way the bike really points, timed to end 0.1 s before the wheels touch
and at most 450 degrees a second. There are two ways round: the one nearer to how it already turns is taken, the long
one only if it fits in the time. So a flip well on its way is finished, and one just past upright is brought back.
With `ride_backwards` (since 0.10.0) a let-go spin on its way to within 45 degrees of a half turn lands backwards
instead (`AIR.toBack`; since 0.13.0 it chooses among the half turns the bike can still reach before the ground, so a
spin let go late takes the 180 when the 360 is too far, and the spin is counted to match the way the bike landed), and on the ground `AIR.fakie` holds the bike upright, starts no wheelie and keeps the combo
waiting while it rolls backwards (4 s at most). How the game's bikes roll backwards at speed hasn't been recorded yet.
While a spin is still held, only the nose is brought level; while a flip or a roll is held, nothing is.

**The landing.** On touching down the mod looks at the bike's lean from upright and how far its nose points from the
way it goes. Under 45 and 50 degrees it is clean: the turns are counted (a flip is a whole turn give or take 50
degrees, a spin a half turn give or take 35), scored, and the bike held steady for 0.3 s (`landing_assist`: a two-wheeler's lean only, lightly). Under 14 degrees both it is PERFECT, a quarter of the jump's points on top. Otherwise it is a bail:
the combo is lost, and so it is when the rider comes off mid-trick. `stay_on` keeps the game from throwing the rider
off (`SET_PED_CAN_BE_KNOCKED_OFF_VEHICLE` never) from take-off until 0.9 s after a clean landing; a bad landing gives
the game its own rules back at once.

With no whole turn made, the furthest the stick threw the bike out counts if it came back to under half of that and
under 30 degrees: a WHIP from 35 degrees of spin (300 points), a BIG WHIP from 75 (500), a TABLETOP from 40 degrees
of roll (450).

Two kinds of turn in one jump add a trick of their own: OFF-AXIS (flip and spin, 500), CORKSCREW (a roll with either,
600), TRIPLE THREAT (all three, 1500).

Points: backflip 1000, frontflip 1200, 180 a half turn, barrel roll 850 (more than twice for a double), BIG AIR for
over 2.2 s, a hop 60 to about 210, a plain jump of over 0.6 s AIR. The same trick again in one combo is worth 70, 45 and
then 25 %.

## The combo

Each trick adds its points and one to the multiplier. On the ground and out of a wheelie the combo waits 1.2 s for
the next trick (the bar under it), then banks points times multiplier, with a grade at 2000, 6000, 15000 and 40000.
The best is kept in `store.json` (`best`).

## No gears

Up to 0.8.0 Vice Bike had a gearbox of its own (Vice Shift's, smaller: a limiter through the bike's physics speed
cap, a clutch). It went in 0.9.0: gears are Vice Shift's. Since 0.9.0 the mod sets no speed cap and no
power multiplier, and the plugin only keeps buttons from the game.

## Vice Bike and Vice Shift

Vice Bike has its own plugin, `ViceBike.asi` (`plugin/`; it began as a copy of `ViceShift.asi`, the same author's,
MIT), and needs nothing of Vice Shift's. The Lua mod talks to it over ViceHook's event bus: `vicebike:hello`,
answered by `vicebike:plugin`, then `vicebike:state` `{"cap": 0, "hide": SDL button bits}` on every change
and at least every 200 ms while riding (the plugin ignores the cap since 0.9.0). The plugin gives the hidden buttons
back by itself when the states stop. It keeps buttons from the game by pointing the jump ViceHook's hook leaves at `SDL_GetGamepadButton` at a
filter of its own. `ViceShift.asi` does the same and hooks again over whatever it finds there every two seconds, so
two such filters over each other would call each other for ever: with `ViceShift.asi` loaded, `ViceBike.asi` never
hooks over a jump, and if its own is hooked over (Vice Shift's plugin loaded after it) it stays in the chain behind
it and doesn't hook again. With Vice Shift's filter on the jump first (since 0.9.4), `ViceBike.asi` joins it one
step on: the jump leads to Vice Shift's relay (`jmp [rip+0]` and the address of its filter), and `ViceBike.asi`
points that address at its own filter, which calls Vice Shift's. Vice Shift keeps and reuses its relay, so this
lasts; unloading puts the address back. The menu says when Vice Bike's buttons can't be kept from the game. (A plugin reload of
`ViceBike.asi` while `ViceShift.asi` is chained behind it is the one case not covered: restart the game instead.)

Both Lua mods would otherwise send states for the same bike, so Vice Bike says `vicebike:alive` every half second,
and Vice Shift 1.5.0 and newer leaves motorbikes, quads and bicycles alone while it has heard that in the last two
seconds.

## What's left

- Two rides in the game so far, both on one quad: the hop is learnt, but the balance point, the needle's speed and
  the assists' strengths are guesses to tune.
- The rider's own pose (a no-hander, a superman) would need the game's animations, which nobody has mapped for GTA VI
  bikes yet.
- The engine sound follows the game's automatic, as in Vice Shift.

## The ride recorder

With `record = true` (the default) `recTick()` keeps a row every 30 ms of each wheelie, lift, hop and jump, and half a
second before and after: time, mode, height, speed, pitch and roll, the three turning speeds, the inputs, the needle, the angle the
controller is after, the pushes given and the gains. The newest thousand go to `bikelog-<model>.csv` in the mod's folder
once the bike is back to plain riding (at most once a minute) and on leaving the bike. `vh.write_file` writes the
whole file each time, which is why it is kept small and rare; a save that takes 4 ms or more is said in the log (20 ms where only
`vh.ticks` can time it: that clock moves in 16 ms steps). One ride's file says what the game made of each push,
which the stand-in can only guess.

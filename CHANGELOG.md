# Changelog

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

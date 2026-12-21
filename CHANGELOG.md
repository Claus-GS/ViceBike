# Changelog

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

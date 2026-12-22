# Changelog

## 1.0.0 (2026-12-22)

The first Vice Wheelie. It grew out of Vice Bike 0.13.0 and takes its place: the wheelie, the stoppie and the hop
are the ones from there, unchanged in how they ride, and everything that wasn't finished is gone.

- Kept, as it rode in Vice Bike: the balance wheelie and the stoppie with the small round dial, the one difficulty
  slider, the game's own wheelie with the dial as a guide, the bunny hop on R3, the menu (F11, or R1 + D-pad down)
  and the ride recorder.
- Gone: air control and air tricks, the trick and combo score, the kickstart and the landing helps. In the air the
  bike is the game's.
- As the mod comes, the wheelie is the balance wheelie the mod carries (Vice Bike came with the guide). The menu's
  switch, or `wheelie_guide = true`, gives the guide.
- New: when a wheelie is over, its length stands for a moment under where the dial was, with the longest so far or
  NEW BEST. One that loops out shows LOOPED OUT and doesn't count. The longest wheelie and the longest stoppie are
  kept between sessions. `readout = false`, or the menu, turns it off.
- New: with no controller the mod rides as the guide, since the balance wheelie needs a stick and triggers.
- The ride recorder is off as the mod comes ("Record rides (for tuning)" in the menu turns it on).
- `ViceWheelie.asi` is the mod's own plugin, with one job: it keeps the hop button (and the open menu's buttons)
  from the game, so R3 doesn't also look behind. It patches no code: it changes one address in the relay that
  ViceHook's own hook on the pad's buttons jumps through, stands in that line with other plugins' filters whichever
  loads first, and steps out of it cleanly when ViceHook reloads its plugins.
- A mod of its own: a new id (`vice-wheelie`), folder, plugin and events. It needs no other mod and tells none
  anything. Installed beside Vice Bike it waits while Vice Bike is switched on, and says once to take Vice Bike
  out. Its settings start fresh.

Vice Bike's own history (0.1.0 to 0.13.0) is in this repository's git history.

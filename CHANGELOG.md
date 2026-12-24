# Changelog

## 1.5.2 (not out yet)

- Before its kick a bike can be walked backwards: hold the brake (or its key) and the rider pushes it back with his feet,
  the game's own way. Let go and the engine is off as before, and no kick is spent. It used to be stuck where it was,
  after a fall for one, until it was kicked over. (1.5.1, never out, pushed the bike itself: the brake held it.)

## 1.5.0 (2026-12-24)

- New: the keyboard. **Z** leans the rider back and **T** forward, so the balance wheelie and the stoppie no longer need a
  controller: throttle + Z brings the front up, brake + T the back, and then the throttle (a stoppie: the brake) is
  held down while Z and T keep the needle on the green spot. Let the throttle go and the front comes down. The
  difficulty counts as on a controller; the start assists are always on.
- **B** is the hop's key as the mod comes: held for a higher one, let go to jump, out of a wheelie too.
- The keys are `key_lean_back`, `key_lean_forward` and `key_hop` in `config.lua`, each one key or several
  (`"Z, NUMPAD5"`). A note says them the first time ever you ride with no controller, and the menu does too.
- With a controller nothing rides differently. The two mix: a lean key takes the ride to the keyboard, the left stick
  takes it back.
- The menu tells other mods when it is open and closed (`menu_opened`, `menu_closed`, as ViceMenu does), so its Circle and
  Square no longer work a mod that shifts gears with them. The press that shuts the menu is kept from the game and from
  other mods until it is let go.
- New: the kickstart on the keyboard. Hold the throttle, press **T**, then **Z** (the lean keys) within half a second.
  "Bikes need a kick to start" in the menu switches it off, as on a controller.
- The buttons are named as on the pad in use (Xbox: B, RB). With a controller in your hands the menu and the notes name
  its buttons, not F11.
- Lighter: the pad and the clock are read once a frame, and nothing is worked out that isn't drawn. The mod's own
  time a frame, measured offline, is under 1.3.0's in every case (a wheelie: a fifth less). Records and what a hop
  taught are written to the disk only when you stand still, get off or pause, never in the middle of a ride.
- The keyboard's map key (V) and arrow keys clear the mod's picture, as the pad's buttons do.
- The round dots of the dial are square, not missing, on a ViceHook that can't draw them (VISE's stand-in).
- ViceWheelie.asi is new as well: install the whole zip and start the game again.

## 1.3.0 (2026-12-24)

- Nothing of the mod's stays on the screen over the game's own screens and menus: not its menu, the dial, the hop's
  bar, the kick's display, a wheelie's length or a note.
  - The pause menu and the map: the game runs no mod while they are up, and the last picture stayed over them. It is
    now taken away before they come: ViceWheelie.asi holds the press back for a frame or two until it is gone.
  - Quick Navigation, the vehicle menu and the partner menu (D-pad down, left and right held): everything is hidden
    from the moment the arrow goes down until the menu has gone.
- R1 pressed in Quick Navigation no longer opens the mod's menu: R1 comes first, then D-pad down.
- The open menu's buttons are kept from the game on foot and in a car too, so an arrow held in it opens nothing under
  it. The mod draws its notes itself, at the top of the screen.
- ViceWheelie.asi is new as well: install the whole zip and start the game again.

## 1.2.0 (2026-12-23)

- The bunny hop is on the left stick's flick alone: R3 no longer hops, and is the game's look-behind again. The stick
  keeps the balance in a wheelie, so there is no hop out of one any more. `pad_hop = "rs"` in `config.lua` brings the
  button back beside the flick.

## 1.1.0 (2026-12-23)

- New: the left stick flicked from its bottom straight to its top is a bunny hop, at the full hop height. R3 hops as
  before. The flick is left alone in a wheelie or a stoppie and just after one, on the brake, in the air and in the
  kickstart, where the stick has other work. `hop_flick = false` in `config.lua` turns it off.

## 1.0.0 (2026-12-23)

The first Vice Wheelie. It grew out of Vice Bike 0.13.0 and takes its place: the wheelie, the stoppie, the hop and
the kickstart are the ones from there, the first three unchanged in how they ride, and everything that wasn't
finished is gone.

- Kept, as it rode in Vice Bike: the balance wheelie and the stoppie with the small round dial, the one difficulty
  slider, the game's own wheelie with the dial as a guide, the bunny hop on R3, the menu (F11, or R1 + D-pad down)
  and the ride recorder.
- The kickstart, with its switch in the menu: a motorbike or a quad the rider gets on has its engine off until it
  is kicked over, the left stick taken to its top and flicked to its bottom, on the throttle. Against Vice Bike's:
  the kick goes from the top to the bottom only; the engine, kicked over, is kept running for a second and a half
  (the game's own start, asked for by the held throttle, otherwise takes it down once more); getting off a bike
  that wasn't started no longer starts it; a rider on the keyboard, the controller untouched as he gets on, has
  the game's own start; and the first time ever that a rider sits on the throttle without kicking, a note says
  whose kickstart it is and that the menu switches it off.
- The kick's display is the one the kickstart first had, with a straight lever: the word KICK, beside it a row of
  dots from top to bottom with the lever on it (a bright dot, up and down with the left stick), and under them
  LEFT STICK UP, THEN DOWN; AGAIN after a kick that didn't start it, HARDER in red after a slow stroke, and
  STARTED, all of it green, as the engine fires. (Vice Bike's last one was a ring marked L3 with an arrow, no
  words, the lever on an arc.)
- Gone: air control and air tricks, the trick and combo score and the landing helps. In the air the bike is the
  game's.
- As the mod comes, the wheelie is the balance wheelie the mod carries (Vice Bike came with the guide). The menu's
  switch, or `wheelie_guide = true`, gives the guide.
- New: when a wheelie is over, its length stands for a moment under where the dial was, with the longest so far or
  NEW BEST. One that loops out shows LOOPED OUT and doesn't count. The longest wheelie and the longest stoppie are
  kept between sessions. `readout = false`, or the menu, turns it off.
- New: with no controller the mod rides as the guide, since the balance wheelie needs a stick and triggers.
- The ride recorder is off as the mod comes and is no longer in the menu: `record = true` in `config.lua` turns
  it on.
- The menu's rows have short names under a heading each, and a line at the menu's foot says what the row under
  the cursor does. WHEELIES: "Balance wheelies" (off: the game's own wheelie with the dial as a guide), "Wheelie
  start assist", "Stoppie start assist", "Difficulty", "Flip over when too far back". BUNNY HOP: "Bunny hop", "Hop
  height". KICKSTART: "Bikes need a kick to start". DISPLAY: "Balance dial", "Wheelie length".
- Nothing of the mod's lies over the game's own screens: the menu shuts when the game is paused (the pause menu,
  the map) and doesn't open over it, and over a pause or a screen faded to black the dial, the hop's bar, the
  kick's display and a wheelie's length aren't drawn.
- Switched off in its menu, the mod says so once in a run, the first time a bike is then got on.
- `ViceWheelie.asi` is the mod's own plugin, with one job: it keeps the hop button (and the open menu's buttons)
  from the game, so R3 doesn't also look behind. It patches no code: it changes one address in the relay that
  ViceHook's own hook on the pad's buttons jumps through, stands in that line with other plugins' filters whichever
  loads first, and steps out of it cleanly when ViceHook reloads its plugins.
- A mod of its own: a new id (`vice-wheelie`), folder, plugin and events. It needs no other mod and tells none
  anything. Installed beside Vice Bike it waits while Vice Bike is switched on, and says once to take Vice Bike
  out. Its settings start fresh.

Vice Bike's own history (0.1.0 to 0.13.0) is in this repository's git history.

-- Vice Bike: starting values. The in-game menu (F11) changes most of these too, and what you change there is kept on
-- top of this file ("Reset to config.lua" in the menu goes back to it). Save this file while the game runs and the
-- mod reloads. Leave a line out to get its default. Speeds are in metres per second (km/h divided by 3.6), heights in
-- metres, angles in degrees.
return {
  mod_on = true,              -- the whole mod: false is the game as it comes (the menu's top switch)

  -- Gears (motorbikes and quads; bicycles keep the game's pedalling). They need ViceShift.asi, Vice Shift's plugin,
  -- in the mods folder: it is what holds each gear's limiter. Without it the gears are off and the rest works.
  gears_on = true,
  gears = 6,                  -- motorbikes (2 to 8)
  quad_gears = 5,             -- quads (2 to 8)
  top_speed = 61.0,           -- top gear's top speed, the same on every bike (61 m/s = 220 km/h)
  spacing = 0.72,             -- gear spread: lower = shorter, punchier low gears (0.4 to 1.2)
  shift_time = 0.06,          -- seconds without drive on each shift up (a bike's quickshifter is quick; 0 to 0.4)
  protect_downshift = true,   -- refuse a downshift that would over-rev (the gear flashes red)
  low_gear_pull = 1.35,       -- extra pull of a short gear over the game's automatic (1 = none, up to 2.5): it is
                              -- what lifts the front on the throttle in first and second
  clutch = true,              -- the clutch on L1: hold it to rev with no drive, let it out with the revs up and the
                              -- front comes up (a clutch-up wheelie) with a kick of power
  clutch_kick = 1.4,          -- how hard that kick is (0 = none, up to 3)
  limiter_buzz = true,        -- the pad rumbles on the limiter
  units = "kmh",              -- "kmh" or "mph"

  -- Wheelies and stoppies: once the front is up, a balance meter shows (as in a skating game's manual). Keep the
  -- needle in the middle with the left stick (back = more wheelie, forward = less), the throttle (more = further back)
  -- and the brake (brings it down). The longer you hold it the livelier the needle gets.
  wheelie_guide = true,       -- true: the wheelie and the stoppie are the game's own and the mod pushes nothing; the
                              -- dial shows the bike's real angle and, in green, where the wheelie is at its best
                              -- (as high as the nose goes while the engine still drives the bike). false: the
                              -- wheelie the mod carries itself, with the needle to keep on the green spot, and
                              -- the settings below ("draft one")
  wheelie_assist = true,      -- throttle and the stick pulled back (in first or second on a motorbike) bring the
                              -- front up by themselves
  stoppie_assist = true,      -- a hard brake with the stick pushed forward lifts the back wheel (a stoppie)
  balance_point = 32,         -- the angle at the middle of a motorbike's balance meter (degrees nose up). The meter
                              -- runs from a low wheelie to a steep one about it (14 to 50 degrees), and where on
                              -- it the bike rides is the green spot's doing: low when slow, higher when fast.
                              -- (Not steeper: in the game a bike with its nose over 35 degrees has half its
                              -- drive, over 45 next to none, so a steep wheelie only loses speed.)
  balance_point_bicycle = 32,
  balance_point_quad = 30,
  wheelie_difficulty = 5,     -- how hard a wheelie is to keep, 1 to 10 (the menu's slider). 1: it holds itself on the
                              -- throttle. 5: the mod forgives a little. 10: all yours, and the needle is lively.
                              -- (Under it are balance_assist, 0 to 100 % of the balancing done for you, and
                              -- balance_difficulty, 0.3 to 2.5, how lively the needle is: write either here to
                              -- set it yourself. The menu's slider, once moved, sets both again.)
  loop_out = true,            -- the needle off the back end loops the bike out over its back wheel (a bail).
                              -- false: it only drops the front back down
  soft_set_down = true,       -- the front comes back down gently when a wheelie ends, not slapped down

  -- Bunny hop: flick the left stick back and at once forward, or hold the hop button to preload and let go to pop
  -- (a longer preload hops higher). Works from a wheelie too,
  -- and just after leaving a ramp's lip, for a higher jump.
  hop = true,                 -- false: no bunny hop, and its button is the game's again
  hop_flick = false,          -- true: a flick of the left stick hops too (a quick pull back and at once a push
                              -- forward; the quicker the flick, the higher). false: only the button below hops
  pad_hop = "rs",             -- R3, the right stick pressed in (Cross is the brake). The game doesn't get this
                              -- button on a bike while the hop is on
  pad_hop_bicycle = "rs",     -- and on bicycles
  key_hop = "",               -- a keyboard key too, e.g. "X"
  hop_height = 1.1,           -- the highest hop on a motorbike (metres, 0.2 to 2.5)
  hop_height_bicycle = 1.0,
  hop_height_quad = 0.7,

  -- In the air: the left stick flips (back = backflip, forward = frontflip) and spins (left / right); with R1 held,
  -- left / right rolls instead (a barrel roll). Let go of the stick and the bike stops turning.
  air_control = true,
  pad_roll = "rb",            -- the button that turns left / right into a roll in the air
  flip_speed = 330,           -- degrees a second at the full stick
  spin_speed = 400,
  roll_speed = 360,
  air_assist = true,          -- with the stick let go just before landing, the bike lines itself up with the way it
                              -- is going, wheels down
  landing_assist = true,      -- a clean landing is held steady for a moment, so the bike doesn't tip or wobble off
  stay_on = true,             -- the rider isn't thrown off by a hard landing from a trick (a bad one still bails)
  quad_flips = true,          -- quads flip and roll too (false: they only spin)
  trick_slowmo = false,       -- slow motion while you do a trick in the air (off by default)

  -- Tricks and the combo score
  score = true,               -- the trick names and the combo score at the bottom of the screen
  hud = true,                 -- the gear panel and the balance meter
  meter_x = 0.61,             -- where the balance meter's little dial sits: its middle, 0 to 1 across the screen
  meter_y = 0.58,             -- and down it (just right of the bike, so the eyes stay on the wheelie)
  meter_back = false,         -- true puts a dark disc behind the dial (easier to read over bright ground)
  hud_scale = 1.0,

  -- Buttons and keys (pad: a b x y lb rb ls rs up down left right; "" for none)
  pad_up = "b",               -- shift up: Circle (Xbox B), as in Vice Shift
  pad_down = "x",             -- shift down: Square (Xbox X). On a bicycle, Square is the hop
  pad_clutch = "lb",          -- L1
  pad_menu = "rb+down",       -- held together for half a second: the menu (R1 + D-pad down). Vice Shift's are F12
                              -- and L3 + R3: none of these is shared
  key_up = "PAGEUP",
  key_down = "PAGEDOWN",
  key_clutch = "",
  key_menu = "F11",
  invert_stick = false,       -- true if pulling the stick back pushes the front down instead (a pad read the other
                              -- way up)
  skip_models = {             -- these are left alone, by their spawn-list name (ViceHook.log names each bike)
    -- "faggio",
  },
  quad_models = {             -- quads the mod doesn't know by name ride as motorbikes: name them here for a quad's
    -- "newquad",              -- balance point, hop and gears
  },
  bike_models = {             -- motorbikes the mod doesn't know by name are found by the way they lean into turns
    -- "newbike",              -- (a few corners); name one here to have it from the first metre
  },
  kickstart = true,           -- getting on a motorbike or a quad its engine is off: the throttle brings up a dial,
                              -- and the left stick up then down in one quick stroke kicks it over (one to four
                              -- kicks, by the bike's condition; one on a bike that was running a moment ago). A
                              -- bike left running (the exit button twice, or thrown off it) needs no kick
  kick_stick = "left",        -- "right": the kick on the right stick (it moves the camera too)
  pad_exit = "y",             -- the button that gets off the bike (Triangle): pressed twice the game leaves the
                              -- engine running, and the mod then asks for no kick when you get back on
  record = true,              -- each wheelie, hop and jump goes to bikelog-<model>.csv beside this file (the newest
                              -- thousand rows, saved at most once a minute): what the bike did and what the mod pushed
  debug = false,              -- writes what the mod sees and asks for, each tenth of a second, to ViceHook.log
}

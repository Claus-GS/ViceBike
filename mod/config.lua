-- Vice Wheelie: starting values. The in-game menu (F11, or R1 + D-pad down) changes most of these too, and what you
-- change there is kept on top of this file ("Reset all settings" in the menu goes back to it). Save this file while
-- the game runs and the mod reloads. Leave a line out to get its default. Heights are in metres, angles in degrees.
return {
  mod_on = true,              -- the whole mod: false is the game as it comes (the menu's top switch)

  -- Wheelies and stoppies. Throttle with the left stick pulled back brings the front up, and a small round dial
  -- shows beside the bike. Keep its needle on the green spot: the throttle lifts the nose, the brake brings it down
  -- (the save when it is going over), and the stick trims it (back = up, forward = down). The spot goes up the dial
  -- with the speed, and the needle gets livelier the longer the wheelie lasts. A stoppie is the same the other way
  -- round: the brake with the stick pushed forward.
  wheelie_guide = false,      -- (the menu's "Balance wheelies", the other way round)
                              -- true: the wheelie and the stoppie are the game's own and the mod pushes nothing; the
                              -- dial shows the bike's real angle and, in green, where the wheelie is at its best
                              -- (as high as the nose goes while the engine still drives the bike). false: the
                              -- balance wheelie the mod carries, with the settings below. (On the keyboard with
                              -- true, the lean keys below do nothing.)
  wheelie_assist = true,      -- full throttle and the stick pulled back bring the front up by themselves (the
                              -- menu's "Wheelie start assist"). false: you get it up, the dial takes it from there
  stoppie_assist = true,      -- a hard brake with the stick pushed forward lifts the back wheel ("Stoppie start
                              -- assist")
  wheelie_difficulty = 5,     -- how hard a wheelie is to keep, 1 to 10 (the menu's slider). 1: it holds itself on the
                              -- throttle. 5: the mod forgives a little. 10: all yours, and the needle is lively.
                              -- (Under it are balance_assist, 0 to 100 % of the balancing done for you, and
                              -- balance_difficulty, 0.3 to 2.5, how lively the needle is: write either here to
                              -- set it yourself. The menu's slider, once moved, sets both again.)
  balance_point = 32,         -- the angle at the middle of a motorbike's dial (degrees nose up). The dial runs
                              -- from a low wheelie to a steep one about it (14 to 50 degrees), and where on it the
                              -- bike rides is the green spot's doing: low when slow, higher when fast. (Not
                              -- steeper: in the game a bike with its nose over 35 degrees has half its drive,
                              -- over 45 next to none, so a steep wheelie only loses speed.)
  balance_point_bicycle = 32,
  balance_point_quad = 30,
  loop_out = true,            -- the needle off the back end loops the bike out over its back wheel ("Flip over
                              -- when too far back"). false: it only drops the front back down
  soft_set_down = true,       -- the front comes back down gently when a wheelie ends, not slapped down

  -- Bunny hop: flick the left stick from its bottom straight to its top. Just after leaving a ramp's lip too, for a
  -- higher jump. Not in a wheelie or a stoppie, nor on the brake: the stick has other work there.
  hop = true,                 -- false: no bunny hop
  hop_flick = true,           -- false: not on the stick, only on a button or a key set below
  pad_hop = "",               -- a button too, if you want one, e.g. "rs" for R3: hold it to preload and let go to pop
                              -- (a longer preload hops higher), from a wheelie as well. On a bike ViceWheelie.asi
                              -- then keeps it from the game (without it R3 also looks behind)
  pad_hop_bicycle = "",       -- and on bicycles
  key_hop = "B",              -- the keyboard's hop: held and let go the same way. "" for none
  hop_height = 1.1,           -- the highest hop on a motorbike (metres, 0.2 to 2.5)
  hop_height_bicycle = 1.0,
  hop_height_quad = 0.7,

  -- Kickstart: a motorbike or a quad you get on has its engine off. Hold the throttle and the kick's display comes
  -- up where the balance dial sits (KICK, and the lever beside it): take the left stick to the top, then flick it
  -- to the bottom in one quick stroke. A bike you have been on starts with one kick; a new one takes one to three.
  -- On the keyboard the two lean keys are the lever: forward, then back, within half a second.
  -- The brake walks the bike backwards meanwhile, its engine still off.
  kickstart = true,           -- false: every bike starts by itself, as the game has it (the menu's "Bikes need a
                              -- kick to start")

  -- What is shown
  hud = true,                 -- the balance dial ("Balance dial")
  readout = true,             -- when a wheelie is over, its length and the longest so far, under where the dial was
                              -- ("Wheelie length")
  meter_x = 0.61,             -- where the dial sits: its middle, 0 to 1 across the screen
  meter_y = 0.58,             -- and down it (just right of the bike, so the eyes stay on the wheelie)
  meter_back = false,         -- true puts a dark disc behind the dial (easier to read over bright ground)
  hud_scale = 1.0,

  -- Buttons and keys (pad: a b x y lb rb ls rs up down left right; "" for none)
  pad_menu = "rb+down",       -- held together for half a second: the menu (R1 + D-pad down)
  key_menu = "F11",

  -- Riding on the keyboard: two keys lean the rider, as the stick does. Throttle + back brings the front up, brake +
  -- forward the back; then hold the throttle (a stoppie: the brake) and keep the needle on the green with these two.
  -- Several keys: "Z, NUMPAD5". Pick keys the game doesn't use. Either one "": no balance wheelie on the keyboard,
  -- only the game's own with the dial as a guide.
  key_lean_back = "Z",
  key_lean_forward = "T",

  invert_stick = false,       -- true if pulling the stick back pushes the front down instead (a pad read the other
                              -- way up)

  -- Which vehicles
  skip_models = {             -- these are left alone, by their spawn-list name (ViceHook.log names each bike)
    -- "faggio",
  },
  quad_models = {             -- quads the mod doesn't know by name ride as motorbikes: name them here for a quad's
    -- "newquad",              -- dial and hop
  },
  bike_models = {             -- motorbikes the mod doesn't know by name are found by the way they lean into turns
    -- "newbike",              -- (a few corners); name one here to have it from the first metre
  },

  record = false,             -- true: each wheelie and hop goes to bikelog-<model>.csv beside this file (the newest
                              -- thousand rows, saved at most once a minute): what the bike did and what the mod
                              -- pushed. For tuning, and for a report when something rides wrong. Only here, not
                              -- in the menu
  debug = false,              -- writes what the mod sees and asks for, each tenth of a second, to ViceHook.log
}

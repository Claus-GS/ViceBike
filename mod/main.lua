-- Vice Bike: wheelies, stoppies, bunny hops, air tricks and a kickstart for motorbikes, quads and bicycles in GTA VI
-- story mode. https://github.com/Claus-GS/ViceBike (MIT licence)
--
-- A ViceHook Lua mod (it runs under ViceLua or ViceMenu), with a native plugin of its own, ViceBike.asi, which keeps
-- the mod's buttons (the hop, and the menu's while it is open) from the game. Everything works without it; then
-- those buttons also do their usual job. It has no gears (taken out in 0.9.0). It needs nothing of Vice Shift's
-- (since 0.8.0; up to 0.7.4 it used ViceShift.asi): with Vice Shift installed too, the two only say to each other
-- which vehicles are whose ("vicebike:alive").
--
-- What it does:
--   * Wheelies and stoppies with a balance meter, as in a skating game's manual. Once the front is up the mod holds
--     the bike at the angle the needle says; keep the needle in the middle with the left stick, the throttle and the
--     brake. It gets livelier the longer you hold it. Off the back end the bike loops out; off the front end the
--     front comes down.
--   * A bunny hop on a button: hold to preload, let go to pop. From a wheelie too, and at a ramp's lip for more air.
--   * Air tricks: the left stick flips and spins the bike in the air, R1 + left / right rolls it. The mod counts the
--     turns (backflip, 360, barrel roll ...) and judges the landing.
--   * A trick combo score: each trick adds points and raises the multiplier, a wheelie between jumps keeps the combo
--     going (a manual), and a bail loses it.
--
-- How it moves the bike. GTA VI has no natives for a bike's wheelie or its rider's lean that a script can set, and
-- setting an entity's speed fights the physics. What works is an impulse (APPLY_FORCE_TO_ENTITY, kind 1, scaled by the
-- vehicle's mass): two equal and opposite pushes at either end of the bike turn it without moving it. The mod measures
-- how fast the bike turns about each of its axes from where its nose and its top point frame by frame, and pushes it
-- towards the turning speed it wants; how much turn a push gives is learnt in the air, where nothing else turns the
-- bike, so it fits every bike and whatever the game makes of the numbers. A hop is one push straight up.

local VERSION = "0.13.0"
local TAG = "Vice Bike"
local MENU = "Vice Bike " .. VERSION
local PLUGIN_PROTOCOL = 2   -- what ViceBike.asi says in "vicebike:plugin"

-- ---- settings ----------------------------------------------------------------------------------------------------

local DEFAULTS = {
  mod_on = true,
  wheelie_assist = true, stoppie_assist = true, balance_point = 32, balance_point_bicycle = 32,
  balance_point_quad = 30, wheelie_difficulty = 5, balance_difficulty = 1.0, balance_assist = 30, loop_out = true,
  soft_set_down = true,
  hop = true, hop_flick = false, pad_hop = "rs", pad_hop_bicycle = "rs", key_hop = "", hop_height = 1.1,
  hop_height_bicycle = 1.0,
  hop_height_quad = 0.7,
  air_control = true, pad_roll = "rb", flip_speed = 330, spin_speed = 400, roll_speed = 360, air_assist = true,
  landing_assist = true, stay_on = true, ride_backwards = true, quad_flips = true, trick_slowmo = false,
  score = true, hud = true, hud_scale = 1.0, meter_x = 0.61, meter_y = 0.58, meter_back = false,
  pad_menu = "rb+down", key_menu = "F11", invert_stick = false,
  skip_models = {}, quad_models = {}, bike_models = {}, debug = false, record = true, kickstart = true,
  kick_stick = "left", wheelie_guide = true,
}
local RANGES = {
  balance_point = {26, 60}, balance_point_bicycle = {26, 60},
  balance_point_quad = {26, 55}, wheelie_difficulty = {1, 10}, balance_difficulty = {0.3, 2.5},
  balance_assist = {0, 100},
  hop_height = {0.2, 2.5},
  hop_height_bicycle = {0.2, 2.5}, hop_height_quad = {0.2, 2.5}, flip_speed = {90, 720}, spin_speed = {90, 900},
  roll_speed = {90, 720}, hud_scale = {0.5, 2}, meter_x = {0.05, 0.95}, meter_y = {0.05, 0.95},
}
local CHOICES = {}
-- what the menu changes (kept in store.json's "menu")
local MENU_KEYS = {
  mod_on = true,
  wheelie_assist = true, stoppie_assist = true, wheelie_difficulty = true, loop_out = true, soft_set_down = true,
  hop = true, hop_height = true,
  hop_height_bicycle = true, hop_height_quad = true, air_control = true, flip_speed = true, spin_speed = true,
  roll_speed = true, air_assist = true, landing_assist = true, stay_on = true, quad_flips = true,
  ride_backwards = true,
  trick_slowmo = true, score = true, hud = true, record = true, kickstart = true, wheelie_guide = true,
}

-- SDL_GamepadButton numbers (what ViceBike.asi's "hide" bits are), the buttons vh.pad() reads, and their names
local SDL_BUTTON = {a = 0, b = 1, x = 2, y = 3, back = 4, start = 6, ls = 7, rs = 8, lb = 9, rb = 10, up = 11,
  down = 12, left = 13, right = 14}
local PAD_READ = {a = true, b = true, x = true, y = true, lb = true, rb = true, ls = true, rs = true, up = true,
  down = true, left = true, right = true}
local PAD_NAME = {a = "Cross", b = "Circle", x = "Square", y = "Triangle", lb = "L1", rb = "R1", up = "D-pad up",
  down = "D-pad down", left = "D-pad left", right = "D-pad right", ls = "L3", rs = "R3"}

local function clamp(x, a, b) if x < a then return a elseif x > b then return b end return x end

-- The one difficulty the menu has for a wheelie, 1 (holds itself on the throttle) to 10 (all the rider's): the two
-- things under it, how much of the balancing the mod does (%) and how lively the needle is. (Up to 0.4.1 the menu
-- had the two as sliders of their own, one easier upwards and one harder upwards.)
local LEVELS = {{100, 0.3}, {70, 0.3}, {45, 0.3}, {35, 0.6}, {30, 1.0}, {20, 1.2}, {10, 1.5}, {5, 1.8}, {0, 2.1},
  {0, 2.5}}
local LEVEL_NAME = {"holds itself on the throttle", "very easy", "easy", "fairly easy", "normal", "tricky", "hard",
  "very hard", "expert", "all yours, and lively"}
local function nearestLevel(assist, difficulty)
  local best, bestD = 5, math.huge
  for i, l in ipairs(LEVELS) do
    local d = ((assist - l[1]) / 100) ^ 2 + ((difficulty - l[2]) / 2.2) ^ 2
    if d < bestD - 1e-9 then best, bestD = i, d end
  end
  return best
end
local function applyLevel(cfg)
  local l = LEVELS[cfg.wheelie_difficulty]
  cfg.balance_assist, cfg.balance_difficulty = l[1], l[2]
end

local function accept(cfg, k, v, from)
  local d = DEFAULTS[k]
  if d == nil then
    vh.log(TAG .. ": " .. from .. ": unknown setting " .. tostring(k) .. " (ignored)")
  elseif type(v) ~= type(d) then
    vh.log(TAG .. ": " .. from .. ": " .. k .. " should be a " .. type(d) .. " (ignored)")
  elseif v ~= v then
    vh.log(TAG .. ": " .. from .. ": " .. k .. " is not a number (ignored)")
  elseif CHOICES[k] and not CHOICES[k][v] then
    vh.log(TAG .. ": " .. from .. ": " .. k .. " can't be \"" .. tostring(v) .. "\" (ignored)")
  else
    local r = RANGES[k]
    if r then v = math.max(r[1], math.min(r[2], v)) end
    cfg[k] = v
  end
end

local function loadConfig()
  local cfg, given = {}, {}
  for k, v in pairs(DEFAULTS) do cfg[k] = v end
  local text = vh.read_file("config.lua")
  if text then
    local chunk, err = load(text, "=config.lua", "t", {math = math})
    local good, t = false, err
    if chunk then good, t = pcall(chunk) end
    if good and type(t) == "table" then
      for k, v in pairs(t) do
        accept(cfg, k, v, "config.lua")
        given[k] = true
      end
    else
      vh.notify(TAG .. ": config.lua has a mistake, using the defaults")
      vh.log(TAG .. ": config.lua: " .. tostring(t))
    end
  end
  local menu = vh.store.get("menu", {})
  if type(menu) == "table" then
    for k, v in pairs(menu) do if MENU_KEYS[k] then accept(cfg, k, v, "menu") end end
    -- the two sliders the menu had up to 0.4.1: the difficulty that rides nearest to them takes their place
    if menu.wheelie_difficulty == nil and (type(menu.balance_assist) == "number" or
        type(menu.balance_difficulty) == "number") then
      local a = type(menu.balance_assist) == "number" and menu.balance_assist or cfg.balance_assist
      local d = type(menu.balance_difficulty) == "number" and menu.balance_difficulty or cfg.balance_difficulty
      cfg.wheelie_difficulty = nearestLevel(clamp(a, 0, 100), clamp(d, 0.3, 2.5))
      vh.log(string.format("%s: the menu's wheelie assist %g %% and balance difficulty %g are now wheelie " ..
        "difficulty %d of 10", TAG, a, d, cfg.wheelie_difficulty))
      menu.wheelie_difficulty, menu.balance_assist, menu.balance_difficulty = cfg.wheelie_difficulty, nil, nil
      vh.store.set("menu", menu)
    end
    given.menu_level = menu.wheelie_difficulty ~= nil
  end
  cfg.wheelie_difficulty = math.floor(clamp(cfg.wheelie_difficulty, 1, 10) + 0.5)
  if given.menu_level or not (given.balance_assist or given.balance_difficulty) then
    applyLevel(cfg)
  else
    -- config.lua sets the two itself: they ride as written (until the menu's slider is moved), the missing one
    -- from the difficulty, and the menu shows the difficulty nearest to them
    local l = LEVELS[cfg.wheelie_difficulty]
    if not given.balance_assist then cfg.balance_assist = l[1] end
    if not given.balance_difficulty then cfg.balance_difficulty = l[2] end
    cfg.wheelie_difficulty = nearestLevel(cfg.balance_assist, cfg.balance_difficulty)
  end
  for _, k in ipairs({"pad_hop", "pad_hop_bicycle", "pad_roll"}) do
    if cfg[k] ~= "" and not PAD_READ[cfg[k]] then
      vh.log(TAG .. ": " .. k .. " \"" .. cfg[k] .. "\" isn't a pad button name (a, b, x, y, lb, rb, ls, rs, up, ...)")
      cfg[k] = DEFAULTS[k]
    end
  end
  local combo = {}
  for b in cfg.pad_menu:gmatch("[^+%s]+") do combo[#combo + 1] = PAD_READ[b] and b or false end
  local good = #combo >= 2
  for _, b in ipairs(combo) do good = good and b ~= false end
  if cfg.pad_menu ~= "" and not good then
    vh.log(TAG .. ": pad_menu \"" .. cfg.pad_menu .. "\" isn't two or more pad buttons with + between them: " ..
      "R1 + D-pad down")
    cfg.pad_menu, combo = DEFAULTS.pad_menu, {"rb", "down"}
  end
  cfg.menu_combo = cfg.pad_menu ~= "" and combo or nil
  return cfg
end

local cfg = loadConfig()

-- ---- vehicles ------------------------------------------------------------------------------------------------------

local function set(list)
  local s = {}
  for _, n in ipairs(list) do if type(n) == "string" then s[n] = true end end
  return s
end
-- From ViceHook's spawn lists (GTA VI 1.0.2.1), as Vice Shift has them.
local BICYCLES = set({"aphid", "bmx", "cruiser", "crusher", "eboost", "erode", "lombike", "nimbe", "scorcher",
  "tribike"})
local NOT_BIKES = set({"mobilityscooter", "wheelchair"})
-- Motorbikes by name: the game's own word (IS_PED_ON_ANY_BIKE) was "no" for a Manchez and a Sanchez in a ride's log.
-- A motorbike that isn't here is found by the way it rides (lookAgain) and kept in store.json ("bikes2": up to
-- 0.5.0 it was "bikes", and a car driven over slopes got in there, an Elegy, so that list is dropped).
local MOTORBIKES = set({"akuma", "avarus", "bagger", "bati", "bati2", "bf400", "carbonrs", "chimera", "cliffhanger",
  "daemon", "daemon2", "defiler", "diablous", "diablous2", "double", "enduro", "esskey", "faggio", "faggio2",
  "faggio3", "fcr", "fcr2", "gargoyle", "hakuchou", "hakuchou2", "hexer", "innovation", "lectro", "manchez",
  "manchez2", "manchez3", "nemesis", "nightblade", "pcj", "powersurge", "ratbike", "reever", "rrocket", "ruffian",
  "sanchez", "sanchez2", "sanctus", "shinobi", "shotaro", "sovereign", "stryder", "thrust", "vader", "vindicator",
  "vortex", "wolfsbane", "zombiea", "zombieb"})
for _, n in ipairs(type(cfg.bike_models) == "table" and cfg.bike_models or {}) do
  if type(n) == "string" then MOTORBIKES[n:lower()] = true end
end
local QUADS = set({"blast", "blazer", "blazer2", "blazer3", "blazer4", "blazer5", "verus"})
for _, n in ipairs(type(cfg.quad_models) == "table" and cfg.quad_models or {}) do
  if type(n) == "string" then QUADS[n:lower()] = true end
end
local SKIP = set(type(cfg.skip_models) == "table" and cfg.skip_models or {})

-- What each kind of bike is like. arm: how far ahead of and behind its middle a turning push is made (metres).
local KIND = {
  motorbike = {name = "motorbike", arm = 0.75, side = 0.35, hopKey = "hop_height", bpKey = "balance_point",
    flips = true, wheelieRate = 10, stoppieRate = 20},
  bicycle = {name = "bicycle", arm = 0.55, side = 0.25, hopKey = "hop_height_bicycle", bpKey = "balance_point_bicycle",
    flips = true, wheelieRate = 12, stoppieRate = 24},
  quad = {name = "quad", arm = 0.85, side = 0.55, hopKey = "hop_height_quad", bpKey = "balance_point_quad",
    flips = true, wheelieRate = 8, stoppieRate = 16},
}

-- ---- natives -------------------------------------------------------------------------------------------------------

-- A native that may be missing on this game build or runner: three failures in a row stop it for this run (logged
-- once), never the mod.
local failures, broken = {}, {}
local function try(name, ...)
  if broken[name] then return nil end
  local good, r = pcall(vh.native, name, ...)
  if good then failures[name] = nil return r end
  local n = (failures[name] or 0) + 1
  failures[name] = n
  if n == 1 then vh.log(TAG .. ": " .. name .. " failed: " .. tostring(r)) end
  if n >= 3 then
    broken[name] = true
    vh.log(TAG .. ": " .. name .. " is not used again this run")
  end
  return nil
end
local function call(name, ...) return pcall(vh.native, name, ...) end

local INPUT_ACCELERATE = vh.joaat("INPUT_VEH_ACCELERATE")
local INPUT_BRAKE = vh.joaat("INPUT_VEH_BRAKE")

local HAS = {
  draw = vh.has("draw.rect"), pad = vh.has("pad"), screen = vh.has("screen"), ui = vh.has("ui.window"),
  game_time = vh.has("game_time"), claim = vh.has("input_claim"),
  gradient = vh.has("draw.gradient"), layers = vh.has("layer_begin"), tint = vh.has("ui.push_color"),
  styled = vh.has("text_style") and vh.has("draw.text_styled"),
}

-- ---- maths ---------------------------------------------------------------------------------------------------------

local function wrap(a) return (a + math.pi) % (2 * math.pi) - math.pi end
local function sub(a, b) return {x = a.x - b.x, y = a.y - b.y, z = (a.z or 0) - (b.z or 0)} end
local function dot(a, b) return a.x * b.x + a.y * b.y + a.z * b.z end
local function cross(a, b) return {x = a.y * b.z - a.z * b.y, y = a.z * b.x - a.x * b.z, z = a.x * b.y - a.y * b.x} end
local function norm(a)
  local l = math.sqrt(dot(a, a))
  if l < 1e-6 then return nil end
  return {x = a.x / l, y = a.y / l, z = a.z / l}
end
local RAD = math.pi / 180
local G = 9.81

-- ---- state ---------------------------------------------------------------------------------------------------------

local S = {
  car = nil, ready = false, skip = false, kind = nil, name = nil, me = nil,
  -- motion: where the bike is and how it is turned (its right, forward and up axes in the world), and how fast it
  -- turns about each of its own axes (rad/s): pitch (nose up +), yaw (nose left +), roll (right side down +)
  pos = nil, F = nil, R = nil, U = nil, pitch = 0, roll = 0, w = {p = 0, y = 0, r = 0},
  speed = 0, vx = 0, vy = 0, vz = 0, inAir = false, onAll = true, airSince = nil, groundSince = 0,
  -- the turning pushes: rad/s of turn for each m/s of push at the arm, learnt in the air
  gain = {p = 3.0, y = 3.0, r = 3.0}, sign = {p = 1, y = 1, r = 1}, neg = {}, learnt = false, pushed = nil,
  lastPush = nil, noRot = false, rotStrikes = 0, rotStrikeAt = nil, pc = nil, pcUsed = false, hag = nil,
  restHag = nil, quietUntil = 0, whEndAt = nil,
  hopGain = 1.0,
  -- the event bus: ViceBike.asi, and "vicebike:alive" for Vice Shift (it leaves bikes alone while it hears it)
  plugin = nil, hooked = false, sentCap = -1, sentHide = -1, sentAt = 0, sending = false,
  aliveAt = -10000, helloAt = 0, hellos = 0,
  -- buttons: last frame's, for presses and releases
  btn = {}, keyHop = false, keyHopWas = false,
  -- the wheelie (or stoppie) and its balance meter, the hop, the air
  wh = nil, setDown = nil, lift = nil, hop = nil, hopPush = nil, air = nil, landing = nil, knock = false,
  slowmo = false, lastHopAt = -10000,
  -- the combo
  combo = nil, shown = nil, best = 0,
  -- the pause, the menu
  paused = false, gameTime = nil, gameTimeAt = 0, gameTimeMoves = 0, menuOpen = false, viceMenu = false,
  failed = false, lastNow = nil, frames = 0, dbgAt = 0,
}
local stored = vh.store.get("best", 0)
S.best = type(stored) == "number" and stored or 0
-- (the motorbikes found by their lean up to 0.5.0: a car driven over slopes got in there, so that list goes)
if vh.store.get("bikes", false) then
  vh.store.delete("bikes")
  vh.log(TAG .. ": the list of motorbikes found by their lean is started again (a car was in it)")
end

-- ---- the plugin's messages -----------------------------------------------------------------------------------------

local function sendState(now, cap, hide, force)
  cap = cap or 0
  if force or math.abs(cap - S.sentCap) > 0.01 or hide ~= S.sentHide or now - S.sentAt >= 200 then
    vh.emit("vicebike:state", {cap = cap + 0.0, hide = hide})
    S.sentCap, S.sentHide, S.sentAt = cap, hide, now
  end
  S.sending = true
end

local function bit(b) local n = SDL_BUTTON[b or ""] return n and (1 << n) or 0 end

-- the buttons kept from the game on this bike: the hop (and the menu's while it is open)
local function hideMask()
  if not S.ready or S.skip then return 0 end
  local m = 0
  if S.kind == KIND.bicycle then
    if cfg.hop then m = m | bit(cfg.pad_hop_bicycle) end
  else
    if cfg.hop then m = m | bit(cfg.pad_hop) end
  end
  if S.menuOpen then
    for _, b in ipairs({"up", "down", "left", "right", "a", "b", "x", "y"}) do m = m | bit(b) end
  end
  return m
end

local function knockOff(me, never)
  if never == S.knock then return end
  S.knock = never
  if me then try("PED::SET_PED_CAN_BE_KNOCKED_OFF_VEHICLE", me, never and 1 or 0) end
end

local function slowmo(on)
  if on == S.slowmo then return end
  S.slowmo = on
  try("MISC::SET_TIME_SCALE", on and 0.6 or 1.0)
end

-- Gives the bike and the buttons back to the game.
local function release(_, now)
  if S.knock then
    local good = pcall(knockOff, S.me, false)
    if not good then S.knock = false end
  end
  if S.slowmo then pcall(slowmo, false) end
  if S.sending then
    local hide = S.menuOpen and not S.paused and hideMask() or 0
    if S.sentCap ~= 0 or S.sentHide ~= hide then sendState(now or vh.ticks(), 0, hide, true) end
    S.sending = hide ~= 0
  end
end

-- ---- reading the bike ----------------------------------------------------------------------------------------------

local AHEAD, ABOVE = {x = 0.0, y = 1.0, z = 0.0}, {x = 0.0, y = 0.0, z = 1.0}

-- Where the bike is and how it is turned: its forward, up and right axes in the world, from the game's own reading of
-- two points of the bike. Nil if the game didn't say.
local function orient(car)
  local p = try("ENTITY::GET_ENTITY_COORDS", car, true)
  local a = try("ENTITY::GET_OFFSET_FROM_ENTITY_IN_WORLD_COORDS", car, AHEAD)
  local u = try("ENTITY::GET_OFFSET_FROM_ENTITY_IN_WORLD_COORDS", car, ABOVE)
  if type(p) ~= "table" or type(a) ~= "table" or type(u) ~= "table" then return nil end
  local F = norm(sub(a, p))
  local U0 = F and norm(sub(u, p))
  if not U0 then return nil end
  local R = norm(cross(F, U0))
  if not R then return nil end
  local U = cross(R, F)
  return {x = p.x, y = p.y, z = p.z or 0}, F, R, U
end

-- How far the bike turned about its own axes between two readings (radians): for a small turn about the right axis
-- the nose moves up by as much as the top moves back, and so on for the other two.
local function turned(F0, R0, U0, F, R, U)
  return {
    p = math.asin(clamp((dot(F, U0) - dot(U, F0)) / 2, -1, 1)),
    y = math.asin(clamp((dot(R, F0) - dot(F, R0)) / 2, -1, 1)),
    r = math.asin(clamp((dot(U, R0) - dot(R, U0)) / 2, -1, 1)),
  }
end

-- ---- the turning pushes --------------------------------------------------------------------------------------------
-- Two equal and opposite pushes, one at each end of the bike (or each side, for a roll), turn it about its middle
-- without moving it. Each is an impulse in the bike's own axes, scaled by its mass. S.gain[axis] is how much turning
-- speed a push of 1 m/s at the arm gives: about 3 rad/s in the air, and on the ground, where the bike turns about
-- the wheel that stands, about GROUND_GAIN (a quad in the game: 1.2 to 2.5, from a ride's recording). Neither the
-- gains nor which way a push turns the bike are learnt as it goes any more: in the game the bike's own lean, the
-- rider and the ground turn it too, at the same moments as the pushes, and what was "learnt" from that turned the
-- pitch push round and threw the bike over (0.2.0). In the air the mod asks for a turning speed (steer). On the
-- ground it asks for an angle (pitchRamp): a small push each frame that takes the nose to an angle and holds it
-- there, never more than GROUND_MOST in one frame.

local ROT_MOST = 0.45       -- m/s at each end in one frame, in the air
local GROUND_MOST = 0.4     -- and on the ground
local ALPHA_MOST = 22       -- rad/s2: the most turning acceleration asked for on the ground
local GROUND_GAIN = 1.5     -- rad/s for a push of 1 m/s on the ground
local ROLL_MOST = 30 * RAD  -- leaning further than this no pitch push is given: on one wheel it would only twist

local function rotPush(car, up, left, right, most)
  if S.noRot then return end
  most = most or ROT_MOST
  local k = S.kind
  up, left, right = clamp(up or 0, -most, most), clamp(left or 0, -most, most), clamp(right or 0, -most, most)
  local pu, pl, pr = up * S.sign.p, left * S.sign.y, right * S.sign.r
  -- Where a push is made is given along the WORLD's axes, from the bike's middle: so the game takes it, whatever the
  -- flag says (rides' recordings: with "where" in the bike's own axes the pitch push pitched the bike only when it
  -- headed north, rolled it heading east or west, and pitched it the other way heading south). So the bike's nose
  -- and its right side are given as they point in the world. The push itself is in the bike's axes.
  -- (entity, 1 = an impulse, the push, where, bone 0, push in the bike's axes, -, scaled by its mass, no sound,
  -- scaled with slow motion)
  local o = S.prevO
  if not o then return end
  if math.abs(pu) > 1e-4 or math.abs(pl) > 1e-4 then
    local at = {x = o.F.x * k.arm, y = o.F.y * k.arm, z = o.F.z * k.arm}
    try("ENTITY::APPLY_FORCE_TO_ENTITY", car, 1, {x = -pl, y = 0.0, z = pu}, at, 0, true, true, true, false, true)
    try("ENTITY::APPLY_FORCE_TO_ENTITY", car, 1, {x = pl, y = 0.0, z = -pu}, {x = -at.x, y = -at.y, z = -at.z}, 0,
      true, true, true, false, true)
  end
  if math.abs(pr) > 1e-4 then
    local at = {x = o.R.x * k.side, y = o.R.y * k.side, z = o.R.z * k.side}
    try("ENTITY::APPLY_FORCE_TO_ENTITY", car, 1, {x = 0.0, y = 0.0, z = -pr}, at, 0, true, true, true, false, true)
    try("ENTITY::APPLY_FORCE_TO_ENTITY", car, 1, {x = 0.0, y = 0.0, z = pr}, {x = -at.x, y = -at.y, z = -at.z}, 0,
      true, true, true, false, true)
  end
  local was = S.pushed or {p = 0, y = 0, r = 0}
  S.pushed = {p = was.p + up, y = was.y + left, r = was.r + right}
end

-- WANT: the turning speeds wanted (rad/s) about the axes to steer, nil for one to leave alone. QUICK: how quickly to
-- get there (1/s), one number or one for each axis. The push for an axis is what takes the bike that share of the way
-- in this frame. For the air.
local function steer(car, want, dt, quick, most)
  local u = {}
  for _, a in ipairs({"p", "y", "r"}) do
    local t = want[a]
    if t then
      local q = type(quick) == "table" and quick[a] or quick or 12
      local dw = (t - S.w[a]) * math.min(1, dt * q)
      u[a] = dw / S.gain[a]
    end
  end
  if u.p or u.y or u.r then rotPush(car, u.p, u.y, u.r, most) end
end

-- The nose taken to an angle on the ground (GOAL, radians nose up) at RATE (rad/s), and held there. The angle asked
-- for moves towards the goal at that rate and never runs more than PC.LEAD ahead of the bike, so a bike that can't
-- follow is never pushed harder for it. The push is for a turning acceleration: so much for each degree still to go,
-- less for the turning speed there is already, and a share that builds up while the bike hangs short of the angle
-- (what gravity takes: learnt in half a second, and forgotten when the wheelie is over). That holds a bike steady
-- whether the game makes two or three times more or less of a push than the mod thinks.
local PC = {KP = 30, KD = 9, KI = 55, I_MOST = 16, LEAD = 12 * RAD, LEAD_DOWN = 30 * RAD}

local function pitchRamp(car, goal, rate, dt)
  local pc = S.pc
  if not pc then
    pc = {i = 0, target = S.pitch}
    S.pc = pc
  end
  local step = rate * dt
  pc.target = pc.target + clamp(goal - pc.target, -step, step)
  -- (a bike steeper than asked, as when the game's own wheelie runs on up, is brought back harder than one is lifted)
  local lead = math.abs(S.pitch) > math.abs(goal) and PC.LEAD_DOWN or PC.LEAD
  pc.target = clamp(pc.target, S.pitch - lead, S.pitch + lead)
  local e = pc.target - S.pitch
  -- (the share that builds up builds a third as fast while the bike is far over the angle asked for, as when the
  -- game's own wheelie carries it up: it would be wound up by the time the bike is back, and take it on down
  -- through. Back at the angle, some of it is let go.)
  local carried = math.abs(S.pitch) > math.abs(pc.target) and math.abs(e) > 10 * RAD  -- (far over the angle)
  pc.i = clamp(pc.i + PC.KI * (carried and 0.35 or 1) * e * dt, -PC.I_MOST, PC.I_MOST)
  if pc.eWas and pc.eWas * e < 0 then pc.i = pc.i * 0.6 end  -- (back at the angle: some of it is let go)
  pc.eWas = e
  local alpha = clamp(PC.KP * e - PC.KD * S.w.p + pc.i, -ALPHA_MOST, ALPHA_MOST)
  if math.abs(S.roll) > ROLL_MOST then return end
  -- The watch on the pushes: pushed a fair amount for a fifth of a second and the bike rolls hard, or runs fast
  -- away from the angle asked for: the pushes aren't doing what they are for (a game that takes them in some way
  -- the mod doesn't know). They rest for three seconds and the bike is the game's, and the log says so. Nothing is
  -- turned round or learnt from it.
  S.restFor = math.max(0, (S.restFor or 0) - dt)
  if S.restFor > 0 then return end
  local u = clamp(alpha * dt / GROUND_GAIN, -GROUND_MOST, GROUND_MOST)
  local hard = math.abs(pc.last or 0) > 0.1
  local wrong = hard and (math.abs(S.w.r) > 1.5 or (e * S.w.p < 0 and math.abs(S.w.p) > 1.5 and math.abs(e) > 10 * RAD))
  pc.bad = wrong and (pc.bad or 0) + dt or math.max(0, (pc.bad or 0) - dt * 0.5)
  if pc.bad > 0.2 then
    S.restFor, S.pc = 3, nil
    if (S.restSaid or 0) < 20 then
      S.restSaid = (S.restSaid or 0) + 1
      vh.log(string.format("%s: the pushes aren't holding the bike (pitch %.0f, asked %.0f, turning %.1f / roll " ..
        "%.1f rad/s, heading %.0f): resting them for 3 s", TAG, S.pitch / RAD, pc.target / RAD, S.w.p, S.w.r,
        S.prevO and math.atan(S.prevO.F.x, S.prevO.F.y) / RAD or 0))
    end
    return
  end
  pc.last = u
  rotPush(car, u, nil, nil, GROUND_MOST)
  S.pcUsed = true
end

-- Last frame's turning push against how the bike's turning changed since. In the air nothing else turns it, so that
-- is what a push gives: the gain moves a little towards it, and a push that turned the bike the other way five
-- times is taken the other way round from then on. A change far beyond any push, with nothing hit, twice in a
-- second, turns the pushes off until the mod is loaded again (a game that takes them wrongly).
local function pushCheck(car, wWas, now)
  local p = S.pushed
  S.pushed = nil
  S.lastPush = p
  if not p or not wWas then return end
  for _, a in ipairs({"p", "y", "r"}) do
    local u = p[a]
    local dw = S.w[a] - wWas[a]
    if math.abs(dw) > 25 and math.abs(u) > 0 and try("ENTITY::HAS_ENTITY_COLLIDED_WITH_ANYTHING", car) ~= true then
      if S.rotStrikeAt and now - S.rotStrikeAt <= 1000 then
        S.noRot = true
        vh.log(string.format("%s: twice in a second a turning push was followed by a jump of %.0f rad/s in the " ..
          "bike's turning with nothing hit: the turning pushes are off until the mod is loaded again", TAG, dw))
      else
        S.rotStrikeAt = now
      end
    end
  end
end

-- ---- the combo -----------------------------------------------------------------------------------------------------
-- Every trick adds its points to the combo and one to its multiplier. The same trick again in one combo is worth
-- less each time. On the ground, out of a wheelie, the combo waits COMBO_GRACE for the next trick, then banks: points
-- times multiplier. A bail loses it.

local COMBO_GRACE = 1.2
local REPEAT = {1, 0.7, 0.45, 0.25}
local GRADES = {{40000, "LEGENDARY"}, {15000, "INSANE"}, {6000, "SICK"}, {2000, "NICE"}}
local SHOW_MS, LOST_MS = 2600, 1600

local function comboNew() return {pts = 0, mult = 0, list = {}, seen = {}, live = nil, grace = COMBO_GRACE} end

-- NAME: the trick, POINTS: what it is worth the first time in this combo. KEY: what counts as the same trick.
local function addTrick(name, points, key)
  if not cfg.score then return 0 end
  S.combo = S.combo or comboNew()
  local c = S.combo
  key = key or name
  local n = (c.seen[key] or 0) + 1
  c.seen[key] = n
  local pts = math.floor(points * REPEAT[math.min(n, #REPEAT)] + 0.5)
  c.pts, c.mult = c.pts + pts, c.mult + 1
  c.list[#c.list + 1] = name
  c.grace = COMBO_GRACE
  return pts
end

local function comboBank(now)
  local c = S.combo
  S.combo = nil
  if not c or c.mult == 0 then return end
  local total = math.floor(c.pts * c.mult + 0.5)
  local word = ""
  for _, g in ipairs(GRADES) do if total >= g[1] then word = g[2] break end end
  local best = total > S.best
  if best then
    S.best = total
    vh.store.set("best", total)
  end
  S.shown = {kind = "bank", total = total, word = word, best = best, untilAt = now + SHOW_MS}
end

local function comboLose(now, why, anyway)
  local had = anyway or (S.combo and S.combo.mult > 0)
  S.combo = nil
  if had then S.shown = {kind = "lost", word = why or "BAIL", untilAt = now + LOST_MS} end
end

-- ---- the pedals --------------------------------------------------------------------------------------------------

local function pedals(pad)
  local throttle = pad and type(pad.rt) == "number" and pad.rt or 0
  local brake = pad and type(pad.lt) == "number" and pad.lt or 0
  if throttle < 0.05 and try("PAD::IS_CONTROL_PRESSED", 0, INPUT_ACCELERATE) == true then throttle = 1 end
  if brake < 0.05 and try("PAD::IS_CONTROL_PRESSED", 0, INPUT_BRAKE) == true then brake = 1 end
  return throttle, brake
end

-- ---- wheelies, stoppies and the balance meter ----------------------------------------------------------------------
-- The meter's needle B runs from -1 (the front falling back down) through 0 (the balance point) to +1 (over the
-- top). It drifts away from the middle by itself, quicker the further out it is and the longer the wheelie lasts,
-- with a little wobble; the stick (back = up) pushes it, the throttle a little and the brake a lot. For the first
-- second the needle is slow, so the pull on the stick that started the wheelie doesn't throw it over. The mod holds
-- the bike at the angle the needle says: the meter's middle angle plus its span for each whole needle.
-- Off +1 the bike loops out
-- (a bail), off -1 the front comes down and the wheelie ends.

local WH_MIN = 7 * RAD       -- the front this far up (or the back, for a stoppie) with one end on the ground
-- How far the bike's angle moves for a whole needle: the meter is wide, from a low wheelie at its DOWN end to a
-- steep one at OVER (a motorbike: 14 to 50 degrees about the 32 in its middle), and where on it the bike rides is
-- the green spot's doing, not a setting's. (Up to 0.5.3 it was 16 degrees each way about a "wheelie angle" slider.)
local STOPPIE_MID = 0.6      -- a stoppie's meter is about this share of the wheelie's middle angle
local function meterSpan(mid, stoppie)
  if stoppie then return clamp(mid - 11 * RAD, 8 * RAD, 16 * RAD) end
  return clamp(mid - 14 * RAD, 12 * RAD, 25 * RAD)
end
-- the needle a second: at full throttle, with it shut, at the full stick, on the brake
local GAS = 2.0
-- The brake in a wheelie brings the front down by how hard it is pressed (a light press hardly at all) and by how
-- far over the needle is: on the green spot or under it even a full press only eases it down, well over the spot
-- it is the save. (Up to 0.5.5 any press was 2.5 needles a second: "you just hit the brake, it puts you down".)
-- Cross counts as most of a press. A stoppie's throttle lets the back down the same way.
local BRAKE_EASY, BRAKE_SAVE, BRAKE_CURVE, CROSS_BRAKE = 0.9, 2.0, 1.4, 0.7
-- The rider's weight, the stick. Held back it helps a little; pushed forward it pulls the front down, and fast;
-- and a move of it counts at once and then fades (a flick is the quick correction, a stick parked back is not
-- a throttle): a full flick is worth about a third of the needle's way to an end.
local LEAN_BACK, LEAN_DOWN, LEAN_KICK, LEAN_TAU = 0.35, 1.6, 0.75, 0.4
-- The throttle that keeps the needle still on the green spot: what the bike keeps its speed on, and a little
-- over. From a sanchez's rides (0.5.15, throttle on and off, the stick held back): shut, the bike loses 2 m/s2 at
-- any speed; wide open it gains 6 to 7 up to 12 m/s and only 2.3 from there to 16. So its speed holds on a
-- quarter of the throttle when slow and on a half from 12 m/s. The stick held back is worth 0.175 of throttle to
-- the needle (LEAN_BACK / GAS), and nearly everyone holds it back, so the needle stands still on that much more:
-- 0.46 up to 8 m/s, 0.72 from 15. (0.5.2 to 0.5.15 had 0.3 to 0.7 over 6 to 30 m/s: with the stick back the needle
-- stood still on an eighth to a quarter of the throttle, less than the bike keeps its speed on, so a wheelie kept
-- in the green lost speed all the way down to a crawl: "it seems to be slowing down my bike".)
-- The throttle always moves the needle, whatever the difficulty. Wide open lifts it by no less than UP_FULL a
-- second at any speed (0.5.16 and 0.5.17, with the needle still on 0.72 at speed, left the last quarter of the
-- trigger only half a needle a second), and under the spot the needle's running away is never more than a share
-- of that (RUN_MOST, RUN_HARD more at the top difficulty): more gas is more nose, always. (From Claus's rides on
-- 0.5.17 at difficulty 8: the needle under the spot nearly half the time, and a third of the meter under it the
-- running away was more than the full throttle gave: "you can't quite go as fast with the tilt as is needed for
-- the speed", "the correlation between the controls seems more and more far away as the difficulty goes up".)
-- And the spot doesn't run ahead of the bike: it starts within SPOT_NEAR of the needle and moves at SPOT_RATE.
-- A stoppie is the wheelie the other way round, by the same rules: the brake carries it as the throttle carries
-- a wheelie (the needle stands still on ST_HOLD of it: half, a third with the stick held forward), the throttle
-- lets it down as the brake does a wheelie, and its green spot goes with the speed too: high while the bike is
-- fast, and down the meter as it slows (ST_SLOW at ST_V0 m/s and under to ST_FAST at ST_V1 and over), so the
-- back comes down as the bike comes to a stop. (Up to 0.5.18 its spot stood in the middle and it had its own,
-- older numbers: 1.5 needles a second about 0.3 of the brake, any throttle 2.5.)
local WH = {HOLD_SLOW = 0.46, HOLD_FAST = 0.72, UP_FULL = 0.85, RUN_MOST = 0.5, RUN_HARD = 0.25, SPOT_NEAR = 0.15,
  ST_HOLD = 0.5, ST_SLOW = -0.3, ST_FAST = 0.3, ST_V0 = 4, ST_V1 = 20,
  HOLD_TAU = 1.0, HOLD_AFTER = 1.0, HOLD_MIN = 0.3, HOLD_MAX = 0.95, DOWN = 1.44, ST_DOWN = 1.0,
  SPOT_TOP = 0.55, SPOT_VTOP = 40}
WH.LOOK_BEHIND = vh.joaat("INPUT_VEH_LOOK_BEHIND")
local INST0, INST_GROW = 0.5, 0.1  -- the needle's drift away from the middle (1/s), and its growth each second
local ASSIST_PULL = 3.0      -- the wheelie assist's pull to the green spot at 100 % (1/s)
-- The green spot, where the bike balances, isn't in one place: nobody rides a wheelie at one height. It goes with
-- the speed, like a gauge: the faster the wheelie, the further up the meter it is and the higher the nose rides;
-- slow down and it comes back down. (0.5.1 had it the other way round and wandering more than it followed the
-- speed: Claus saw it "only moving up and down".) It wanders a little too, more at a higher difficulty. The needle
-- runs away from the spot, so the rider follows it along the meter and the bike's nose goes with it.
-- (Over SPOT_V1 it goes on up, slower, to WH.SPOT_TOP at WH.SPOT_VTOP: up to 0.7.1 it stood still from 94 km/h,
-- and a fast bike's wheelie, 130 km/h in a ride's recording, had a spot that no longer went with the speed.)
local SPOT_SLOW, SPOT_FAST = -0.4, 0.4    -- where the spot is at SPOT_V0 and under, and at SPOT_V1
local SPOT_V0, SPOT_V1 = 6, 26            -- m/s
local SPOT_ACC = 0.02                     -- and so much further for each m/s2 the bike gains (or back, losing)
local SPOT_MOST = 0.6                     -- never nearer the meter's ends than this
local SPOT_RATE = 0.35                    -- and never faster than this (needles a second; 0.6 up to 0.5.17)
local GREEN_HALF = 0.2                    -- the green is this far each side of the spot (less when it is harder)
-- A mistake costs more the harder the difficulty: the further the needle is from the spot the faster it runs
-- (at the top difficulty three and a half times as fast a whole needle away), the needle gets lively sooner as the
-- wheelie goes on, and the green is narrower. Nothing of it at the easy difficulties (1 to 3).
local RUNAWAY, GROW_MORE, GREEN_LESS = 2.5, 0.5, 0.08
local EASE_IN = 1.0          -- seconds over which the needle comes alive (half that at the top difficulty)
local SET_DOWN_RATE = 130 * RAD  -- the front on its way back down after a wheelie: no hanging about
local LIFT_RATE = 75 * RAD
local STOPPIE_RATE = 65 * RAD
local HOLD_RATE = 120 * RAD  -- how fast the bike follows the needle
local LOOP_RATE = 90 * RAD   -- looping out: the nose goes on up this fast until the bike is past its own balance
local LOOP_PAST = 9 * RAD    -- (this far past the meter's OVER end), then the mod lets go
local LOOP_MS = 700
local BLIP_MS = 250          -- a wheelie lasts through this long off the ground (a bump)
local QUIET_MS = 1500        -- after a loop-out the mod pushes nothing for this long

local function stickY(pad)
  -- (ViceHook's pad.ly is under zero with the stick pulled back: in a ride's recording the game's own wheelie came
  -- up with ly at -1. Up to 0.2.0 the mod read it the other way up, and fought the rider's pull.)
  local ly = pad and type(pad.ly) == "number" and -pad.ly or 0
  if cfg.invert_stick then ly = -ly end
  if math.abs(ly) < 0.15 then return 0 end
  return ly  -- > 0: pulled back
end
local function stickX(pad)
  local lx = pad and type(pad.lx) == "number" and pad.lx or 0
  if math.abs(lx) < 0.2 then return 0 end
  return lx  -- > 0: right
end

local function balancePoint() return cfg[S.kind.bpKey] * RAD end

local function wobble(t, seed)
  return 0.55 * math.sin(t * 1.7 + seed) + 0.3 * math.sin(t * 3.1 + seed * 2.3) + 0.15 * math.sin(t * 5.3 + seed * 0.7)
end

-- 0 at the easy difficulties (1 to 3) to 1 at the top one
local function hardness() return clamp((cfg.balance_difficulty - 0.3) / 2.2, 0, 1) end

local function greenHalf() return GREEN_HALF - GREEN_LESS * hardness() end

-- (with no wheelie given: only where the speed has the spot)
local function spotGoal(wh, stoppie)
  local hard = hardness()
  local bySpeed = stoppie and
    WH.ST_SLOW + (WH.ST_FAST - WH.ST_SLOW) * clamp((S.speed - WH.ST_V0) / (WH.ST_V1 - WH.ST_V0), 0, 1) or
    SPOT_SLOW + (SPOT_FAST - SPOT_SLOW) * clamp((S.speed - SPOT_V0) / (SPOT_V1 - SPOT_V0), 0, 1) +
    (WH.SPOT_TOP - SPOT_FAST) * clamp((S.speed - SPOT_V1) / (WH.SPOT_VTOP - SPOT_V1), 0, 1)
  if not wh then return bySpeed end
  -- (gaining speed takes a wheelie's spot up; a stoppie's goes up with how hard the bike is slowing)
  local acc = SPOT_ACC * clamp(wh.acc or 0, -4, 4) * (stoppie and -1 or 1)
  local wander = (0.03 + 0.09 * hard) *
    (0.6 * math.sin(wh.tm * 1.1 + wh.seed * 1.9) + 0.4 * math.sin(wh.tm * 2.7 + wh.seed * 0.6))
  return clamp(bySpeed + acc + wander, -SPOT_MOST, SPOT_MOST)
end

-- How far up the mod's help brings the front when a wheelie is asked for: a little under where the green spot is
-- at this speed, and further under it the harder the difficulty. From there it is the rider's throttle that
-- carries it up to the spot, or it falls back. (Up to 0.5.16 it was one low place on the meter at any speed, and
-- the spot began there too and crept up to its place at 0.4 needles a second: at 100 km/h three seconds on its
-- way, most of a wheelie, so the spot was seen climbing by the clock and not going with the speed.)
local function liftNeedle(stoppie) return clamp(spotGoal(nil, stoppie) - 0.05 - 0.3 * hardness(), -0.85, 0.3) end

local function wheelieStart(kind, now)
  S.wh = {kind = kind, since = now, b = nil, t = 0, tm = 0, dist = 0, scored = false, seed = (now % 997) / 97,
    pts = 0, best = 0, airMs = 0, top = 0}
  S.lift, S.setDown = nil, nil
end

local function wheelieEnd(now, how)
  local wh = S.wh
  S.wh = nil
  if not wh then return end
  S.whEndAt = now
  S.comingDown, S.repull = true, false
  local sign = wh.kind == "wheelie" and 1 or -1
  if (S.whSaid or 0) < 40 then
    S.whSaid = (S.whSaid or 0) + 1
    vh.log(string.format("%s: %s %.1f s, %.0f m, highest %.0f degrees, ended: %s (needle %s)", TAG, wh.kind, wh.t,
      wh.dist, wh.top / RAD, how, wh.b and string.format("%+.2f", wh.b) or "not yet"))
  end
  if how == "loop" then
    if cfg.loop_out then
      S.loopOut = {untilAt = now + LOOP_MS, sign = sign}
      S.quietUntil = now + LOOP_MS + QUIET_MS
    elseif cfg.soft_set_down then
      S.setDown = {untilAt = now + 900, sign = sign}
    end
    comboLose(now, wh.kind == "wheelie" and "LOOPED OUT" or "ENDO")
    return
  end
  if cfg.soft_set_down and not cfg.wheelie_guide and how ~= "air" and how ~= "over" then
    S.setDown = {untilAt = now + 900, sign = sign}
  end
  if S.combo then S.combo.live, S.combo.grace = nil, COMBO_GRACE end
end

-- points: so many a metre, more on the green spot
function WH.score(wh, stoppie, dt)
  if not cfg.score then return end
  local rateK = stoppie and S.kind.stoppieRate or S.kind.wheelieRate
  local good = 1 + 0.5 * clamp(1 - math.abs(wh.b - wh.c) / ((wh.half or greenHalf()) + 0.05), 0, 1)
  wh.pts = wh.pts + S.speed * dt * rateK * good
  if not wh.scored and wh.t >= 0.8 then
    wh.scored = true
    addTrick(stoppie and "STOPPIE" or "WHEELIE", 0, stoppie and "stoppie" or "wheelie")
    S.combo.live = {index = #S.combo.list, base = S.combo.list[#S.combo.list], wh = wh}
  end
  local c = S.combo
  if wh.scored and c and c.live and c.live.wh == wh then
    local add = math.floor(wh.pts + 0.5) - (wh.banked or 0)
    if add > 0 then
      c.pts, wh.banked = c.pts + add, (wh.banked or 0) + add
    end
    c.list[c.live.index] = string.format("%s %d M", c.live.base, math.floor(wh.dist + 0.5))
    c.grace = COMBO_GRACE
  end
end

-- The guide (wheelie_guide, as the mod comes since 0.7.0): the wheelie and the stoppie are the game's own, and the
-- mod pushes nothing while one is up: no help up, no holding, no loop-out, no setting down. ("The default
-- wheelies in the game are great. I just wanted more of a guide to show you where you need to be in that wheelie
-- to be perfect.") The dial's needle is the bike's real angle, from GUIDE.LOW degrees at DOWN to GUIDE.HIGH at
-- OVER, and the green spot is where the wheelie is at its best: as high as the nose goes while the engine still
-- drives the bike, and that is a different angle at every speed ("it can't just be the ideal spot when you're
-- going X miles, it has to be the ideal spot at whatever speed we're going"). From rides' recordings (a sanchez,
-- wide open, m/s2 gained by speed and nose angle): at 5 to 10 m/s 9 to 13 all the way up to 55 degrees; at 10 to
-- 15, 6 up to 48 degrees and 2.7 over it; at 15 to 20, 4 up to 48; at 20 to 25, 5 under 24 degrees, 2.7 at 24
-- to 40 and 2 over it; at 25 to 30, 1 to 2. The faster the bike the less the engine has left, and the lower the
-- nose has to ride for it to go on pulling. So the green's middle (GUIDE.BY_SPEED, m/s and degrees, a straight
-- line between) is 44 degrees at 8 m/s and under, 37 at 15, 30 at 22 and 24 from 28, 7 each way: under it the
-- front is on its way down, over it the bike only loses speed. A stoppie's is a first guess (the game's own
-- reaches some 17 degrees
-- on the full brake). The wheelie the mod carries itself, with the needle to keep on the spot, is wheelie_guide
-- = false ("draft one").
WH.GUIDE = {LOW = 6, HIGH = 62, BY_SPEED = {{8, 44}, {15, 37}, {22, 30}, {28, 24}}, HALF = 7, SHOW = 0.25,
  ST_LOW = 3, ST_HIGH = 31, ST_MID = 14, ST_HALF = 4}
-- the best nose angle at this speed, degrees
function WH.ideal(v)
  local t = WH.GUIDE.BY_SPEED
  if v <= t[1][1] then return t[1][2] end
  for i = 2, #t do
    if v <= t[i][1] then
      return t[i - 1][2] + (t[i][2] - t[i - 1][2]) * (v - t[i - 1][1]) / (t[i][1] - t[i - 1][1])
    end
  end
  return t[#t][2]
end
function WH.guide(now, dt, brake)
  local g = WH.GUIDE
  local pitch = S.pitch
  S.lift, S.setDown, S.loopOut = nil, nil, nil
  if not S.wh then
    if S.inAir then return end
    if S.onAll or math.abs(pitch) < 3 * RAD then S.comingDown = nil end
    if not S.onAll and S.speed > 1.5 and math.abs(S.roll) < 40 * RAD then
      if pitch > WH_MIN then wheelieStart("wheelie", now)
      elseif pitch < -WH_MIN and S.speed > 3 and brake > 0.15 then wheelieStart("stoppie", now) end
    end
    if not S.wh then return end
  end
  local wh = S.wh
  local stoppie = wh.kind == "stoppie"
  local a = pitch * (stoppie and -1 or 1)
  if S.inAir then
    wh.airMs = wh.airMs + dt * 1000
    if wh.airMs > BLIP_MS then wheelieEnd(now, "air") end
    return
  end
  wh.airMs = 0
  if S.onAll and a < WH_MIN * 0.6 then wheelieEnd(now, "down") return end
  if S.speed < (stoppie and 1.2 or 0.8) then wheelieEnd(now, "slow") return end
  if math.abs(S.roll) > 45 * RAD then wheelieEnd(now, "over") return end
  wh.t = wh.t + dt
  wh.dist = wh.dist + S.speed * dt
  wh.top = math.max(wh.top, a)
  -- (a nose that is up for a moment over a bump is no wheelie to show a dial for)
  if wh.t < g.SHOW then return end
  wh.tm = wh.tm + dt
  local low, high, mid, half = g.LOW, g.HIGH, WH.ideal(S.speed), g.HALF
  if stoppie then low, high, mid, half = g.ST_LOW, g.ST_HIGH, g.ST_MID, g.ST_HALF end
  -- (the spot doesn't jump with the speed's jitter: it gets to its place at a few degrees a second)
  wh.mid = wh.mid and wh.mid + clamp(mid - wh.mid, -12 * dt, 12 * dt) or mid
  mid = wh.mid
  local middle, span = (low + high) / 2 * RAD, (high - low) / 2 * RAD
  wh.b = clamp((a - middle) / span, -1, 1)
  wh.c = (mid * RAD - middle) / span
  wh.half = half * RAD / span
  WH.score(wh, stoppie, dt)
end

local function wheelieTick(now, dt, car, pad, throttle, brake)
  if cfg.wheelie_guide then return WH.guide(now, dt, brake) end
  local sy = stickY(pad)
  local bp = balancePoint()
  local pitch = S.pitch
  -- a wheelie (front up) or a stoppie (back up), one end on the ground and rolling
  if not S.wh then
    if S.inAir or now < (S.quietUntil or 0) then
      S.lift = nil
      return
    end
    -- A wheelie is the rider's doing: it starts with the stick pulled back, not because a jump or a bump has the
    -- front in the air. And one that has just ended isn't caught again on its way down while the stick is still
    -- held back from it: only once the front has been down, or the stick let go and pulled afresh.
    if S.onAll or math.abs(pitch) < 3 * RAD then S.comingDown = nil end
    if S.comingDown and sy < 0.15 then S.repull = true end
    if not S.onAll and S.speed > 1.5 and math.abs(S.roll) < 40 * RAD then
      if pitch > WH_MIN and sy > 0.3 and (not S.comingDown or S.repull) then wheelieStart("wheelie", now)
      elseif pitch < -WH_MIN and S.speed > 3 and brake > 0.15 and sy < -0.3 and not S.comingDown then
        -- (a stoppie is asked for too: the brake with the stick forward, not a hard stop that tips the bike)
        wheelieStart("stoppie", now)
      end
    end
    if not S.wh then
      -- the assists: they bring an end up until the wheelie is there
      if S.speed > 2 then
        local up = bp + liftNeedle() * meterSpan(bp)
        if cfg.wheelie_assist and throttle > 0.8 and sy > 0.5 and S.speed < 30 and
           pitch < up - 2 * RAD and (not S.comingDown or S.repull) then
          S.lift = {untilAt = now + 80, goal = up, rate = LIFT_RATE * (1 - 0.35 * hardness()) * (0.6 + 0.4 * sy)}
        elseif cfg.stoppie_assist and brake > 0.7 and sy < -0.5 and S.speed > 5 and not S.comingDown then
          local mid = bp * STOPPIE_MID
          local back = mid + liftNeedle(true) * meterSpan(mid, true)
          if pitch > -(back - 2 * RAD) then
            local rate = STOPPIE_RATE * (1 - 0.35 * hardness()) * (0.6 - 0.4 * sy)
            S.lift = {untilAt = now + 80, goal = -back, rate = rate}
          end
        end
      end
      local l = S.lift
      if l then
        local goal = l.goal or (bp + liftNeedle() * meterSpan(bp))  -- (a clutch kick's)
        if now >= l.untilAt or math.abs(goal - pitch) < 1.5 * RAD then S.lift = nil
        else pitchRamp(car, goal, l.rate, dt) end
      end
      return
    end
  end
  local wh = S.wh
  local stoppie = wh.kind == "stoppie"
  local sign = stoppie and -1 or 1
  local bpk = stoppie and bp * STOPPIE_MID or bp
  local span = meterSpan(bpk, stoppie)
  -- (where the mod's help ends and the meter begins: a little under the green spot at this speed)
  local from = bpk + liftNeedle(stoppie) * span
  local a = pitch * sign  -- how far up this end is
  if S.inAir then
    -- off the ground for a moment (a bump): nothing is pushed and the needle waits. Longer: it was a jump
    wh.airMs = wh.airMs + dt * 1000
    if wh.airMs > BLIP_MS then wheelieEnd(now, "air") end
    return
  end
  wh.airMs = 0
  if S.onAll and a < WH_MIN * 0.6 then wheelieEnd(now, "down") return end
  if S.speed < (stoppie and 1.2 or 0.8) then wheelieEnd(now, "slow") return end
  if math.abs(S.roll) > 45 * RAD then wheelieEnd(now, "over") return end
  wh.t = wh.t + dt
  wh.dist = wh.dist + S.speed * dt
  wh.top = math.max(wh.top, a)
  -- the meter takes over once the end is near the balance point (or after a moment, whichever is first)
  if not wh.b then
    if a >= from - 3 * RAD or wh.t > 0.6 then
      wh.b = clamp((a - bpk) / span, -0.85, 0.3)
      -- the green spot starts where the speed has it, but near the bike: it doesn't begin out of the needle's reach
      wh.c = clamp(spotGoal(wh, stoppie), wh.b - WH.SPOT_NEAR, wh.b + WH.SPOT_NEAR)
    else
      -- still coming up: on the throttle (a stoppie: on the brake) the mod helps it up to the meter
      local going = stoppie and brake > 0.3 or (not stoppie and throttle > 0.3)
      if going then pitchRamp(car, sign * from, LIFT_RATE * 0.8, dt) end
      -- The dial is there from the first moment, with the end on its way up as its needle. (Up to 0.7.0 it came
      -- only with the meter: a stoppie on a short press of the brake, down again before the back was up there,
      -- was a stoppie with no dial at all: "the stoppie doesn't get the measure bar sometimes".)
      wh.upB = clamp((a - bpk) / span, -1, 1)
      wh.upC = clamp(spotGoal(nil, stoppie), wh.upB - WH.SPOT_NEAR, wh.upB + WH.SPOT_NEAR)
      return
    end
  end
  -- the needle
  wh.tm = wh.tm + dt
  local ease = clamp(wh.tm / (EASE_IN * (1 - 0.5 * hardness())), 0.25, 1)
  local diff = cfg.balance_difficulty
  -- the green spot on its way (how fast the bike is gaining or losing speed, smoothed over a third of a second)
  if wh.vWas and dt > 0 then
    wh.acc = (wh.acc or 0) + ((S.speed - wh.vWas) / dt - (wh.acc or 0)) * math.min(1, dt / 0.33)
  end
  wh.vWas = S.speed
  local goal = spotGoal(wh, stoppie)
  wh.c = wh.c + clamp(goal - wh.c, -SPOT_RATE * ease * dt, SPOT_RATE * ease * dt)
  local off = wh.b - wh.c  -- the needle from the spot
  local hard = hardness()
  local inst = (INST0 + INST_GROW * (1 + GROW_MORE * hard) * math.min(wh.tm, 14)) * (0.5 + 0.5 * diff) * ease *
    (1 + RUNAWAY * hard * off * off)
  -- What moves the needle is what moves a real wheelie. The engine carries it: the throttle lifts the front, and
  -- shut it drops. The brake
  -- brings it down, and fast: the save when it is going over (Cross counts as the brake too). The rider's weight,
  -- the stick, trims it and takes it down. A stoppie the other way round: the brake carries it, the throttle lets
  -- it down.
  local stop = math.max(brake, pad and pad.a and CROSS_BRAKE or 0)
  local gas, lean, slow = throttle, sy, stop
  if stoppie then gas, lean, slow = stop, -sy, throttle end
  -- The throttle that holds the needle still is about the one the bike keeps its speed on with the stick held
  -- back (a little over it, so a wheelie in the green gathers speed gently, the spot climbs and the nose with
  -- it): less of it and the bike slows, the spot comes down and the needle with it; more and both go up. (0.4.0
  -- held on a third at any speed: the green was 40 km/h for good. 0.4.1 to 0.5.1 held on a half to four fifths
  -- by the gear: always gaining. 0.5.2 to 0.5.15 on too little: always slowing.)
  -- That is where it begins. From there the holding throttle goes to the rider's own: the mean of what he has been
  -- giving for the last second or so (WH.HOLD_TAU), the stick held back counted as the throttle it is worth to the
  -- needle, between WH.HOLD_MIN and WH.HOLD_MAX. Ride the wheelie on more throttle and after a moment that is
  -- what holds the needle, and the bike gains speed; on less, and it slows down. The speed is the rider's to
  -- choose and the balance is kept about it, with a little more or less throttle than he has been giving ("let
  -- the player decide the speed of the wheelie and then balance to counter". Up to 0.7.1 a needle kept up was a
  -- bike gaining speed, 1 to 3 m/s2 in the rides' recordings, the speed holding on a third of the throttle and
  -- the needle on a half and more: "we can't slow down, the wheelie is always increasing speed"; and at a steady
  -- three quarters the needle went on up, past a spot that had stopped at 94 km/h.) The full throttle still
  -- lifts the nose whatever came before it, and shut it still drops. A stoppie's brake the same way.
  local hold = wh.hold or (stoppie and WH.ST_HOLD or
    (WH.HOLD_SLOW + (WH.HOLD_FAST - WH.HOLD_SLOW) * clamp((S.speed - 8) / (15 - 8), 0, 1)))
  local down = stoppie and WH.ST_DOWN or WH.DOWN
  local given = gas + LEAN_BACK * math.max(lean, 0) / math.max(GAS, down / hold)
  -- (not in the wheelie's first second: the full throttle that brought the front up isn't what he rides on)
  if wh.tm > WH.HOLD_AFTER then
    hold = hold + (clamp(given, WH.HOLD_MIN, WH.HOLD_MAX) - hold) * math.min(1, dt / WH.HOLD_TAU)
  end
  wh.hold = hold
  wh.leanAvg = wh.leanAvg or lean
  wh.leanAvg = wh.leanAvg + (lean - wh.leanAvg) * math.min(1, dt / LEAN_TAU)
  wh.weight = (lean >= 0 and LEAN_BACK or LEAN_DOWN) * lean + LEAN_KICK * (lean - wh.leanAvg)
  local braking = (BRAKE_EASY + BRAKE_SAVE * clamp(off, 0, 1)) * clamp(slow, 0, 1) ^ BRAKE_CURVE
  -- what the full throttle (a stoppie: the full brake) gives, what shut gives (never less than it did on the
  -- holding throttle of old, however little the rider has been riding on), and what this much of it does
  local full = math.max(GAS * (1 - hold), WH.UP_FULL)
  local shut = math.max(GAS * hold, down)
  local push = gas > hold and full * (gas - hold) / (1 - hold) or -shut * (hold - gas) / hold
  local input = push + wh.weight - braking
  -- the wheelie assist: so much of the needle's running away is taken off and a pull to the green spot put in its
  -- place, the wobble and the stick count for less. On the throttle (a stoppie: the brake) the wheelie then holds
  -- by itself; let go and the assist is off and the needle is on its way down.
  local help = cfg.balance_assist / 100
  if gas <= 0.15 and lean <= 0.2 then help = 0 end
  local heard = ease * (1 - 0.5 * help)  -- how much of the rider's hand the needle hears
  -- running away from the spot; under it never more than a share of what the full throttle gives
  local run = inst * (1 - help) * off
  if off < 0 then run = math.max(run, -(WH.RUN_MOST + WH.RUN_HARD * hard) * heard * full) end
  local drift = run - ASSIST_PULL * help * off + 0.28 * diff * ease * (1 - help) * wobble(wh.t, wh.seed)
  wh.b = wh.b + (drift + heard * input) * dt
  if wh.b >= 1 then wheelieEnd(now, "loop") return end
  if wh.b <= -1 then wheelieEnd(now, "fall") return end
  -- hold the bike where the needle says
  pitchRamp(car, sign * (bpk + wh.b * span), HOLD_RATE, dt)
  WH.score(wh, stoppie, dt)
end

-- What goes on after a wheelie's end, each frame on the ground: a loop-out carries the nose on up, gently, until the
-- bike is past its own balance and goes over by itself; otherwise the end that was up is set down, not dropped.
local function afterWheelie(now, dt, car)
  local lo = S.loopOut
  if lo then
    local a = S.pitch * lo.sign
    local mid = balancePoint() * (lo.sign < 0 and STOPPIE_MID or 1)
    -- (a wheelie: on up to where the bike really goes over, whatever the meter's OVER end is)
    local past = math.max(mid + meterSpan(mid, lo.sign < 0) + LOOP_PAST, lo.sign > 0 and 76 * RAD or 0)
    if now >= lo.untilAt or S.inAir or a > past then
      S.loopOut = nil
      S.quietUntil = now + QUIET_MS
    else
      pitchRamp(car, lo.sign * 85 * RAD, LOOP_RATE, dt)
    end
    return true
  end
  local sd = S.setDown
  if sd and not S.wh then
    local a = S.pitch * sd.sign
    if now >= sd.untilAt or S.onAll or S.inAir or a < 2 * RAD then S.setDown = nil
    else pitchRamp(car, 0, SET_DOWN_RATE, dt) end
  end
  return false
end

-- ---- the hop -------------------------------------------------------------------------------------------------------
-- One push straight up at the bike's middle, over two frames. (No turning push with it: the bike stays as it is.)

local HOP_CHARGE = 0.35   -- seconds of preload for the full hop
local HOP_MIN = 0.3       -- share of the full hop's height from a tap
local COYOTE = 0.18       -- seconds after leaving the ground that a hop still pops
local HOP_FRAMES = 2
-- m/s up or down: the hop's push is learnt only from a hop on flatter ground than this. On a ramp the ramp's own lift
-- was taken for the push (recorded: "asked for 5.2 m/s up and got 8.7", climbing at 10), and the next hops were low.
local HOP_FLAT = 1

-- The hop by a flick of the left stick, as a rider hops a bike: a quick pull back and at once a push forward. The
-- pull is from rest and short (a stick held back is a wheelie, not a hop), the push follows it at once, and the
-- quicker the whole flick the higher the hop. Returns the hop's share of its full height when a flick is done.
local FLICK_BACK, FLICK_FWD = 0.6, -0.5
local FLICK_REST_MS = 200   -- from rest to pulled back within this
local FLICK_PULL_MS = 350   -- pulled back no longer than this
local FLICK_PUSH_MS = 250   -- and pushed forward within this of the pull
local function hopFlick(now, sy)
  local f = S.flick
  if not f then
    f = {phase = 0}
    S.flick = f
  end
  if f.phase == 0 then
    if sy < 0.3 then f.rest = now end
    if sy >= FLICK_BACK and f.rest and now - f.rest <= FLICK_REST_MS then
      f.phase, f.from, f.back = 1, f.rest, now
    end
  elseif f.phase == 1 then
    if sy >= FLICK_BACK then
      f.back = now
      if now - f.from > FLICK_PULL_MS then f.phase = 2 end  -- held back: a wheelie's pull
    elseif sy <= FLICK_FWD then
      f.phase, f.rest = 0, nil
      if now - f.back <= FLICK_PUSH_MS then return clamp(1 - (now - f.from - 150) / 250, 0, 1) end
    elseif now - f.back > FLICK_PUSH_MS then
      f.phase = 0
    end
  elseif sy < 0.3 then
    f.phase, f.rest = 0, now
  end
  return nil
end

local function hopTick(now, car, downNow, wasDown, flick)
  if downNow and not wasDown then S.hop = {since = now} end
  if S.hop and downNow then S.hop.charge = clamp((now - S.hop.since) / 1000 / HOP_CHARGE, 0, 1) end
  if (S.hop and not downNow and wasDown) or (flick and not downNow) then
    local charge = flick or S.hop.charge or 0
    S.hop = nil
    local justLeft = S.airSince and (now - S.airSince) / 1000 <= COYOTE and not (S.air and S.air.hopped)
    if (not S.inAir or justLeft) and now - S.lastHopAt > 350 and now >= (S.quietUntil or 0) then
      local h = cfg[S.kind.hopKey] * (HOP_MIN + (1 - HOP_MIN) * charge)
      local vz = math.sqrt(2 * G * h)
      local add = justLeft and vz * 0.75 or vz  -- off a lip: on top of what the ramp gave
      S.hopPush = {left = HOP_FRAMES, each = add * S.hopGain / HOP_FRAMES, want = add, fromVz = S.vz, at = now,
        h = h, frames = 0, best = S.vz, flat = not justLeft and math.abs(S.vz) < HOP_FLAT}
      S.lastHopAt = now
      S.hopAt, S.hopH, S.hopLip = now, h, justLeft
      if S.air then S.air.hopped, S.air.hopH, S.air.lip = true, h, justLeft end
    end
  end
  local hp = S.hopPush
  if hp then
    if hp.left > 0 then
      -- (entity, an impulse, straight up in the world's axes, component 0, not in the bike's axes, scaled by its mass)
      try("ENTITY::APPLY_FORCE_TO_ENTITY_CENTER_OF_MASS", car, 1, {x = 0.0, y = 0.0, z = hp.each}, false, false,
        true, false)
      hp.left = hp.left - 1
    else
      -- what the hop gave, against what it asked for: learnt for this bike
      hp.frames = hp.frames + 1
      hp.best = math.max(hp.best, S.vz + G * (now - hp.at) / 1000)
      if hp.frames >= 3 then
        local got = hp.best - hp.fromVz
        if hp.flat and got > 0.2 and hp.want > 0.5 then
          local ratio = got / hp.want
          if math.abs(ratio - 1) > 0.08 then
            S.hopGain = clamp(S.hopGain / (1 + (ratio - 1) * 0.7), 0.25, 4)
            if (S.hopSaid or 0) < 3 then
              S.hopSaid = (S.hopSaid or 0) + 1
              vh.log(string.format("%s: a hop asked for %.1f m/s up and got %.1f: the next asks %.2f times as much",
                TAG, hp.want, got, S.hopGain))
            end
            if S.name then
              local g = vh.store.get("hop", {})
              if type(g) ~= "table" then g = {} end
              g[S.name] = math.floor(S.hopGain * 100 + 0.5) / 100
              vh.store.set("hop", g)
            end
          end
        end
        S.hopPush = nil
      end
    end
  end
end

-- ---- the air -------------------------------------------------------------------------------------------------------

local AIR_MIN = 0.25      -- seconds off the ground for a jump to count
local AIR_CTRL_MS = 150   -- the stick turns the bike only after this long off the ground (a bump is no jump)
local LATCH_FREE = 1.2    -- seconds of air still to come that free a stick held back since a wheelie or a hop
local LAND_STEADY_MS = 300
-- The air control works by momentum since 0.9.3 ("rethink the aerials and the air control, more intuitive and
-- natural feeling"). The stick is a push, not a speed: held, the bike's turning builds up (ACC, degrees a second
-- each second, up to flip_speed, spin_speed or roll_speed); let go, it carries on and only fades a little (DRAG,
-- a share a second); the stick the other way slows it, BRAKE times as hard as it builds up (his recorded jumps are
-- full of quick pulls the other way before landing). The assist leaves a let-go turn alone while there is air for
-- it; in the last FINISH seconds it turns the bike to its landing, to be there EARLY seconds before the wheels touch.
-- Up to 0.9.2 the stick set the turning speed at once and a let-go turn was pulled to a whole one straight away.
local AIR = {ACC = {p = 720, y = 900, r = 720}, BRAKE = 2, DRAG = 0.35, FINISH = 0.8, EARLY = 0.1, MOST = 450,
  TRACK = 10, LEVEL = 5}

-- The stick pulled back is seldom straight back: in his recorded backflips it sat 0.35 to 0.4 to one side all the
-- way, which twisted every flip at 80 degrees a second. So the smaller of the two only counts from SIDE of the larger,
-- and from there comes in smoothly: a true diagonal still flips and spins.
AIR.SIDE = 0.5
function AIR.straight(sy, sx)
  local y, x = math.abs(sy), math.abs(sx)
  local function less(small, large) return math.max(0, small - AIR.SIDE * large) / (1 - AIR.SIDE) end
  if x < y then x = less(x, y) else y = less(y, x) end
  return sy < 0 and -y or y, sx < 0 and -x or x
end

-- What the rider steers (a.spin) is a flip about the bike's own side-to-side axis (p), a spin about the line straight
-- up from the ground (y) and a roll about its length (r). So a spin is flat however the bike sits, and a flip with a
-- spin stays level across. Up to 0.9.6 the spin was about the bike's own up: off a ramp, nose 30 degrees up, half a
-- turn leant it 60 degrees over (both of the bails in a recorded ride). together: those three as turning speeds about
-- the bike's own axes, which is what steer pushes. apart: the other way round (LAST where it can't be told, with the
-- bike on its side or its nose straight up).
function AIR.together(m)
  return {p = m.p + m.y * S.R.z, y = m.y * S.U.z, r = m.r + m.y * S.F.z}
end
function AIR.apart(w, last)
  local y = last.y
  if math.abs(S.U.z) > 0.3 then y = w.y / S.U.z end
  return {p = w.p - y * S.R.z, y = y, r = w.r - y * S.F.z}
end
-- Whether a let-go spin is to land backwards (a 180, a 540; "expand on the tricks"). Told from the turns so far, not
-- from where the nose points: halfway round a flip that points backwards too. The landings it can choose from are
-- the half turns about where the spin is now; a jump begun rolling backwards is the other way about, its half turn
-- lands forwards. Of those the bike can still get round to in the air it has left, it takes the one the spin is on
-- its way to, and an odd half turn only from within 45 degrees of it (ODD_LESS: a whip let go a little late comes
-- back, it doesn't land backwards). In reach: no further than it can turn before the ground, where turning round
-- against its spin costs TURN_ROUND seconds of that spin, and NEAR_ENOUGH degrees short still lands. Up to 0.12.1
-- what it could reach wasn't asked: a spin let go between a 180 and a 360 on a small jump went for the 360, didn't
-- get there and was a bail. With none in reach, the nearest.
AIR.ODD_LESS, AIR.TURN_ROUND, AIR.NEAR_ENOUGH = 90, 0.2, 30
function AIR.toBack(a, left)
  local reach = AIR.MOST * RAD * math.max(left - 0.05, 0.05) + AIR.NEAR_ENOUGH * RAD
  local to = a.y + a.spin.y * math.min(left, 0.35)
  local near = math.floor(a.y / math.pi + 0.5)
  local best, least
  for pass = 1, 2 do
    for k = near - 2, near + 2 do
      local odd = k % 2 == 1
      local back = odd ~= (a.rolledBack == true)
      -- how far it is, and against the way it spins the turning round as well
      local need = k * math.pi - a.y
      if need * a.spin.y < 0 then need = math.abs(need) + math.abs(a.spin.y) * AIR.TURN_ROUND
      else need = math.abs(need) end
      if (cfg.ride_backwards or not back) and (pass == 2 or need <= reach) then
        local cost = pass == 2 and need or math.abs(k * math.pi - to) + (odd and AIR.ODD_LESS * RAD or 0)
        if not least or cost < least then best, least = back, cost end
      end
    end
    if least then break end
  end
  return best == true
end
-- How fast the bike rolls along its nose (m/s, under zero: backwards).
function AIR.rolling() return S.vx * S.F.x + S.vy * S.F.y end
-- Rolling backwards after such a landing: held upright, no wheelie, and the combo waits, until the bike rolls
-- forwards again, has all but stopped, or MOST_BACK ms have gone by. A hop with a half turn in it (or the game's own
-- turning) brings it round. True while it lasts.
AIR.MOST_BACK = 4000
function AIR.fakie(now, dt, car)
  local f = S.fakie
  if not f then return false end
  if now - f.since > AIR.MOST_BACK or AIR.rolling() > -1 then S.fakie = nil return false end
  if cfg.landing_assist and S.kind ~= KIND.quad then steer(car, {r = clamp(-S.roll * 4, -3, 3)}, dt, 14, 0.14) end
  return true
end

-- WANT with a share added that brings the bike level across (nothing once it lies well over).
function AIR.level(want)
  if math.abs(S.R.z) > 0.7 then return end
  want.r = want.r + AIR.LEVEL * S.R.z * S.U.z
  want.y = want.y - AIR.LEVEL * S.R.z * S.F.z
end
-- The turns of the jump so far, for the tricks: the bike's measured turning, told apart the same way.
function AIR.count(a, dt)
  local w, m = S.w, a.spin
  if m then
    local up = w.p * S.R.z + w.y * S.U.z + w.r * S.F.z  -- its turning about the line straight up
    w = {p = w.p - m.y * S.R.z, y = up - m.p * S.R.z - m.r * S.F.z, r = w.r - m.y * S.F.z}
  end
  a.p, a.y, a.r = a.p + w.p * dt, a.y + w.y * dt, a.r + w.r * dt
  -- the furthest it was thrown out each way, for the whips and the tabletops
  a.mostY, a.mostR = math.max(a.mostY or 0, math.abs(a.y)), math.max(a.mostR or 0, math.abs(a.r))
end

-- The turning speeds (about the bike's own axes) that bring it from how it is now to its landing, wheels down and
-- nose along the way it flies, in LEFT seconds and at most MOST rad/s. It is one turn about one axis, worked out
-- from the way the bike really points: up to 0.9.4 each axis went to its own nearest whole turn, which after a flip
-- and a spin together is not upright. Of the two ways round, the one the bike's turning (SPIN) already goes is
-- taken, so a flip well on its way is finished and one just begun is taken back.
function AIR.toLanding(spin, left, most, back)
  local F, R, U = S.F, S.R, S.U
  local hv = math.sqrt(S.vx * S.vx + S.vy * S.vy)
  local fx, fy = S.vx, S.vy
  if hv <= 2 then fx, fy = F.x, F.y end
  local l = math.sqrt(fx * fx + fy * fy)
  if back and hv > 2 then fx, fy = -fx, -fy end
  if l < 0.05 then fx, fy, l = -U.x, -U.y, math.max(0.05, math.sqrt(U.x * U.x + U.y * U.y)) end
  local slope = math.atan(S.vz, math.max(hv, 1)) * (back and -0.45 or 0.45)
  local c, s = math.cos(slope), math.sin(slope)
  local tF = {x = fx / l * c, y = fy / l * c, z = s}
  local tR = {x = fy / l, y = -fx / l, z = 0}
  local tU = cross(tR, tF)
  local a1, a2, a3 = cross(F, tF), cross(R, tR), cross(U, tU)
  local v = {x = (a1.x + a2.x + a3.x) / 2, y = (a1.y + a2.y + a3.y) / 2, z = (a1.z + a2.z + a3.z) / 2}
  local sin = math.sqrt(dot(v, v))
  local angle = math.atan(sin, (dot(F, tF) + dot(R, tR) + dot(U, tU) - 1) / 2)
  local axis = {p = 1, y = 0, r = 0}
  if sin > 0.02 then axis = {p = dot(v, R) / sin, y = dot(v, U) / sin, r = dot(v, F) / sin} end
  -- (the long way only when the bike can get round it in time: a flip just past upright is brought back)
  local now = spin.p * axis.p + spin.y * axis.y + spin.r * axis.r
  local way, long = angle, angle - 2 * math.pi
  if -long / left < most * 0.85 and math.abs(long / left - now) < math.abs(angle / left - now) then way = long end
  local rate = clamp(way / left, -most, most)
  return {p = axis.p * rate, y = axis.y * rate, r = axis.r * rate}
end

local function airStart(now, pad)
  local hopped = S.hopAt ~= nil and now - S.hopAt < 400
  -- Out of a wheelie, an assist's lift or a hop, the stick is often still pulled back, which in the air is a
  -- backflip. That pull doesn't count until the stick is let go once, or the jump turns out to be a big one.
  local pulled = stickY(pad) ~= 0 and (S.wh ~= nil or S.lift ~= nil or S.loopOut ~= nil or hopped or
    (S.whEndAt ~= nil and now - S.whEndAt < 400))
  S.air = {since = now, p = 0, y = 0, r = 0, threw = {}, hopped = hopped, hopH = hopped and S.hopH or nil,
    lip = hopped and S.hopLip or false, maxZ = S.pos and S.pos.z or 0, fromZ = S.pos and S.pos.z or 0,
    latch = pulled, rolled = math.abs(AIR.rolling()) > 1, rolledBack = AIR.rolling() < -1}
  -- (out of a 180 that was ridden out: coming round again is a REVERT)
  S.air.fromBack = S.fakie ~= nil and S.air.rolledBack
  S.airFrames = 0
  if cfg.stay_on then knockOff(S.me, true) end
end

local function turns(acc, full, slack)
  return math.floor((math.abs(acc) + slack) / full)
end

local MULTI = {"", "DOUBLE ", "TRIPLE ", "QUAD "}
-- ROUND: whether the bike landed the other way round than it took off (nil: not known). The spin is counted to
-- match it, an odd number of half turns or an even one, where the count is within 60 degrees of that: a bike that
-- lands backwards has done its 180, however early the count stopped (up to 0.12.1 a 180 on a small jump could score
-- FAKIE with no 180).
local function landTricks(a, airTime, round)
  local list = {}
  local flips = turns(a.p, 2 * math.pi, 50 * RAD)
  if flips > 0 then
    local word = a.p > 0 and "BACKFLIP" or "FRONTFLIP"
    list[#list + 1] = {(MULTI[flips] or (flips .. "x ")) .. word, (a.p > 0 and 1000 or 1200) * flips ^ 1.4,
      word .. flips}
  end
  local halves = turns(a.y, math.pi, 35 * RAD)
  if round ~= nil then
    local n = math.abs(a.y) / math.pi
    local fit = round and 2 * math.floor(n / 2) + 1 or 2 * math.floor((n + 1) / 2)
    if math.abs(fit - n) <= 1 / 3 then halves = fit end
  end
  if halves > 0 then
    list[#list + 1] = {tostring(halves * 180), 220 * halves ^ 1.3, "spin" .. halves}
  end
  local rolls = turns(a.r, 2 * math.pi, 50 * RAD)
  if rolls > 0 then
    list[#list + 1] = {(MULTI[rolls] or (rolls .. "x ")) .. "BARREL ROLL", 850 * rolls ^ 1.4, "roll" .. rolls}
  end
  -- two kinds of turn in one jump, or all three
  if flips > 0 and halves > 0 and rolls > 0 then list[#list + 1] = {"TRIPLE THREAT", 1500, "three"}
  elseif rolls > 0 and (flips > 0 or halves > 0) then list[#list + 1] = {"CORKSCREW", 600, "cork"}
  elseif flips > 0 and halves > 0 then list[#list + 1] = {"OFF-AXIS", 500, "offaxis"} end
  -- thrown out to one side and brought back before landing: the nose (a whip), or the bike laid flat (a tabletop).
  -- Thrown by the stick (a bike a ramp sent crooked hasn't whipped), and brought back: to under half of how far it
  -- went, and under 30 degrees.
  if flips == 0 and halves == 0 and rolls == 0 then
    local y, r = a.threw.y and (a.mostY or 0) / RAD or 0, a.threw.r and (a.mostR or 0) / RAD or 0
    local function back(most, now) return math.abs(now) / RAD <= math.min(most / 2, 30) end
    if y >= 35 and y >= r and back(y, a.y) then
      list[#list + 1] = y >= 75 and {"BIG WHIP", 500, "whip"} or {"WHIP", 300, "whip"}
    elseif r >= 40 and back(r, a.r) then
      list[#list + 1] = {"TABLETOP", 450, "tabletop"}
    end
  end
  if airTime >= 2.2 then list[#list + 1] = {"BIG AIR", 150 * airTime, "bigair"} end
  return list
end

local function airLand(now)
  local a = S.air
  S.air = nil
  slowmo(false)
  local airTime = (now - a.since) / 1000
  if airTime < AIR_MIN then
    S.knockUntil = now + 300
    return
  end
  -- how it landed: the bike's lean from upright, and how far its nose is from the way it goes
  local tilt = math.acos(clamp(S.U.z, -1, 1))
  local hv = math.sqrt(S.vx * S.vx + S.vy * S.vy)
  local fl = math.sqrt(S.F.x * S.F.x + S.F.y * S.F.y)
  local yawErr = 0
  if hv > 2 and fl > 0.2 then
    yawErr = math.abs(wrap(math.atan(S.F.y, S.F.x) - math.atan(S.vy, S.vx)))
  end
  -- (the other way round than it took off, where both ways are known)
  local round
  if hv > 2 and fl > 0.2 and a.rolled then round = (yawErr > math.pi / 2) ~= a.rolledBack end
  local back = cfg.ride_backwards and yawErr > 130 * RAD
  if back then yawErr = math.pi - yawErr end
  local clean = tilt < 45 * RAD and yawErr < 50 * RAD
  local tricks = landTricks(a, airTime, round)
  if (S.airSaid or 0) < 40 then
    S.airSaid = (S.airSaid or 0) + 1
    vh.log(string.format("%s: %.1f s in the air, turned %.0f / %.0f / %.0f degrees (flip / spin / roll), landed " ..
      "leaning %.0f and %.0f off its way%s: %s", TAG, airTime, a.p / RAD, a.y / RAD, a.r / RAD, tilt / RAD,
      yawErr / RAD, back and " (backwards)" or "", clean and "clean" or "a bail"))
  end
  if not clean then
    knockOff(S.me, false)
    S.landing, S.fakie = nil, nil
    comboLose(now, "BAIL", #tricks > 0)
    return
  end
  local perfect = tilt < 14 * RAD and yawErr < 14 * RAD
  local base = 0
  if a.hopped then
    addTrick(a.lip and "LIP HOP" or "BUNNY HOP", 60 + 140 * (a.hopH or 0.5), a.lip and "liphop" or "hop")
  end
  local airPts = 80 * airTime
  for _, t in ipairs(tricks) do base = base + addTrick(t[1], t[2], t[3]) end
  if #tricks == 0 and not a.hopped and airTime >= 0.6 then base = base + addTrick("AIR", airPts, "air")
  elseif #tricks > 0 and S.combo then S.combo.pts = S.combo.pts + math.floor(airPts) end
  -- landed rolling backwards, or brought round forwards again out of that
  if back and not a.rolledBack then base = base + addTrick("FAKIE", 300, "fakie")
  elseif a.fromBack and not back then base = base + addTrick("REVERT", 400, "revert") end
  S.fakie = back and {since = now} or nil
  if perfect and (#tricks > 0 or airTime >= 0.8) then
    local bonus = math.floor(math.max(base, airPts) * 0.25 + 50)
    addTrick("PERFECT LANDING", bonus, "perfect")
  elseif tilt > 30 * RAD or yawErr > 32 * RAD then
    if S.combo and #tricks > 0 then S.combo.list[#S.combo.list] = S.combo.list[#S.combo.list] .. " (SKETCHY)" end
  end
  if cfg.landing_assist and S.kind ~= KIND.quad then S.landing = {untilAt = now + LAND_STEADY_MS} end
  S.knockUntil = now + (back and 2500 or 900)
end

-- Seconds until the bike is back on the ground, from its height and how fast it rises or falls. The height is the
-- game's (over what it stands at on its wheels), or without it the height over where it took off.
local function airLeft(a)
  local h
  if S.hag and S.restHag then h = S.hag - S.restHag
  else h = (S.pos and S.pos.z or a.fromZ) - a.fromZ end
  h = math.max(h, 0)
  return (S.vz + math.sqrt(math.max(0, S.vz * S.vz + 2 * G * h))) / G
end

local function airTick(now, dt, car, pad, held)
  local a = S.air
  if not a then return end
  S.airFrames = S.airFrames + 1
  AIR.count(a, dt)
  if S.pos then a.maxZ = math.max(a.maxZ, S.pos.z) end
  if not cfg.air_control or S.noRot or S.wh or now < (S.quietUntil or 0) or now - a.since < AIR_CTRL_MS then
    return
  end
  local airTime = (now - a.since) / 1000
  local toGround = airLeft(a)
  local sy, sx = AIR.straight(stickY(pad), stickX(pad))
  if a.latch then
    if stickY(pad) == 0 or toGround > LATCH_FREE then a.latch = false else sy = 0 end
  end
  local quadFlips = S.kind ~= KIND.quad or cfg.quad_flips
  local rollHeld = cfg.pad_roll ~= "" and held[cfg.pad_roll]
  local top = {p = cfg.flip_speed * RAD, y = cfg.spin_speed * RAD, r = cfg.roll_speed * RAD}
  -- the turning the rider has built up: from what the bike was doing when the control began
  if not a.spin then a.spin = AIR.apart(S.w, {p = 0, y = 0, r = 0}) end
  local push = {p = 0, y = 0, r = 0}
  if quadFlips and sy ~= 0 then push.p = sy end
  if sx ~= 0 then
    if rollHeld and quadFlips then push.r = sx else push.y = -sx end
  end
  local quick = {}
  for _, ax in ipairs({"p", "y", "r"}) do
    local w = a.spin[ax]
    if push[ax] ~= 0 then
      local acc = AIR.ACC[ax] * RAD * (push[ax] * w < 0 and AIR.BRAKE or 1)
      w = w + push[ax] * acc * dt
    else
      w = w * math.exp(-AIR.DRAG * dt)
    end
    a.spin[ax] = clamp(w, -top[ax], top[ax])
    quick[ax] = AIR.TRACK
  end
  if push.p ~= 0 or push.y ~= 0 or push.r ~= 0 then a.back = nil end
  if push.y ~= 0 then a.threw.y = true end
  if push.r ~= 0 then a.threw.r = true end
  local want = AIR.together(a.spin)
  -- with the assist, a bike that isn't rolled is kept level across, flips and spins and all
  if cfg.air_assist and quadFlips and push.r == 0 and math.abs(a.spin.r) < 0.5 then AIR.level(want) end
  -- with the assist, near the ground with the stick let go, the bike turns to its landing; while a spin is still
  -- held only the nose comes level, and the spin stays flat
  if cfg.air_assist and toGround < AIR.FINISH then
    if push.p == 0 and push.y == 0 and push.r == 0 then
      if a.back == nil then a.back = AIR.toBack(a, toGround) end
      local need = AIR.toLanding(want, math.max(toGround - AIR.EARLY, 0.12), AIR.MOST * RAD, a.back)
      for _, ax in ipairs({"p", "y", "r"}) do
        if ax == "y" or quadFlips then
          want[ax] = want[ax] + (need[ax] - want[ax]) * math.min(1, dt * 12)
          quick[ax] = 12
        end
      end
      a.spin = AIR.apart(want, a.spin)
    elseif push.p == 0 and push.r == 0 and quadFlips and S.U.z > 0.5 and math.abs(a.spin.p) < 1.5 then
      a.spin.p = clamp(-S.pitch * 4, -1.5, 1.5)
      want = AIR.together(a.spin)
      AIR.level(want)
    end
  end
  local steerWant = {}
  for _, ax in ipairs({"p", "y", "r"}) do
    if want[ax] ~= 0 or math.abs(S.w[ax]) > 0.05 then steerWant[ax] = want[ax] end
  end
  steer(car, steerWant, dt, quick)
  if cfg.trick_slowmo then slowmo(airTime > 0.35 and (sy ~= 0 or sx ~= 0)) end
end

-- ---- the ride recorder ---------------------------------------------------------------------------------------------
-- With record on, every tick of a wheelie, a hop, a jump or a landing (and half a second before and after) goes to
-- bikelog-<model>.csv beside config.lua: what the bike did, what the pad asked and what the mod pushed. That is what
-- shows how the game takes the pushes. The newest thousand rows are kept; the file is written when the bike is back
-- to plain riding, at most every minute, and on leaving the bike. "Record rides" in the menu (record in
-- config.lua) turns it off.

local REC = {rows = {}, ring = {}, hot = -1, dirty = false, wroteAt = -1e9,
  MOST = 1000, RING = 12, EVERY_MS = 30, SAVE_MS = 60000}
-- (how long a save takes is timed with os.clock where the mod has it, to the millisecond; vh.ticks moves in steps of
-- some 16 ms on Windows, so with it only a save of two steps is called slow: the first save 0.5.8 timed in the game
-- said "15 ms" for 23 rows, which is one step of that clock and may be nothing)
if type(os) == "table" and type(os.clock) == "function" then
  REC.clock, REC.SLOW = function() return os.clock() * 1000 end, 4
else
  REC.clock, REC.SLOW = vh.ticks, 20
end
-- (kept light: a row every 30 ms at most, the last thousand rows, and the file, some 170 KB, saved no more than
-- every minute and only while just riding. Up to 0.5.7 it was every tick, 3000 rows and half a megabyte saved
-- half a second after every wheelie, which could be felt as a hitch as the meter went away.)
local REC_HEAD = "t_ms,dt_ms,mode,z,hag,speed,vz,pitch,roll,wp,wy,wr,air,all,thr,brk,ly,lx,needle,target,up,uy,ur," ..
  "hdg,x,y,gain_ground,held,spot"

local function recMode()
  if S.loopOut then return "loop" end
  if S.wh then return S.wh.kind .. (S.wh.b and "" or "-up") end
  if S.hopPush then return "hop" end
  if S.air then return S.air.latch and "air-latch" or "air" end
  if S.lift then return "lift" end
  if S.setDown then return "setdown" end
  if S.landing then return "landing" end
  return "ride"
end

local function recWrite(now)
  if not (REC.dirty and S.name) then return end
  REC.dirty, REC.wroteAt = false, now
  local name = "bikelog-" .. S.name:gsub("[^%w_%-]", "") .. ".csv"
  local t0 = REC.clock()
  local good, err = pcall(vh.write_file, name, REC_HEAD .. "\n" .. table.concat(REC.rows, "\n") .. "\n")
  local took = REC.clock() - t0
  if took >= REC.SLOW and (REC.slowSaid or 0) < 5 then
    REC.slowSaid = (REC.slowSaid or 0) + 1
    vh.log(string.format("%s: saving the ride recording took %.0f ms (%d rows): \"Record rides\" in the menu " ..
      "turns it off", TAG, took, #REC.rows))
  end
  if not good and not REC.failed then
    REC.failed = true
    vh.log(TAG .. ": can't write " .. name .. ": " .. tostring(err))
  end
end

local function recTick(now, dt, pad, throttle, brake)
  if not cfg.record or REC.failed then return end
  if now - (REC.rowAt or -1000) < REC.EVERY_MS then return end
  REC.rowAt = now
  local mode = recMode()
  local p = S.pushed or {p = 0, y = 0, r = 0}
  local row = string.format("%.0f,%.1f,%s,%.2f,%.2f,%.1f,%.2f,%.1f,%.1f,%.2f,%.2f,%.2f,%d,%d,%.2f,%.2f,%.2f,%.2f," ..
    "%s,%s,%.3f,%.3f,%.3f,%.1f,%.1f,%.1f,%.2f,%.1f,%s", now, dt * 1000, mode, S.pos and S.pos.z or 0,
    S.hag or -1,
    S.speed, S.vz, S.pitch / RAD, S.roll / RAD, S.w.p, S.w.y, S.w.r, S.inAir and 1 or 0, S.onAll and 1 or 0,
    throttle, brake, pad and tonumber(pad.ly) or 0, pad and tonumber(pad.lx) or 0,
    S.wh and S.wh.b and string.format("%.2f", S.wh.b) or "", S.pc and string.format("%.1f", S.pc.target / RAD) or "",
    p.p, p.y, p.r, S.prevO and math.atan(S.prevO.F.x, S.prevO.F.y) / RAD or 0, S.pos and S.pos.x or 0,
    S.pos and S.pos.y or 0, GROUND_GAIN, S.pc and S.pc.i or 0,
    S.wh and S.wh.c and string.format("%.2f", S.wh.c) or "")
  if mode ~= "ride" then REC.hot = now + 500 end
  if now <= REC.hot then
    for _, r in ipairs(REC.ring) do REC.rows[#REC.rows + 1] = r end
    REC.ring = {}
    REC.rows[#REC.rows + 1] = row
    REC.dirty = true
    if #REC.rows > REC.MOST + 200 then
      local keepFrom, rows = #REC.rows - REC.MOST, {}
      for i = keepFrom + 1, #REC.rows do rows[#rows + 1] = REC.rows[i] end
      REC.rows = rows
    end
  else
    REC.ring[#REC.ring + 1] = row
    if #REC.ring > REC.RING then table.remove(REC.ring, 1) end
    if REC.dirty and now - REC.wroteAt >= REC.SAVE_MS then recWrite(now) end
  end
end

-- ---- the HUD -------------------------------------------------------------------------------------------------------

local WHITE, DIM, AMBER, GREEN, RED = 0xFFFFFFFF, 0xFFFFFFA0, 0xFFB300FF, 0x6CF08AFF, 0xFF3B30FF
local DIAL = {R = 30, SWEEP = 135 * RAD, styles = {}, made = 0}

-- The lettering is Vice Shift's (Dec 21): Impact (ViceHook's font 1) with a thin dark outline, so it reads over the
-- sky and the road with no box behind it; the outline is deep sea green where Vice Shift's is plum. A style is made
-- once for each size, colour and alignment and kept (ViceHook keeps no more than 256: past 200 the text is plain).
DIAL.OUTLINE = 0x06201CFF
function DIAL.write(text, x, y, size, color, align)
  align = align or 0
  if HAS.styled then
    local key = string.format("%.5f %d %d", size, color, align)
    local st = DIAL.styles[key]
    if st == nil and DIAL.made < 200 then
      DIAL.made = DIAL.made + 1
      st = vh.text_style({size = size, font = 1, color = color, align = align, outline = size * 0.07,
        outline_color = DIAL.OUTLINE}) or false
      DIAL.styles[key] = st
    end
    if st then return vh.draw.text_styled(text, x, y, 0, 0, st) end
  end
  vh.draw.text(text, x, y, size, color, align, 1)
end

-- The menu's lettering, as Vice Shift's: ViceHook's window draws its rows with the mod's own vh.draw.text, so that
-- is stood in for while the window draws and put back straight after: the rows in Impact, the title outlined.
function DIAL.window(...)
  local plain = vh.draw.text
  local function text(t, x, y, size, color, align)
    if t == MENU and HAS.styled then
      if DIAL.title == nil then
        DIAL.title = vh.text_style({size = size * 1.15, font = 1, color = GREEN, gradient = WHITE,
          outline = 0.0018, outline_color = DIAL.OUTLINE}) or false
      end
      if DIAL.title then return vh.draw.text_styled("VICE BIKE", x, y - size * 0.15, 0, 0, DIAL.title) end
    end
    plain(t, x, y - size * 0.02, size, color, align or 0, 1)
  end
  vh.draw.text = text  -- luacheck: ignore 122
  local good, open = pcall(vh.ui.window, ...)
  vh.draw.text = plain  -- luacheck: ignore 122
  if not good then error(open, 0) end
  return open
end
local function geometry()
  local sw, sh = 1920, 1080
  if HAS.screen then
    local w, h = vh.screen()
    if w and h and h > 0 then sw, sh = w, h end
  end
  local ar, k = sw / sh, cfg.hud_scale
  local g = {}
  function g.W(px) return px / 1080 * k / ar end
  function g.H(px) return px / 1080 * k end
  return g
end

-- The balance meter: a small round dial beside the bike (to its right, so the eyes stay on the wheelie), in the
-- look of Vice Shift's panels: a dotted track round a circle (on a dark disc with a faint rim with meter_back),
-- from DOWN at the lower left over the top to OVER at the lower right, red at both ends. On the track sit the
-- green spot (where the bike balances just now) and the needle, a small bright dot: keep the dot in the green.
-- It is kept light: the track (and the disc) is drawn once into a layer, so a frame is that layer, two dots and
-- the metres (four things drawn; the bar it replaces was twelve).
-- The menu window's own colours, as Vice Shift's menu has its own since its Dec 21 look (plum and hot pink): the
-- same window in sea green, the dial's green, so one menu isn't taken for the other ("take inspiration from Vice
-- Shift, but change the colour so there's a known difference between one and the other").
DIAL.MENU = {bg = 0x062420EC, bar = 0x0C4F45FF, accent = 0x1FCF96FF, hot = 0x6CF08A38, box = 0x1F5E55FF,
  dim = 0xC2ECDFFF}
function DIAL.dot(g, x, y, d, c)
  if HAS.gradient then
    vh.draw.gradient(x - g.W(d / 2), y - g.H(d / 2), g.W(d), g.H(d), c, c, false, g.H(d / 2))
  else
    vh.draw.rect(x - g.W(d / 2), y - g.H(d / 2), g.W(d), g.H(d), c)
  end
end
function DIAL.at(g, cx, cy, b)
  local a = b * DIAL.SWEEP
  return cx + g.W(DIAL.R) * math.sin(a), cy - g.H(DIAL.R) * math.cos(a)
end
function DIAL.back(g, cx, cy)
  local d = (DIAL.R + 16) * 2
  local x, y = cx - g.W(d / 2), cy - g.H(d / 2)
  -- (the dark disc only with meter_back: without it the track's dots stand on the game's picture, brighter)
  if not cfg.meter_back then d = 0
  elseif HAS.gradient then
    vh.draw.gradient(x, y, g.W(d), g.H(d), 0x0A0A0ED8, 0x0A0A0E80, false, g.H(d / 2))
    vh.draw.gradient(x, y, g.W(d), g.H(d), 0xFFFFFF30, 0xFFFFFF10, false, g.H(d / 2), g.H(1.5))
  else
    vh.draw.rect(x, y, g.W(d), g.H(d), 0x0A0A0EB0)
  end
  for i = -12, 12 do
    local b = i / 12
    local tx, ty = DIAL.at(g, cx, cy, b)
    DIAL.dot(g, tx, ty, 4, math.abs(b) >= 0.64 and (d > 0 and 0xFF3B30D0 or 0xFF3B30FF) or
      (d > 0 and 0xFFFFFF40 or 0xFFFFFFB0))
  end
end

local function drawBalance(g, now)
  local wh = S.wh
  local cx, cy = cfg.meter_x, cfg.meter_y
  if HAS.layers then
    local w1, h1 = g.W(1), g.H(1)
    if not DIAL.layer or DIAL.w1 ~= w1 or DIAL.h1 ~= h1 or DIAL.x ~= cx or DIAL.y ~= cy or
       DIAL.backed ~= cfg.meter_back then
      DIAL.backed = cfg.meter_back
      local layer = vh.layer_begin(DIAL.layer)
      if layer then
        DIAL.back(g, cx, cy)
        vh.layer_end()
        DIAL.layer, DIAL.w1, DIAL.h1, DIAL.x, DIAL.y = layer, w1, h1, cx, cy
      else
        HAS.layers = false
      end
    end
  end
  if HAS.layers then vh.draw.layer(DIAL.layer, 0, 0) else DIAL.back(g, cx, cy) end
  local spot, half = clamp(wh.c or wh.upC or 0, -0.9, 0.9), wh.half or greenHalf()
  local x, y = DIAL.at(g, cx, cy, spot)
  DIAL.dot(g, x, y, 2 * DIAL.R * math.sin(half * DIAL.SWEEP), cfg.meter_back and 0x6CF08A90 or 0x6CF08AB0)
  local b = clamp(wh.b or wh.upB, -1, 1)
  local c = math.abs(b - spot) < half and WHITE or (math.abs(b) < 0.64 and AMBER or RED)
  if math.abs(b) >= 0.64 and (now // 90) % 2 == 0 then c = WHITE end
  x, y = DIAL.at(g, cx, cy, b)
  DIAL.dot(g, x, y, 10, c)
  local m = math.floor(wh.dist + 0.5)
  if DIAL.m ~= m then DIAL.m, DIAL.text = m, m .. " m" end
  DIAL.write(DIAL.text, cx, cy - g.H(9), g.H(18), WHITE, 1, 2)
end

-- ---- the kickstart -------------------------------------------------------------------------------------------------
-- Getting on a motorbike or a quad, its engine is off and stays off whatever is pressed. The throttle brings up a
-- small dial where the balance meter is, and the left stick is the kick lever (the right one, as it was in 0.6.0,
-- moves the camera with every kick; kick_stick = "right" has it back): taken to one end and then to the
-- other in one quick stroke is a kick (up, then down; the first quick stroke says which way the kick goes, the
-- way back is only the lever coming up again, so it works whichever way up the game gives the stick). How many
-- kicks it takes isn't shown:
-- every time the rider gets on (since 0.9.2: "I don't think it knows if the bike is on or off: just make the
-- kickstart happen every time you get on"), one kick on a bike he has already been on this run, and one to three,
-- at random, on one he hasn't. A slow stroke is no kick. Each kick dips the bike.
-- The mod only asks the game to keep the engine off (VEHICLE::SET_VEHICLE_ENGINE_ON, each frame), so it checks
-- that it does: a bike that drives off on the throttle all the same is given up on, twice and the kickstart is
-- off for the run (and the log says so). Only a bike the rider is seen getting on: never the one he is riding
-- when the mod loads, nor one already rolling. (0.6.1 to 0.9.1 guessed whether a bike was left running from the
-- exit button: the game doesn't say, and the guess was wrong.)
local KICK = {FAR = 0.6, STROKE_MS = 320, MOST = 3, SHOW_MS = 5000, DONE_MS = 900, BOB = 0.5, strikes = 0,
  said = 0, seen = {}, seens = 0}

function KICK.engine(car, on, auto)
  local good, exists = call("ENTITY::DOES_ENTITY_EXIST", car)
  if not (good and exists) then return false end
  -- (the vehicle, running or not, at once, and whether the game may not start it by itself)
  return (call("VEHICLE::SET_VEHICLE_ENGINE_ON", car, on, true, not auto))
end

function KICK.say(text)
  if KICK.said < 80 then
    KICK.said = KICK.said + 1
    vh.log(TAG .. ": kickstart: " .. text)
  end
end

function KICK.arm(car, now)
  S.kick = nil
  if not cfg.kickstart or KICK.off or not S.kind or S.kind == KIND.bicycle then return end
  local v = try("ENTITY::GET_ENTITY_SPEED", car) or 0
  if v > 3 then return end
  -- one kick on a bike already been on this run, one to three at random on a new one
  local known = KICK.seen[car] == true
  if KICK.seens > 24 then KICK.seen, KICK.seens = {}, 0 end
  if not known then KICK.seen[car], KICK.seens = true, KICK.seens + 1 end
  local roll = math.random and math.random() or (now % 997) / 997
  local need = known and 1 or clamp(1 + math.floor(roll * KICK.MOST), 1, KICK.MOST)
  S.kick = {car = car, need = need, done = 0, v0 = v, gasMs = 0, fails = 0}
  KICK.say(string.format("%s takes %d kick%s (%s)", S.name or "the bike", need, need == 1 and "" or "s",
    known and "been on it before" or "a new bike"))
end

-- the kickstart is given up on for this bike (and after the second time for the run): the engine is the game's
function KICK.give(why)
  local k = S.kick
  S.kick = nil
  if k then KICK.engine(k.car, true, true) end
  KICK.strikes = KICK.strikes + 1
  if KICK.strikes >= 2 then KICK.off = true end
  KICK.said = math.min(KICK.said, 79)
  KICK.say(why .. (KICK.off and ": no kickstart again this run" or ": none on this bike"))
end

-- off the bike, or the mod or the kickstart turned off: nothing of the engine is left held. Still sitting on a
-- bike that wasn't started it runs (the game as it comes); got off, it is off and free to start by itself.
function KICK.leave(_)
  local k = S.kick
  S.kick = nil
  if k and not k.startedAt then
    KICK.engine(k.car, S.me ~= nil and try("PED::GET_VEHICLE_PED_IS_USING", S.me, false) == k.car, true)
  end
end

function KICK.kicked(now, car, ms, ry)
  local k = S.kick
  k.done = k.done + 1
  if not S.inAir and S.speed < 3 then
    try("ENTITY::APPLY_FORCE_TO_ENTITY_CENTER_OF_MASS", car, 1, {x = 0.0, y = 0.0, z = -KICK.BOB}, false, false,
      true, false)
  end
  local started = k.done >= k.need
  KICK.say(string.format("kick %d of %d (a stroke of %d ms, to stick %+.2f)%s", k.done, k.need, ms, ry,
    started and ": started" or ""))
  if started then
    KICK.engine(car, true, true)
    k.startedAt, k.word, k.wordUntil = now, "STARTED", now + KICK.DONE_MS
  else
    k.word, k.wordUntil = "AGAIN", now + 700
  end
end

-- each frame on the bike; true while the engine is kept off
function KICK.tick(now, dt, car, pad, throttle)
  local k = S.kick
  if not k then return false end
  if k.startedAt then
    if now - k.startedAt > KICK.DONE_MS then S.kick = nil end
    return false
  end
  -- (turned off in the menu, or no pad to kick with: the game's own start)
  if not cfg.kickstart or not pad then
    KICK.leave(now)
    return false
  end
  if not KICK.engine(car, false, false) then
    k.fails = k.fails + 1
    if k.fails >= 3 then KICK.give("the game didn't take the engine being turned off") end
    return S.kick ~= nil
  end
  if throttle > 0.5 then k.gasMs = k.gasMs + dt * 1000 end
  if k.gasMs > 800 and S.speed > k.v0 + 4 then
    KICK.give(string.format("the engine didn't stay off (%.0f m/s on the throttle)", S.speed))
    return false
  end
  if throttle > 0.2 then k.showUntil = now + KICK.SHOW_MS end
  local shown = (k.showUntil or 0) > now
  local ry = pad[cfg.kick_stick == "right" and "ry" or "ly"]  -- (up is over zero on both sticks)
  ry = type(ry) == "number" and ry or 0
  k.ry = ry
  local side = ry >= KICK.FAR and 1 or (ry <= -KICK.FAR and -1 or 0)
  if not shown then
    k.side = nil  -- (where the stick was before the dial came up is nothing to it: that was the camera)
  elseif side ~= 0 then
    if k.side and side ~= k.side and (k.dir == nil or side == k.dir) then
      local ms = now - k.leftAt
      if ms <= KICK.STROKE_MS then
        k.dir = side
        KICK.kicked(now, car, ms, ry)
      else
        k.word, k.wordUntil = "HARDER", now + 700
      end
    end
    k.showUntil = now + KICK.SHOW_MS
    k.side, k.leftAt = side, now
  end
  return not k.startedAt
end

-- Which way the stick has to go next: 1 up, -1 down, 0 nowhere (it has started). The end the stroke starts from,
-- then the other: up and then down, unless the first kick went the other way.
function KICK.way(k)
  if k.startedAt then return 0 end
  local down = k.dir or -1
  return k.side == -down and down or -down
end

-- The dial has no words ("make it so there's no text, and in the middle the L3 with the direction it has to be
-- moved"): the lever's way as an arc of dots down its right side, the lever a bright dot on it, and in the middle the
-- stick, a ring marked L3, with an arrow over it (up) or under it (down). Red for a moment: too slow, no kick. The
-- arrow back up: another kick. Green: started.
function KICK.draw(g, now)
  local k = S.kick
  if not k or not ((k.showUntil or 0) > now or k.startedAt) then return end
  local cx, cy = cfg.meter_x, cfg.meter_y
  for i = 0, 8 do
    local x, y = DIAL.at(g, cx, cy, 0.1 + 0.1 * i)
    DIAL.dot(g, x, y, 4, 0xFFFFFFB0)
  end
  local slow = (k.wordUntil or 0) > now and k.word == "HARDER"
  local color = k.startedAt and GREEN or slow and RED or WHITE
  local x, y = DIAL.at(g, cx, cy, 0.5 - 0.4 * clamp(k.ry or 0, -1, 1))
  DIAL.dot(g, x, y, 11, color)
  -- the stick, a little left of the middle, clear of the arc
  local sx = cx - g.W(8)
  if HAS.gradient then
    local function ring(d, line, c)
      vh.draw.gradient(sx - g.W(d / 2), cy - g.H(d / 2), g.W(d), g.H(d), c, c, false, g.H(d / 2), g.H(line))
    end
    ring(28, 4, DIAL.OUTLINE)
    ring(26, 2, color)
  end
  DIAL.write(cfg.kick_stick == "right" and "R3" or "L3", sx, cy - g.H(6.5), g.H(13), color, 1, 2)
  local way = KICK.way(k)
  if way ~= 0 then
    local function arrow(half, from, to, c)
      vh.draw.poly({sx - g.W(half), cy - way * g.H(from), sx + g.W(half), cy - way * g.H(from),
        sx, cy - way * g.H(to)}, c)
    end
    arrow(9.5, 16.5, 29.5, DIAL.OUTLINE)
    arrow(7, 18, 27, color)
  end
end

local function drawHopCharge(g)
  local w, h = 160, 6
  local x, y = 0.5 - g.W(w) / 2, 0.86
  vh.draw.rect(x, y, g.W(w), g.H(h), 0x0A0A0EB0)
  vh.draw.rect(x, y, g.W(w * (S.hop.charge or 0)), g.H(h), (S.hop.charge or 0) >= 1 and GREEN or WHITE)
end

-- The trick score: small, under the dial (right of the bike, not across it), on no background of its own: the
-- points in white, the multiplier in green beside them, the time left to land the next trick as a thin green
-- line, and the tricks' names in one dim line under it.
local function drawCombo(g, now)
  local c = S.combo
  local live = c and c.mult > 0
  local sh = not live and S.shown and now < S.shown.untilAt and S.shown or nil
  if not live and not sh then return end
  local w, h = 190, 40
  local cx, y = cfg.meter_x, cfg.meter_y + g.H(DIAL.R + 24)
  if live then
    DIAL.write(tostring(math.floor(c.pts + 0.5)), cx - g.W(5), y + g.H(7), g.H(26), WHITE, 2, 2)
    DIAL.write("x" .. c.mult, cx + g.W(5), y + g.H(10), g.H(22), GREEN, 0, 2)
    if not S.wh and not S.air and c.grace < COMBO_GRACE then
      local lw = w * c.grace / COMBO_GRACE
      vh.draw.rect(cx - g.W(lw / 2), y + g.H(h - 4), g.W(lw), g.H(2), GREEN)
    end
    local from = math.max(1, #c.list - 2)
    DIAL.write((from > 1 and "... + " or "") .. table.concat(c.list, " + ", from), cx, y + g.H(h + 5), g.H(14),
      DIM, 1, 3)
  elseif sh.kind == "bank" then
    DIAL.write(tostring(sh.total), cx, y + g.H(7), g.H(26), WHITE, 1, 2)
    local word = sh.word
    if sh.best then word = word == "" and "NEW BEST" or (word .. "  NEW BEST") end
    if word ~= "" then DIAL.write(word, cx, y + g.H(h + 5), g.H(14), GREEN, 1, 3) end
  else
    DIAL.write(sh.word, cx, y + g.H(8), g.H(24), RED, 1, 2)
  end
end

local function hud(now)
  if not HAS.draw then return end
  local g = geometry()
  if cfg.hud and S.wh and (S.wh.b or S.wh.upB) then drawBalance(g, now) end
  if cfg.hud and S.hop and (S.hop.charge or 0) > 0.05 then drawHopCharge(g) end
  if cfg.score then drawCombo(g, now) end
  if S.kick then KICK.draw(g, now) end
end

-- ---- the bike: setting up, and each frame -------------------------------------------------------------------------

local function setUp(car, me)
  local key = vh.model_key and vh.model_key(car)
  local name = key and vh.model_name and vh.model_name(key)
  S.name = name
  local found = vh.store.get("bikes2", {})
  local how = "by name"
  local bike = name and MOTORBIKES[name] == true
  if not bike and try("PED::IS_PED_ON_ANY_BIKE", me) == true then bike, how = true, "the game says so" end
  if not bike and name and type(found) == "table" and found[name] == true then bike, how = true, "by its lean" end
  S.look = nil
  -- Whatever the game calls a bike is one here: every motorbike, and a quad the lists don't know rides as a
  -- motorbike (the game has no native that tells them apart; quad_models in config.lua adds a name).
  local kind
  if name and NOT_BIKES[name] then kind = nil
  elseif name and QUADS[name] then kind = KIND.quad
  elseif name and BICYCLES[name] then kind = KIND.bicycle
  elseif bike then kind = KIND.motorbike end
  S.kind = kind
  S.skip = kind == nil or (name and SKIP[name]) == true
  S.wh, S.lift, S.setDown, S.hop, S.hopPush, S.air, S.landing, S.loopOut = nil, nil, nil, nil, nil, nil, nil, nil
  S.fakie = nil
  S.prevO, S.w, S.vz, S.airSince = nil, {p = 0, y = 0, r = 0}, 0, nil
  S.gain, S.sign, S.neg, S.learnt = {p = 3.0, y = 3.0, r = 3.0}, {p = 1, y = 1, r = 1}, {}, false
  S.pcWas = false
  S.pc, S.pcUsed, S.hag, S.restHag, S.quietUntil, S.whEndAt, S.hopAt = nil, false, nil, nil, 0, nil, nil
  local hg = vh.store.get("hop", {})
  S.hopGain = type(hg) == "table" and name and type(hg[name]) == "number" and clamp(hg[name], 0.6, 1.6) or 1.0
  S.ready = true
  if S.skip then
    if kind then vh.log(string.format("%s: %s, left alone (skip_models)", TAG, name or "unknown model")) end
    return
  end
  vh.log(string.format("%s: %s, %s%s", TAG, name or "unknown model", kind.name,
    kind == KIND.motorbike and " (" .. how .. ")" or ""))
end

-- A vehicle the mod took for no bike is looked at again as it is ridden. The game may say "bike" once the rider is
-- seated. And a two-wheeler leans into its turns with both wheels down: leant over 20 degrees both ways, a third of
-- a second each, while it turns as hard as that lean means and always the way it leans, it is a motorbike from
-- then on (kept in store.json). A car is none of that: it has doors, and when it stands at such an angle it is on
-- a slope, where it turns any way or not at all. (0.3.2 to 0.5.0 asked only for the lean, and took an Elegy.)
local function lookAgain(car, me, now, dt)
  local l = S.look
  if not l then
    l = {at = now, left = 0, right = 0, same = 0, other = 0}
    local model = try("ENTITY::GET_ENTITY_MODEL", car)
    local seats = model and try("VEHICLE::GET_VEHICLE_MODEL_NUMBER_OF_SEATS", model)
    local doors = try("VEHICLE::GET_NUMBER_OF_VEHICLE_DOORS", car)
    l.never = (type(seats) == "number" and seats > 2) or (type(doors) == "number" and doors > 0)
    S.look = l
  end
  if l.never then return false end
  if now - l.at >= 500 then
    l.at = now
    if try("PED::IS_PED_ON_ANY_BIKE", me) == true then
      if S.name then MOTORBIKES[S.name] = true end
      return true
    end
  end
  local _, F, R = orient(car)
  if not F then return false end
  local roll, pitch = math.asin(clamp(-R.z, -1, 1)), math.asin(clamp(F.z, -1, 1))
  local hdg = math.atan(F.x, F.y)
  local turn = 0
  if l.hdg and dt > 0 then
    local d = hdg - l.hdg
    if d > math.pi then d = d - 2 * math.pi elseif d < -math.pi then d = d + 2 * math.pi end
    turn = d / dt
  end
  l.hdg = hdg
  local speed = try("ENTITY::GET_ENTITY_SPEED", car) or 0
  local down = try("VEHICLE::IS_VEHICLE_ON_ALL_WHEELS", car) == true and try("ENTITY::IS_ENTITY_IN_AIR", car) ~= true
  if down and speed > 5 and math.abs(pitch) < 20 * RAD and math.abs(roll) > 20 * RAD and math.abs(roll) < 55 * RAD then
    if speed * math.abs(turn) >= 0.4 * G * math.tan(math.abs(roll)) then
      if roll > 0 then l.right = l.right + dt else l.left = l.left + dt end
      if roll * turn > 0 then l.same = l.same + dt else l.other = l.other + dt end
    else
      l.flat = (l.flat or 0) + dt  -- at that angle and not turning for it: a slope
    end
  end
  -- two seconds on a slope, or turning now with the lean and now against it: no bike
  if (l.flat or 0) > 2 or math.min(l.same, l.other) > 0.3 then
    l.never = true
    return false
  end
  if l.left < 0.33 or l.right < 0.33 then return false end
  if S.name then
    MOTORBIKES[S.name] = true
    local found = vh.store.get("bikes2", {})
    if type(found) ~= "table" then found = {} end
    found[S.name] = true
    vh.store.set("bikes2", found)
  end
  vh.log(string.format("%s: %s leans into its turns like a motorbike: taken for one from now on (skip_models in " ..
    "config.lua if it isn't)", TAG, S.name or "this vehicle"))
  return true
end

local function readPad()
  local pad = HAS.pad and vh.pad() or nil
  local held, pressed = {}, {}
  for b in pairs(PAD_READ) do
    local d = pad and pad[b] == true or false
    held[b] = d
    pressed[b] = d and not S.btn[b]
    S.btn[b] = d
  end
  return pad, held, pressed
end

local function debugLine(now)
  if not cfg.debug or now - S.dbgAt < 100 then return end
  S.dbgAt = now
  vh.log(string.format("%s debug: v %.1f vz %.1f pitch %.1f roll %.1f w %.2f/%.2f/%.2f gain %.1f/%.1f/%.1f air %s " ..
    "all %s wh %s b %s", TAG, S.speed, S.vz, S.pitch / RAD, S.roll / RAD, S.w.p, S.w.y, S.w.r,
    S.gain.p, S.gain.y, S.gain.r, tostring(S.inAir), tostring(S.onAll), S.wh and S.wh.kind or "-",
    S.wh and S.wh.b and string.format("%.2f", S.wh.b) or "-"))
end

local function motion(car, now, dt)
  local pos, F, R, U = orient(car)
  if not pos then return false end
  local speed = try("ENTITY::GET_ENTITY_SPEED", car) or 0
  if speed ~= speed or speed < 0 then speed = 0 end
  S.speed = speed
  local wWas = S.w
  if S.prevO and dt > 0 then
    local o = S.prevO
    local d = turned(o.F, o.R, o.U, F, R, U)
    S.w = {p = d.p / dt, y = d.y / dt, r = d.r / dt}
    local mx, my, mz = pos.x - o.pos.x, pos.y - o.pos.y, pos.z - o.pos.z
    local k = math.min(1, dt * 12)
    S.vx = S.vx + (mx / dt - S.vx) * k
    S.vy = S.vy + (my / dt - S.vy) * k
    S.vz = S.vz + (mz / dt - S.vz) * math.min(1, dt * 25)
    -- a jump in place far beyond the bike's speed: a respawn or a teleport, nothing to measure from
    if math.sqrt(mx * mx + my * my + mz * mz) > 6 + 2 * speed * dt then
      S.w, S.vx, S.vy, S.vz, wWas = {p = 0, y = 0, r = 0}, 0, 0, 0, nil
      S.air, S.wh = nil, nil
    end
  else
    S.w, wWas = {p = 0, y = 0, r = 0}, nil
  end
  S.prevO = {pos = pos, F = F, R = R, U = U}
  S.pos, S.F, S.R, S.U = pos, F, R, U
  S.pitch = math.asin(clamp(F.z, -1, 1))
  S.roll = math.asin(clamp(-R.z, -1, 1))
  local fl = math.sqrt(F.x * F.x + F.y * F.y)
  local hv = math.sqrt(S.vx * S.vx + S.vy * S.vy)
  S.reversing = hv > 0.7 and fl > 0.1 and (S.vx * F.x + S.vy * F.y) / (hv * fl) < -0.3
  local air = try("ENTITY::IS_ENTITY_IN_AIR", car)
  local hag = try("ENTITY::GET_ENTITY_HEIGHT_ABOVE_GROUND", car, false)
  S.hag = type(hag) == "number" and hag == hag and hag > -50 and hag < 2000 and hag or nil
  if air == nil then air = S.hag ~= nil and S.hag > (S.restHag or 0.6) + 1.0 end
  S.onAll = try("VEHICLE::IS_VEHICLE_ON_ALL_WHEELS", car) ~= false
  -- the height the game gives for the bike standing on its wheels: heights in the air are over this
  if S.hag and S.onAll and not air and math.abs(S.pitch) < 5 * RAD and math.abs(S.vz) < 0.5 then
    S.restHag = S.restHag and S.restHag + (S.hag - S.restHag) * 0.1 or S.hag
  end
  if air and not S.inAir then S.airSince = now end
  if not air and S.inAir then S.groundSince = now end
  S.airWas = S.inAir
  S.inAir = air == true
  pushCheck(car, wWas, now)
  return true
end

local function hello(now)
  if S.plugin ~= nil or now - S.helloAt <= 2000 then return end
  S.hellos, S.helloAt = S.hellos + 1, now
  vh.emit("vicebike:hello", {})
  if S.hellos >= 15 then
    S.plugin = false
    vh.log(TAG .. ": ViceBike.asi didn't answer: the hop button still does its usual job too. Everything else " ..
      "works without it.")
  end
end

local function pausedNow(now)
  if not HAS.game_time then return false end
  local gt = vh.game_time()
  if type(gt) ~= "number" then return false end
  if gt ~= S.gameTime then
    if S.gameTime then S.gameTimeMoves = math.min(S.gameTimeMoves + 1, 10) end
    S.gameTime, S.gameTimeAt = gt, now
  end
  return S.gameTimeMoves >= 3 and now - S.gameTimeAt > 150
end

local function leave(now)
  -- (first of all: with no bike the mod keeps no button from the game, the open menu's neither. Up to 0.5.2 the
  -- mod turned off in its menu left the D-pad and the face buttons kept from the game until it was turned on again)
  KICK.leave(now)
  S.ready = false
  release(S.car, now)
  if S.combo then comboBank(now) end
  S.wh, S.air, S.lift, S.setDown, S.hop, S.hopPush, S.landing, S.loopOut = nil, nil, nil, nil, nil, nil, nil, nil
  S.fakie = nil
  S.pc, S.pushed = nil, nil
  recWrite(now)
end

local function tick(now, dt)
  local paused = pausedNow(now)
  if paused ~= S.paused then
    S.paused = paused
    if paused then release(S.car, now) end
  end
  if paused then return end
  hello(now)
  if now - S.aliveAt >= 500 then
    S.aliveAt = now
    vh.emit("vicebike:alive", {version = VERSION, on = cfg.mod_on, has = cfg.mod_on and S.ready and not S.skip})
  end
  if not cfg.mod_on then
    if S.ready then leave(now) end
    return
  end
  local me = vh.native("PLAYER::PLAYER_PED_ID")
  S.me = me
  local car = me and vh.native("PED::GET_VEHICLE_PED_IS_USING", me, false)
  if car ~= S.car then
    -- off the bike in the middle of a trick or a wheelie: a bail
    local a = S.air
    local trying = a and (math.abs(a.p) > 1.5 or math.abs(a.y) > 1.5 or math.abs(a.r) > 1.5)
    if S.car and (S.combo or trying) and (a or S.wh or S.landing) then comboLose(now, "BAIL", trying) end
    leave(now)
    S.car = car
    S.fresh = car ~= nil and S.onFoot == true  -- (seen getting on it: the kickstart's bike)
  end
  if not car then
    S.onFoot = true
    return
  end
  local driving = try("VEHICLE::GET_PED_IN_VEHICLE_SEAT", car, -1) == me
  if not driving then
    if S.ready then leave(now) end
    return
  end
  if not S.ready then setUp(car, me) end
  if S.skip then
    S.fresh = false
    release(car, now)
    if not S.kind and not (S.name and (NOT_BIKES[S.name] or SKIP[S.name])) and lookAgain(car, me, now, dt) then
      S.ready = false
    end
    return
  end
  if not motion(car, now, dt) then return end

  local pad, held = readPad()
  local throttle, brake = pedals(pad)
  S.throttle = throttle
  -- the kickstart: until the engine is kicked into life there are no wheelies and no hops, and nothing
  -- is kept from the game: only the kick's dial
  if S.fresh then
    S.fresh = false
    KICK.arm(car, now)
  end
  if KICK.tick(now, dt, car, pad, throttle) then
    if S.plugin then sendState(now, 0, 0) end
    S.wh, S.lift, S.hop = nil, nil, nil
    hud(now)
    return
  end
  local hopBtn = S.kind == KIND.bicycle and cfg.pad_hop_bicycle or cfg.pad_hop
  -- the hop on R3 is the game's look-back camera too: kept from it while the hop is on (also where ViceBike.asi
  -- can't keep R3 from the game: "when you bunny hop, it's not looking backwards")
  if cfg.hop and hopBtn == "rs" then
    try("PAD::DISABLE_CONTROL_ACTION", 0, WH.LOOK_BEHIND, true)
  end
  local hopDown = cfg.hop and ((hopBtn ~= "" and held[hopBtn]) or S.keyHop) or false
  local hopWas = S.hopWas or false
  S.hopWas = hopDown

  if S.plugin then sendState(now, 0, hideMask()) end

  -- the air: a jump starts on leaving the ground, and lands on touching it again
  S.pcUsed = false
  if S.inAir and not S.air then airStart(now, pad) end
  if S.air and not S.inAir then airLand(now) end
  if S.knockUntil and now >= S.knockUntil and not S.air then
    S.knockUntil = nil
    knockOff(me, false)
  end
  hopTick(now, car, hopDown, hopWas, cfg.hop and cfg.hop_flick and hopFlick(now, stickY(pad)) or nil)
  if S.air then airTick(now, dt, car, pad, held) end
  if not afterWheelie(now, dt, car) and (not S.air or S.wh) then
    if S.landing and (now >= S.landing.untilAt or S.wh) then S.landing = nil end
    -- a clean landing held upright for a moment (two-wheelers)
    if S.landing and not S.fakie then steer(car, {r = clamp(-S.roll * 4, -3, 3)}, dt, 14, 0.14) end
    if not AIR.fakie(now, dt, car) then wheelieTick(now, dt, car, pad, throttle, brake) end
  end
  if not S.pcUsed then S.pc = nil end
  S.pcWas = S.pcUsed

  -- the combo waits on the ground for the next trick
  local c = S.combo
  if c and not S.air and not S.wh and not S.fakie then
    c.grace = c.grace - dt
    if c.grace <= 0 then comboBank(now) end
  end
  if S.shown and now >= S.shown.untilAt then S.shown = nil end
  -- upside down on the ground: a bail
  if c and not S.air and S.U and S.U.z < 0.2 and S.speed < 3 then comboLose(now, "BAIL") end

  hud(now)
  debugLine(now)
  recTick(now, dt, pad, throttle, brake)
end

-- ---- the menu ------------------------------------------------------------------------------------------------------

local STEPS = {
  wheelie_difficulty = 1,
  hop_height = 0.1,
  hop_height_bicycle = 0.1, hop_height_quad = 0.1, flip_speed = 10, spin_speed = 10, roll_speed = 10,
}
local DIMC, HEADC = 0xB0B0B8FF, 0xFFD060FF

local function keep(key, value)
  cfg[key] = value
  local m = vh.store.get("menu", {})
  if type(m) ~= "table" then m = {} end
  m[key] = value
  vh.store.set("menu", m)
end

local function slider(key, label)
  local r = RANGES[key]
  local v = vh.ui.slider(label, cfg[key], r[1], r[2], STEPS[key])
  if math.abs(v - cfg[key]) > 1e-6 then
    keep(key, tonumber(string.format("%.3f", v)))
    return true
  end
  return false
end
local function checkbox(key, label)
  local v = vh.ui.checkbox(label, cfg[key])
  if v ~= cfg[key] then keep(key, v) return true end
  return false
end

local function statusLine()
  if not S.kind and not S.car then return "Get on a bike, a quad or a bicycle" end
  if S.plugin == false then return "No ViceBike.asi: the hop button does its usual job too" end
  if S.plugin and not S.hooked then return "ViceBike.asi can't keep the hop button: it does its usual job too" end
  return "Best combo: " .. S.best
end

local function menu()
  local reset, tinted = false, 0
  if HAS.tint then
    for name, c in pairs(DIAL.MENU) do
      vh.ui.push_color(name, c)
      tinted = tinted + 1
    end
  end
  local open = DIAL.window(MENU, 0.04, 0.02, 0.27, function()
    -- ViceHook keeps a window's cursor where it was left; a row that can't be stood on moves it to the next that can.
    -- So the first frame of each opening has only the top row and empty rows under it: the cursor is on the top row.
    if S.menuTop then
      S.menuTop = false
      vh.ui.checkbox("Vice Bike (everything)", cfg.mod_on)
      for _ = 1, 24 do vh.ui.label("") end
      return
    end
    local all = vh.ui.checkbox("Vice Bike (everything)", cfg.mod_on)
    if all ~= cfg.mod_on then
      keep("mod_on", all)
      vh.notify(all and "Vice Bike ON" or "Vice Bike OFF: the game as it comes")
    end
    if not cfg.mod_on then
      if vh.ui.button("Close") then S.closeMenu = true end
      return
    end
    vh.ui.label(statusLine(), DIMC)
    local height = S.kind == KIND.bicycle and "hop_height_bicycle" or S.kind == KIND.quad and "hop_height_quad"
      or "hop_height"
    vh.ui.label("WHEELIES", HEADC)
    -- the game's own wheelie with the dial as a guide, or the wheelie the mod carries (and then its settings)
    checkbox("wheelie_guide", "Game's own wheelie, the dial as a guide")
    if not cfg.wheelie_guide then
      checkbox("wheelie_assist", "Wheelie: throttle + stick back")
      checkbox("stoppie_assist", "Stoppie: brake + stick forward")
      -- one difficulty, harder upwards like any other: the help and the needle's liveliness both come from it
      if slider("wheelie_difficulty", "Wheelie difficulty (1 - 10)") then
        cfg.wheelie_difficulty = math.floor(cfg.wheelie_difficulty + 0.5)
        applyLevel(cfg)
      end
      vh.ui.label("   " .. cfg.wheelie_difficulty .. " of 10: " .. LEVEL_NAME[cfg.wheelie_difficulty] ..
        " (higher is harder)", DIMC)
      checkbox("loop_out", "Too far back flips you off")
    end
    vh.ui.label("HOPS AND AIR TRICKS", HEADC)
    checkbox("hop", "Bunny hop (" .. (cfg.hop_flick and "stick flick or " or "") ..
      (PAD_NAME[S.kind == KIND.bicycle and cfg.pad_hop_bicycle or cfg.pad_hop] or "no button") .. ")")
    slider(height, "Hop height (m)")
    checkbox("air_control", "Flips and spins in the air")
    if cfg.air_control then
      slider("flip_speed", "Flip speed")
      slider("spin_speed", "Spin speed")
      checkbox("air_assist", "Level the bike before it lands")
    end
    checkbox("landing_assist", "Steady the bike as it lands")
    checkbox("ride_backwards", "Land a 180 and ride it out backwards")
    checkbox("stay_on", "Stay on through hard landings")
    vh.ui.label("ENGINE", HEADC)
    checkbox("kickstart", "Kickstart: engine off until kicked (R2, then " ..
      (cfg.kick_stick == "right" and "right" or "left") .. " stick)")
    vh.ui.separator()
    checkbox("score", "Show trick score")
    checkbox("hud", "Show the balance dial")
    checkbox("record", "Record rides (for tuning)")
    if vh.ui.button("Reset all settings") then
      vh.store.delete("menu")
      cfg = loadConfig()
      reset = true
      vh.notify(TAG .. ": every setting is back at its default")
    end
    if vh.ui.button("Close (" .. (cfg.key_menu ~= "" and cfg.key_menu or "Esc") .. ")") then S.closeMenu = true end
  end)
  if tinted > 0 then vh.ui.pop_color(tinted) end
  if reset then S.ready = false end
  if not open or S.closeMenu then
    S.menuOpen, S.closeMenu = false, false
    vh.ui.focus(nil)
  end
end

-- F11 and R1 + D-pad down: nothing of Vice Shift's (F12, L3 + R3), so each mod's menu has keys of its own.
local function toggleMenu()
  if not HAS.ui then return vh.notify(TAG .. ": this ViceHook has no in-game windows (needs 0.12 or newer)") end
  S.menuOpen = not S.menuOpen
  S.menuTop = S.menuOpen  -- the cursor starts on the top row every time
  vh.ui.focus(S.menuOpen and MENU or nil)
end

local PAD_MENU_MS = 500
local function padMenu(now)
  local combo = cfg.menu_combo
  local pad = combo and HAS.pad and not S.paused and vh.pad() or nil
  local all = pad ~= nil
  if pad then for _, b in ipairs(combo) do all = all and pad[b] == true end end
  if all then
    S.menuHeld = S.menuHeld or now
    if not S.menuDone and now - S.menuHeld >= PAD_MENU_MS then
      S.menuDone = true
      toggleMenu()
    end
  else
    S.menuHeld, S.menuDone = nil, false
  end
end

-- ---- keys, events, the frame ---------------------------------------------------------------------------------------

-- The time since the last tick. The game draws frames the mod isn't run on (Vice Shift's recordings: one in twenty,
-- one in three at times), and the game's frame time is only the last frame's: so the frames since the last tick are
-- counted by the game's timer, and the tick is that many frame times long. Turning speeds are worked out over this.
local function frameDt(now)
  local step = clamp(((S.lastNow and now - S.lastNow) or 16) / 1000, 0.001, 0.1)
  S.lastNow = now
  local ft = try("MISC::GET_FRAME_TIME")
  ft = type(ft) == "number" and ft == ft and ft > 0.002 and ft < 0.25 and ft or nil
  local gt = HAS.game_time and vh.game_time() or nil
  local gms = type(gt) == "number" and type(S.lastGt) == "number" and gt - S.lastGt or nil
  S.lastGt = gt
  if gms and (gms <= 2 or gms >= 250) then gms = nil end
  if ft and gms then
    local frames = math.max(1, math.floor(gms / (ft * 1000) + 0.5))
    if frames <= 6 then return ft * frames end
    return step
  end
  return ft or (gms and gms / 1000) or step
end

local function bind(key, label, fn)
  if type(key) ~= "string" or key == "" then return end
  local good, err = pcall(vh.hotkey, key, fn)
  if not good then vh.log(TAG .. ": can't use key " .. key .. " for " .. label .. ": " .. tostring(err)) end
end
bind(cfg.key_menu, "the menu", toggleMenu)

local function keyHeld(key)
  if key == "" or not vh.key_down then return false end
  local good, d = pcall(vh.key_down, key)
  return good and d == true
end

vh.on("menu_opened", function() S.viceMenu = true end)
vh.on("menu_closed", function() S.viceMenu = false end)
vh.on("vicebike:plugin", function(_, v)
  local info = type(v) == "table" and v or {}
  local first = S.plugin ~= true
  S.plugin, S.hooked = true, info.hooked == true
  if first then
    vh.log(TAG .. ": ViceBike.asi" .. (type(info.build) == "string" and " " .. info.build or "") ..
      " is there" .. (S.hooked and ": the mod's buttons are kept from the game" or ", but it can't keep the buttons"))
    if (tonumber(info.version) or 1) < PLUGIN_PROTOCOL then
      vh.log(TAG .. ": ViceBike.asi is older than this mod knows: install the whole of this Vice Bike")
    end
  end
end)

vh.on_frame(function()
  if S.failed then return end
  local now = vh.ticks()
  local dt = frameDt(now)
  S.keyHop = keyHeld(cfg.key_hop)
  local good, err = pcall(padMenu, now)
  if good then good, err = pcall(tick, now, dt) end
  if good and S.menuOpen then good, err = pcall(menu) end
  if not good then
    S.failed = true
    pcall(release, S.car, now)
    if S.menuOpen then pcall(vh.ui.focus, nil) end
    vh.log(TAG .. ": stopped after an error: " .. tostring(err))
    vh.notify(TAG .. " stopped after an error (see ViceHook.log). Save config.lua to start it again.")
  end
end)

vh.on_unload(function()
  pcall(release, S.car)
  if S.menuOpen then pcall(vh.ui.focus, nil) end
end)

-- What the mod is doing, for other mods (and the offline tests): a copy, so nothing can change it from outside.
vh.exports.state = function()
  local c = S.combo
  return {
    kind = S.kind and S.kind.name,
    wheelie = S.wh and S.wh.kind, needle = S.wh and S.wh.b, distance = S.wh and S.wh.dist,
    air = S.air ~= nil, hop = S.hop and S.hop.charge, gain = {p = S.gain.p, y = S.gain.y, r = S.gain.r},
    sign = {p = S.sign.p, y = S.sign.y, r = S.sign.r}, latch = S.air and S.air.latch or false,
    target = S.pc and S.pc.target, hold = S.wh and S.wh.hold, spot = S.wh and S.wh.c,
    weight = S.wh and S.wh.weight, hopGain = S.hopGain, groundGain = GROUND_GAIN,
    combo = c and {points = c.pts, mult = c.mult, tricks = table.concat(c.list, " + ")},
    shown = S.shown and {kind = S.shown.kind, total = S.shown.total, word = S.shown.word}, best = S.best,
    level = cfg.wheelie_difficulty, assist = cfg.balance_assist, difficulty = cfg.balance_difficulty,
    guide = cfg.wheelie_guide, ideal = S.wh and S.wh.mid, dial = S.wh and (S.wh.b or S.wh.upB),
    kick = S.kick and {need = S.kick.need, done = S.kick.done, started = S.kick.startedAt ~= nil,
      shown = (S.kick.showUntil or 0) > vh.ticks(), word = S.kick.word},
  }
end

S.helloAt = vh.ticks()
vh.emit("vicebike:hello", {})
vh.emit("vicebike:alive", {version = VERSION, on = cfg.mod_on})
vh.log(string.format("%s %s loaded: hop on %s (bicycles %s), %s opens the menu", TAG, VERSION,
  PAD_NAME[cfg.pad_hop] or "no button", PAD_NAME[cfg.pad_hop_bicycle] or "no button",
  cfg.key_menu ~= "" and cfg.key_menu or "no key"))

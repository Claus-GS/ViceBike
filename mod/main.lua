-- Vice Wheelie: balance wheelies and stoppies, with a small round dial, for motorbikes, quads and bicycles in GTA VI
-- story mode. https://github.com/Claus-GS/ViceWheelie (MIT licence)
--
-- A ViceHook Lua mod (it runs under ViceLua or ViceMenu). It stands by itself: it needs no other mod and shares
-- nothing with one. A small native plugin of its own, ViceWheelie.asi, comes with it and only keeps the
-- open menu's buttons (and a hop button, if config.lua sets one) from the game; everything works without it, and
-- then those buttons do their usual job too.
--
-- What it does:
--   * Wheelies and stoppies with a balance dial, as in a skating game's manual. Once the front is up the mod holds
--     the bike at the angle the needle says; keep the needle on the green spot with the throttle, the brake and the
--     left stick. The spot goes with the speed, and the needle gets livelier the longer the wheelie lasts. Off the
--     back end the bike loops out; off the front end the front comes down. A stoppie is the same the other way round.
--   * Or the game's own wheelie with the dial as a guide (wheelie_guide): the mod pushes nothing, the needle is the
--     bike's real angle and the green is the best angle for the speed.
--   * A bunny hop: the left stick flicked from its bottom to its top. At a ramp's lip for more air. (On the keyboard a
--     key, and config.lua can give it a button too: hold to preload, let go to pop, from a wheelie as well.)
--   * All of it but the kickstart on the keyboard: two keys lean the rider back and forward (the section "keyboard").
--   * A kickstart: the engine of a motorbike or a quad the rider gets on is off until it is kicked over, the left
--     stick taken from its top to its bottom in one quick stroke. A switch in the menu.
--
-- How it moves the bike. GTA VI has no natives for a bike's wheelie or its rider's lean that a script can set, and
-- setting an entity's speed fights the physics. What works is an impulse (APPLY_FORCE_TO_ENTITY, kind 1, scaled by the
-- vehicle's mass): two equal and opposite pushes at either end of the bike turn it without moving it. The mod measures
-- how fast the bike turns from where its nose and its top point frame by frame, and pushes it towards the angle the
-- needle asks for. A hop is one push straight up. In the air the bike is the game's.

local VERSION = "1.5.1"
local TAG = "Vice Wheelie"
local MENU = "Vice Wheelie " .. VERSION
local PLUGIN_PROTOCOL = 2   -- what ViceWheelie.asi says in "vicewheelie:plugin"

-- Out of the way of the game's own screens, and the mod's notes (the section "the game's own screens" below).
local SHY = {}

-- ---- settings ----------------------------------------------------------------------------------------------------

local DEFAULTS = {
  mod_on = true,
  wheelie_guide = false, wheelie_assist = true, stoppie_assist = true, wheelie_difficulty = 5,
  balance_difficulty = 1.0, balance_assist = 30, balance_point = 32, balance_point_bicycle = 32,
  balance_point_quad = 30, loop_out = true, soft_set_down = true,
  hop = true, hop_flick = true,
  pad_hop = "", pad_hop_bicycle = "", key_hop = "B", hop_height = 1.1, hop_height_bicycle = 1.0,
  hop_height_quad = 0.7,
  kickstart = true,
  hud = true, readout = true, hud_scale = 1.0, meter_x = 0.61, meter_y = 0.58, meter_back = false,
  key_lean_back = "Z", key_lean_forward = "T",
  pad_menu = "rb+down", key_menu = "F11", invert_stick = false,
  skip_models = {}, quad_models = {}, bike_models = {}, record = false, debug = false,
}
local RANGES = {
  balance_point = {26, 60}, balance_point_bicycle = {26, 60}, balance_point_quad = {26, 55},
  wheelie_difficulty = {1, 10}, balance_difficulty = {0.3, 2.5}, balance_assist = {0, 100},
  hop_height = {0.2, 2.5}, hop_height_bicycle = {0.2, 2.5}, hop_height_quad = {0.2, 2.5},
  hud_scale = {0.5, 2}, meter_x = {0.05, 0.95}, meter_y = {0.05, 0.95},
}
-- what the menu changes (kept in store.json's "menu")
local MENU_KEYS = {
  mod_on = true,
  wheelie_guide = true, wheelie_assist = true, stoppie_assist = true, wheelie_difficulty = true, loop_out = true,
  hop = true, hop_height = true, hop_height_bicycle = true, hop_height_quad = true,
  kickstart = true, hud = true, readout = true,
}

-- SDL_GamepadButton numbers (what ViceWheelie.asi's "hide" bits are), the buttons vh.pad() reads, and their names
local SDL_BUTTON = {a = 0, b = 1, x = 2, y = 3, back = 4, start = 6, ls = 7, rs = 8, lb = 9, rb = 10, up = 11,
  down = 12, left = 13, right = 14}
local PAD_READ = {a = true, b = true, x = true, y = true, lb = true, rb = true, ls = true, rs = true, up = true,
  down = true, left = true, right = true}
local PAD_NAME = {a = "Cross", b = "Circle", x = "Square", y = "Triangle", lb = "L1", rb = "R1", up = "D-pad up",
  down = "D-pad down", left = "D-pad left", right = "D-pad right", ls = "L3", rs = "R3"}
-- (an Xbox pad's own words for them; which pad it is ViceWheelie.asi says: S.padKind, 1 Xbox, 2 PlayStation, 3 another)
local XBOX_NAME = {a = "A", b = "B", x = "X", y = "Y", lb = "LB", rb = "RB", ls = "LS", rs = "RS"}

local function clamp(x, a, b) if x < a then return a elseif x > b then return b end return x end

-- The one difficulty the menu has for a wheelie, 1 (holds itself on the throttle) to 10 (all the rider's): the two
-- things under it, how much of the balancing the mod does (%) and how lively the needle is. config.lua can set the
-- two by themselves (balance_assist, balance_difficulty); the menu then shows the difficulty nearest to them.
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
  else
    local r = RANGES[k]
    if r then v = math.max(r[1], math.min(r[2], v)) end
    cfg[k] = v
  end
end

-- A note: one line at the top of the screen for a few seconds. The mod draws it itself: one of vh.notify's can't be
-- taken back, and stayed over a pause menu that came while it was up.
SHY.NOTE_MS = 4500
function SHY.note(text)
  if not vh.has("draw.rect") then return vh.notify(text) end
  SHY.said = {text = text, at = vh.ticks()}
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
      SHY.note(TAG .. ": config.lua has a mistake, using the defaults")
      vh.log(TAG .. ": config.lua: " .. tostring(t))
    end
  end
  local menu = vh.store.get("menu", {})
  if type(menu) == "table" then
    for k, v in pairs(menu) do if MENU_KEYS[k] then accept(cfg, k, v, "menu") end end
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
  for _, k in ipairs({"pad_hop", "pad_hop_bicycle"}) do
    if cfg[k] ~= "" and not PAD_READ[cfg[k]] then
      vh.log(TAG .. ": " .. k .. " \"" .. cfg[k] .. "\" isn't a pad button name (a, b, x, y, lb, rb, ls, rs, up, ...)")
      cfg[k] = DEFAULTS[k]
    end
  end
  local chord = {}
  for b in cfg.pad_menu:gmatch("[^+%s]+") do chord[#chord + 1] = PAD_READ[b] and b or false end
  local good = #chord >= 2
  for _, b in ipairs(chord) do good = good and b ~= false end
  if cfg.pad_menu ~= "" and not good then
    vh.log(TAG .. ": pad_menu \"" .. cfg.pad_menu .. "\" isn't two or more pad buttons with + between them: " ..
      "R1 + D-pad down")
    cfg.pad_menu, chord = DEFAULTS.pad_menu, {"rb", "down"}
  end
  cfg.menu_chord = cfg.pad_menu ~= "" and chord or nil
  -- the ride's keys: a name, or several with commas between; one ViceHook doesn't know is left out
  cfg.keys = {}
  for _, k in ipairs({"key_lean_back", "key_lean_forward", "key_hop"}) do
    local names = {}
    for name in cfg[k]:gmatch("[^,%s]+") do
      if vh.key_down and pcall(vh.key_down, name) then names[#names + 1] = name:upper()
      else vh.log(TAG .. ": " .. k .. ": can't use key " .. name .. " (ignored)") end
    end
    cfg.keys[k] = names
  end
  return cfg
end

local cfg = loadConfig()

-- ---- vehicles ------------------------------------------------------------------------------------------------------

local function set(list)
  local s = {}
  for _, n in ipairs(list) do if type(n) == "string" then s[n] = true end end
  return s
end
-- The models' names, from ViceHook's spawn lists (GTA VI 1.0.2.1).
local BICYCLES = set({"aphid", "bmx", "cruiser", "crusher", "eboost", "erode", "lombike", "nimbe", "scorcher",
  "tribike"})
local NOT_BIKES = set({"mobilityscooter", "wheelchair"})
-- Motorbikes by name: the game's own word (IS_PED_ON_ANY_BIKE) was "no" for a Manchez and a Sanchez in a ride's log.
-- A motorbike that isn't here is found by the way it rides (lookAgain) and kept in store.json ("bikes").
local MOTORBIKES = set({"akuma", "alvinov1", "avarus", "bagger", "bati", "bati2", "bf400", "carbonrs", "chimera",
  "cliffhanger", "daemon", "daemon2", "defiler", "diablous", "diablous2", "double", "enduro", "esskey", "faggio",
  "faggio2", "faggio3", "fcr", "fcr2", "gargoyle", "hakuchou", "hakuchou2", "hexer", "innovation", "lectro",
  "manchez", "manchez2", "manchez3", "nemesis", "nightblade", "nightblade2", "pcj", "powersurge", "pulsebike",
  "ragno", "ratbike", "reever", "rrocket", "ruffian", "sanchez", "sanchez2", "sanctus", "sfb1000", "shinobi",
  "shotaro", "sovereign", "sovereign107", "stryder", "thrust", "vader", "vindicator", "vortex", "wolfsbane",
  "zombiea", "zombieb"})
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
  motorbike = {name = "motorbike", arm = 0.75, hopKey = "hop_height", bpKey = "balance_point"},
  bicycle = {name = "bicycle", arm = 0.55, hopKey = "hop_height_bicycle", bpKey = "balance_point_bicycle"},
  quad = {name = "quad", arm = 0.85, hopKey = "hop_height_quad", bpKey = "balance_point_quad"},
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

local INPUT_ACCELERATE = vh.joaat("INPUT_VEH_ACCELERATE")
local INPUT_BRAKE = vh.joaat("INPUT_VEH_BRAKE")

local HAS = {
  draw = vh.has("draw.rect"), pad = vh.has("pad"), screen = vh.has("screen"), ui = vh.has("ui.window"),
  game_time = vh.has("game_time"),
  gradient = vh.has("draw.gradient"), layers = vh.has("layer_begin"), tint = vh.has("ui.push_color"),
  styled = vh.has("text_style") and vh.has("draw.text_styled"),
}

-- ---- maths ---------------------------------------------------------------------------------------------------------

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
  pos = nil, prevO = nil, pitch = 0, roll = 0, w = {p = 0, y = 0, r = 0},
  speed = 0, vx = 0, vy = 0, vz = 0, inAir = false, onAll = true, airSince = nil,
  -- the pitch pushes: this frame's, the one before it, and the watch on them
  pushed = nil, noRot = false, rotStrikeAt = nil, pc = nil, pcUsed = false, hag = nil, restHag = nil,
  quietUntil = 0,
  hopGain = 1.0,
  -- ViceWheelie.asi, on ViceHook's event bus
  plugin = nil, hooked = false, sentHide = -1, sentAt = 0, sending = false, helloAt = 0, hellos = 0,
  keyHop = false,
  -- the wheelie (or stoppie) and its dial, what comes after it, the hop
  wh = nil, setDown = nil, lift = nil, loopOut = nil, hop = nil, hopPush = nil, lastHopAt = -10000,
  -- the stick's flick: when it was last at its bottom, and when a wheelie or a stoppie was last ridden
  lowAt = nil, ridWhAt = nil,
  -- the keyboard: riding on it, the lean its two keys give (back 1, forward -1), its throttle and brake eased
  keys = false, keyLean = 0, keyGas = 0, keyBrake = 0,
  -- whose wheelie it is: the game's own with the dial as a guide (true), or the one the mod carries; and when a
  -- controller was last read
  guide = nil, padAt = nil,
  -- the line under the dial when a wheelie is over, and the longest ones (metres, kept in store.json)
  shown = nil, best = {wheelie = 0, stoppie = 0},
  -- another mod at the bike (Vice Bike, the mod this one grew out of): when it was last heard
  rivalAt = nil,
  -- the kickstart: the bike that waits for its kick; seen on foot; the bike he was seen getting on
  kick = nil, onFoot = false, fresh = false,
  -- the pause, the menu
  paused = false, gameTime = nil, gameTimeAt = 0, gameTimeMoves = 0, menuOpen = false,
  failed = false, lastNow = nil, dbgAt = 0,
}
do
  local b = vh.store.get("best", {})
  if type(b) == "table" then
    for _, k in ipairs({"wheelie", "stoppie"}) do
      if type(b[k]) == "number" and b[k] == b[k] and b[k] > 0 then S.best[k] = b[k] end
    end
  end
end

-- What a ride teaches (the longest wheelies, a model's hop) goes to store.json, and that is a file written on the
-- game's own thread: so not while he rides, only once he stands still or is off the
-- bike, as the pause menu comes (the way out of the game is through it), or as the mod goes.
local SAVE = {}
function SAVE.later(key, value)
  S.unsaved = S.unsaved or {}
  S.unsaved[key] = value
end
function SAVE.now()
  local u = S.unsaved
  if not u then return end
  S.unsaved = nil
  for key, value in pairs(u) do vh.store.set(key, value) end
end

-- ---- the plugin's messages -----------------------------------------------------------------------------------------
-- ViceWheelie.asi keeps buttons from the game: the bits of "hide", SDL_GamepadButton numbers. The mod says which a
-- few times a second and on every change; when it stops saying so (the game paused, the mod off or failed) the
-- buttons are the game's again after 0.4 s.

local function sendState(now, hide, force)
  if force or hide ~= S.sentHide or now - S.sentAt >= 200 then
    vh.emit("vicewheelie:state", {hide = hide})
    S.sentHide, S.sentAt = hide, now
  end
  S.sending, S.sentFrame = true, true
end

local function bit(b) local n = SDL_BUTTON[b or ""] return n and (1 << n) or 0 end
SHY.MENU_BUTTONS, SHY.MENU_BITS = {"up", "down", "left", "right", "a", "b", "x", "y"}, 0
for _, b in ipairs(SHY.MENU_BUTTONS) do SHY.MENU_BITS = SHY.MENU_BITS | bit(b) end

-- the button config.lua may give the hop on this bike ("": none, as the mod comes)
local function hopButton() return S.kind == KIND.bicycle and cfg.pad_hop_bicycle or cfg.pad_hop end

-- the buttons kept from the game: on a bike the hop's (not with NOHOP: there is none while the engine waits for its
-- kick); the menu's while it is open, on foot and in a car too (an arrow held there would open one of the game's
-- menus under it); and the arrow of the pad's menu buttons from when they are held until it is let go
local function hideMask(noHop)
  local m = 0
  if S.ready and not S.skip and cfg.hop and not noHop then m = m | bit(hopButton()) end
  if S.menuOpen or S.menuDrain then m = m | SHY.MENU_BITS end
  if S.arrowOurs and not S.shyUntil then for _, b in ipairs(SHY.ARROWS) do m = m | bit(b) end end
  return m
end

-- Gives the buttons back to the game (all but the open menu's).
local function release(now)
  if S.sending then
    local hide = not S.paused and hideMask(true) or 0
    if S.sentHide ~= hide then sendState(now or vh.ticks(), hide, true) end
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

-- ---- the pitch pushes -----------------------------------------------------------------------------------------------
-- Two equal and opposite pushes, one at each end of the bike, turn it about its middle without moving it. Each is an
-- impulse in the bike's own axes, scaled by its mass. On the ground, where the bike turns about the wheel that
-- stands, a push of 1 m/s at the arm gives about GROUND_GAIN of turning speed (a quad in the game: 1.2 to 2.5, from
-- a ride's recording). Nothing about the pushes is learnt as the bike is ridden: in the game its own lean, the rider
-- and the ground turn it too, at the same moments as the pushes, and what an early version "learnt" from that turned
-- the push round and threw the bike over. The mod asks for an angle (pitchRamp): a small push each frame that takes
-- the nose to an angle and holds it there, never more than GROUND_MOST in one frame.

local GROUND_MOST = 0.4     -- m/s at each end in one frame
local ALPHA_MOST = 22       -- rad/s2: the most turning acceleration asked for
local GROUND_GAIN = 1.5     -- rad/s for a push of 1 m/s
local ROLL_MOST = 30 * RAD  -- leaning further than this no pitch push is given: on one wheel it would only twist

local function pitchPush(car, up)
  if S.noRot then return end
  up = clamp(up, -GROUND_MOST, GROUND_MOST)
  -- Where a push is made is given along the WORLD's axes, from the bike's middle: so the game takes it, whatever the
  -- flag says (rides' recordings: with "where" in the bike's own axes the pitch push pitched the bike only when it
  -- headed north, rolled it heading east or west, and pitched it the other way heading south). So the bike's nose
  -- is given as it points in the world. The push itself is in the bike's axes.
  -- (entity, 1 = an impulse, the push, where, bone 0, push in the bike's axes, -, scaled by its mass, no sound,
  -- scaled with slow motion)
  local o = S.prevO
  if not o then return end
  if math.abs(up) > 1e-4 then
    local arm = S.kind.arm
    local at = {x = o.F.x * arm, y = o.F.y * arm, z = o.F.z * arm}
    try("ENTITY::APPLY_FORCE_TO_ENTITY", car, 1, {x = 0.0, y = 0.0, z = up}, at, 0, true, true, true, false, true)
    try("ENTITY::APPLY_FORCE_TO_ENTITY", car, 1, {x = 0.0, y = 0.0, z = -up}, {x = -at.x, y = -at.y, z = -at.z}, 0,
      true, true, true, false, true)
  end
  S.pushed = (S.pushed or 0) + up
end

-- The nose taken to an angle (GOAL, radians nose up) at RATE (rad/s), and held there. The angle asked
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
  pitchPush(car, u)
  S.pcUsed = true
end

-- The watch on last frame's push: a jump in the bike's turning far beyond any push, with nothing hit, twice in a
-- second, turns the pushes off until the mod is loaded again (a game that takes them wrongly).
local function pushCheck(car, wWas, now)
  local u = S.pushed
  S.pushed = nil
  if not u or u == 0 or not wWas then return end
  local dw = S.w.p - wWas.p
  if math.abs(dw) > 25 and try("ENTITY::HAS_ENTITY_COLLIDED_WITH_ANYTHING", car) ~= true then
    if S.rotStrikeAt and now - S.rotStrikeAt <= 1000 then
      S.noRot = true
      vh.log(string.format("%s: twice in a second a push was followed by a jump of %.0f rad/s in the bike's " ..
        "turning with nothing hit: the pushes are off until the mod is loaded again", TAG, dw))
    else
      S.rotStrikeAt = now
    end
  end
end

-- ---- the pedals --------------------------------------------------------------------------------------------------

local function pedals(pad)
  local throttle = pad and type(pad.rt) == "number" and pad.rt or 0
  local brake = pad and type(pad.lt) == "number" and pad.lt or 0
  if throttle < 0.05 and try("PAD::IS_CONTROL_PRESSED", 0, INPUT_ACCELERATE) == true then throttle = 1 end
  if brake < 0.05 and try("PAD::IS_CONTROL_PRESSED", 0, INPUT_BRAKE) == true then brake = 1 end
  return throttle, brake
end

-- ---- the keyboard --------------------------------------------------------------------------------------------------
-- A runner's keys give the game a throttle and a brake, all or nothing, and no stick to lean with. So two keys of the
-- mod's own are the rider's weight, back and forward, and eased in and out they stand in for the stick. A throttle
-- that is only on or off can't carry a needle either, so on the keys it is ridden another way: the throttle held (a
-- stoppie: the brake) holds the needle still, and the two keys take it up and down. Let go, the end that is up drops.
--
-- S.keys: is he riding on the keys? With no controller, yes. With one connected, from a press of a lean key until the
-- controller's left stick is moved up or down.
local KEYS = {IN = 8, OUT = 12, GAS = 6, UP = 0.35, DOWN = 0.9, STICK = 0.3, HINT_MS = 3000}

function KEYS.down(key)
  for _, name in ipairs(cfg.keys[key]) do if vh.key_down(name) == true then return true end end
  return false
end

-- Can the balance wheelie be ridden on the keys? (Both lean keys: with one the needle only goes one way.)
function KEYS.on() return #cfg.keys.key_lean_back > 0 and #cfg.keys.key_lean_forward > 0 end

function KEYS.tick(now, dt, pad, throttle, brake)
  if pad then S.padAt = now end
  local gone = not pad and now - (S.padAt or -1e9) >= KEYS.GONE_MS
  local back, forward = false, false
  if KEYS.on() and not S.menuOpen then back, forward = KEYS.down("key_lean_back"), KEYS.down("key_lean_forward") end
  S.keyBack, S.keyForward = back, forward
  if not KEYS.on() then S.keys = false
  elseif back or forward or gone then S.keys = true
  elseif pad and math.abs(tonumber(pad.ly) or 0) > KEYS.STICK then S.keys = false end
  local function ease(v, goal, rate) return v + clamp(goal - v, -rate * dt, rate * dt) end
  local goal = (back and 1 or 0) - (forward and 1 or 0)
  local lean = S.keyLean or 0
  S.keyLean = ease(lean, goal, goal * lean < 0 and KEYS.IN + KEYS.OUT or goal ~= 0 and KEYS.IN or KEYS.OUT)
  S.keyGas = ease(S.keyGas or 0, throttle, KEYS.GAS)
  S.keyBrake = ease(S.keyBrake or 0, brake, KEYS.GAS)
  return gone
end

-- The first time ever that he sits on a bike with no controller he is told the keys: once, kept in store.json.
function KEYS.hint(now, gone)
  if KEYS.hinted or not (gone and S.keys) then S.keysSince = nil return end
  S.keysSince = S.keysSince or now
  if now - S.keysSince < KEYS.HINT_MS or SHY.said or S.shy or S.faded then return end
  KEYS.hinted = true
  local h = vh.store.get("hints", {})
  if type(h) ~= "table" then h = {} end
  if h.keys == true then return end
  h.keys = true
  vh.store.set("hints", h)
  SHY.note(TAG .. ": " .. KEYS.says())
end

-- What the keys do, in one line.
function KEYS.says()
  local hop = cfg.hop and cfg.keys.key_hop[1]
  return cfg.keys.key_lean_back[1] .. " leans back, " .. cfg.keys.key_lean_forward[1] .. " forward" ..
    (hop and ", " .. hop .. " hops" or "")
end

-- ---- wheelies, stoppies and the balance dial -----------------------------------------------------------------------
-- The dial's needle B runs from -1 (the front falling back down) through 0 (the dial's middle) to +1 (over the
-- top). It runs away from the green spot by itself, quicker the further out it is and the longer the wheelie lasts,
-- with a little wobble; the throttle lifts it, the brake brings it down, and the stick (back = up) trims it. For the
-- first second the needle is slow, so the pull on the stick that started the wheelie doesn't throw it over. The mod
-- holds the bike at the angle the needle says: the dial's middle angle plus its span for each whole needle.
-- Off +1 the bike loops out, off -1 the front comes down and the wheelie ends.

local WH_MIN = 7 * RAD       -- the front this far up (or the back, for a stoppie) with one end on the ground
-- How far the bike's angle moves for a whole needle: the dial is wide, from a low wheelie at its DOWN end to a
-- steep one at OVER (a motorbike: 14 to 50 degrees about the 32 in its middle), and where on it the bike rides is
-- the green spot's doing, not a setting's.
local STOPPIE_MID = 0.6      -- a stoppie's dial is about this share of the wheelie's middle angle
local function meterSpan(mid, stoppie)
  if stoppie then return clamp(mid - 11 * RAD, 8 * RAD, 16 * RAD) end
  return clamp(mid - 14 * RAD, 12 * RAD, 25 * RAD)
end
-- the needle a second: at full throttle, with it shut, at the full stick, on the brake
local GAS = 2.0
-- The brake in a wheelie brings the front down by how hard it is pressed (a light press hardly at all) and by how
-- far over the needle is: on the green spot or under it even a full press only eases it down, well over the spot
-- it is the save. (With one rate for any press, a touch of the brake put the bike straight down.)
-- Cross counts as most of a press. A stoppie's throttle lets the back down the same way.
local BRAKE_EASY, BRAKE_SAVE, BRAKE_CURVE, CROSS_BRAKE = 0.9, 2.0, 1.4, 0.7
-- The rider's weight, the stick. Held back it helps a little; pushed forward it pulls the front down, and fast;
-- and a move of it counts at once and then fades (a flick is the quick correction, a stick parked back is not
-- a throttle): a full flick is worth about a third of the needle's way to an end.
local LEAN_BACK, LEAN_DOWN, LEAN_KICK, LEAN_TAU = 0.35, 1.6, 0.75, 0.4
-- The throttle that keeps the needle still on the green spot: what the bike keeps its speed on, and a little
-- over. From a sanchez's recorded rides (throttle on and off, the stick held back): shut, the bike loses 2 m/s2 at
-- any speed; wide open it gains 6 to 7 up to 12 m/s and only 2.3 from there to 16. So its speed holds on a
-- quarter of the throttle when slow and on a half from 12 m/s. The stick held back is worth 0.175 of throttle to
-- the needle (LEAN_BACK / GAS), and nearly everyone holds it back, so the needle stands still on that much more:
-- 0.46 up to 8 m/s, 0.72 from 15. (On less than that a wheelie kept in the green lost speed all the way down to
-- a crawl.)
-- The throttle always moves the needle, whatever the difficulty. Wide open lifts it by no less than UP_FULL a
-- second at any speed, and under the spot the needle's running away is never more than a share of that (RUN_MOST,
-- RUN_HARD more at the top difficulty): more gas is more nose, always. (Without that, at the hard difficulties
-- the needle a third of the dial under the spot ran away faster than the full throttle could lift it, and the
-- controls felt further and further from the bike the harder it was set.)
-- And the spot doesn't run ahead of the bike: it starts within SPOT_NEAR of the needle and moves at SPOT_RATE.
-- A stoppie is the wheelie the other way round, by the same rules: the brake carries it as the throttle carries
-- a wheelie (the needle stands still on ST_HOLD of it: half, a third with the stick held forward), the throttle
-- lets it down as the brake does a wheelie, and its green spot goes with the speed too: high while the bike is
-- fast, and down the dial as it slows (ST_SLOW at ST_V0 m/s and under to ST_FAST at ST_V1 and over), so the
-- back comes down as the bike comes to a stop.
local WH = {HOLD_SLOW = 0.46, HOLD_FAST = 0.72, UP_FULL = 0.85, RUN_MOST = 0.5, RUN_HARD = 0.25, SPOT_NEAR = 0.15,
  ST_HOLD = 0.5, ST_SLOW = -0.3, ST_FAST = 0.3, ST_V0 = 4, ST_V1 = 20,
  HOLD_TAU = 1.0, HOLD_AFTER = 1.0, HOLD_MIN = 0.3, HOLD_MAX = 0.95, DOWN = 1.44, ST_DOWN = 1.0,
  SPOT_TOP = 0.55, SPOT_VTOP = 40}
WH.LOOK_BEHIND = vh.joaat("INPUT_VEH_LOOK_BEHIND")
local INST0, INST_GROW = 0.5, 0.1  -- the needle's drift away from the middle (1/s), and its growth each second
local ASSIST_PULL = 3.0      -- the wheelie assist's pull to the green spot at 100 % (1/s)
-- The green spot, where the bike balances, isn't in one place: nobody rides a wheelie at one height. It goes with
-- the speed, like a gauge: the faster the wheelie, the further up the dial it is and the higher the nose rides;
-- slow down and it comes back down. It wanders a little too, more at a higher difficulty. The needle runs away
-- from the spot, so the rider follows it along the dial and the bike's nose goes with it.
-- (Over SPOT_V1 it goes on up, slower, to WH.SPOT_TOP at WH.SPOT_VTOP: a fast bike's wheelie, 130 km/h in a ride's
-- recording, still has a spot that goes with the speed.)
local SPOT_SLOW, SPOT_FAST = -0.4, 0.4    -- where the spot is at SPOT_V0 and under, and at SPOT_V1
local SPOT_V0, SPOT_V1 = 6, 26            -- m/s
local SPOT_ACC = 0.02                     -- and so much further for each m/s2 the bike gains (or back, losing)
local SPOT_MOST = 0.6                     -- never nearer the dial's ends than this
local SPOT_RATE = 0.35                    -- and never faster than this (needles a second)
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
local LOOP_PAST = 9 * RAD    -- (this far past the dial's OVER end), then the mod lets go
local LOOP_MS = 700
local BLIP_MS = 250          -- a wheelie lasts through this long off the ground (a bump)
local QUIET_MS = 1500        -- after a loop-out the mod pushes nothing for this long

local function stickY(pad)
  -- (ViceHook's pad.ly is under zero with the stick pulled back: in a ride's recording the game's own wheelie came
  -- up with ly at -1.)
  local ly = pad and type(pad.ly) == "number" and -pad.ly or 0
  if cfg.invert_stick then ly = -ly end
  if math.abs(ly) < 0.15 then return 0 end
  return ly  -- > 0: pulled back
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
-- carries it up to the spot, or it falls back.
local function liftNeedle(stoppie) return clamp(spotGoal(nil, stoppie) - 0.05 - 0.3 * hardness(), -0.85, 0.3) end

local function wheelieStart(kind, now)
  S.wh = {kind = kind, since = now, b = nil, t = 0, tm = 0, dist = 0, seed = (now % 997) / 97, airMs = 0, top = 0}
  S.lift, S.setDown, S.shown = nil, nil, nil
end

-- When a wheelie is over its length stands for a moment under where the dial was, with the longest one so far (kept
-- in store.json), or NEW BEST. A wheelie counts once it has lasted WH.COUNT_S, and only when it is ridden out: one
-- that loops out, or goes over on its side, is lost.
WH.SHOW_MS, WH.LOST_MS, WH.COUNT_S = 2600, 1600, 0.8
KEYS.GONE_MS = 1000  -- no controller for this long: there is none
function WH.result(wh, now, how)
  if wh.t < WH.COUNT_S or how == "over" then return end
  local stoppie = wh.kind == "stoppie"
  if how == "loop" then
    S.shown = {lost = stoppie and "ENDO" or "LOOPED OUT", untilAt = now + WH.LOST_MS}
    return
  end
  local m = math.floor(wh.dist + 0.5)
  if m < 1 then return end
  local was = S.best[wh.kind]
  if m > was then
    S.best[wh.kind] = m
    SAVE.later("best", {wheelie = S.best.wheelie, stoppie = S.best.stoppie})
  end
  S.shown = {m = m, stoppie = stoppie, best = m > was, was = was, untilAt = now + WH.SHOW_MS}
end

local function wheelieEnd(now, how)
  local wh = S.wh
  S.wh = nil
  if not wh then return end
  S.comingDown, S.repull = true, false
  local sign = wh.kind == "wheelie" and 1 or -1
  if (S.whSaid or 0) < 40 then
    S.whSaid = (S.whSaid or 0) + 1
    vh.log(string.format("%s: %s %.1f s, %.0f m, highest %.0f degrees, ended: %s (needle %s)", TAG, wh.kind, wh.t,
      wh.dist, wh.top / RAD, how, wh.b and string.format("%+.2f", wh.b) or "not yet"))
  end
  WH.result(wh, now, how)
  if how == "loop" then
    if cfg.loop_out then
      S.loopOut = {untilAt = now + LOOP_MS, sign = sign}
      S.quietUntil = now + LOOP_MS + QUIET_MS
    elseif cfg.soft_set_down then
      S.setDown = {untilAt = now + 900, sign = sign}
    end
    return
  end
  if cfg.soft_set_down and not S.guide and how ~= "air" and how ~= "over" then
    S.setDown = {untilAt = now + 900, sign = sign}
  end
end

-- The guide (wheelie_guide, and for a rider with no controller): the wheelie and the stoppie are the game's own,
-- and the mod pushes nothing while one is up: no help up, no holding, no loop-out, no setting down. The dial shows
-- where in that wheelie the bike is: its needle is the bike's real angle, from GUIDE.LOW degrees at DOWN to
-- GUIDE.HIGH at OVER, and the green spot is where the wheelie is at its best: as high as the nose goes while the
-- engine still drives the bike, and that is a different angle at every speed. From rides' recordings (a sanchez,
-- wide open, m/s2 gained by speed and nose angle): at 5 to 10 m/s 9 to 13 all the way up to 55 degrees; at 10 to
-- 15, 6 up to 48 degrees and 2.7 over it; at 15 to 20, 4 up to 48; at 20 to 25, 5 under 24 degrees, 2.7 at 24
-- to 40 and 2 over it; at 25 to 30, 1 to 2. The faster the bike the less the engine has left, and the lower the
-- nose has to ride for it to go on pulling. So the green's middle (GUIDE.BY_SPEED, m/s and degrees, a straight
-- line between) is 44 degrees at 8 m/s and under, 37 at 15, 30 at 22 and 24 from 28, 7 each way: under it the
-- front is on its way down, over it the bike only loses speed. A stoppie's is a first guess (the game's own
-- reaches some 17 degrees on the full brake).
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
end

local function wheelieTick(now, dt, car, pad, throttle, brake)
  if S.guide then return WH.guide(now, dt, brake) end
  local sy = S.keys and S.keyLean or stickY(pad)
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
        -- (on the keys always: with no stick the game has no wheelie of its own to be got up into)
        if (cfg.wheelie_assist or S.keys) and throttle > 0.8 and sy > 0.5 and S.speed < 30 and
           pitch < up - 2 * RAD and (not S.comingDown or S.repull) then
          S.lift = {untilAt = now + 80, goal = up, rate = LIFT_RATE * (1 - 0.35 * hardness()) * (0.6 + 0.4 * sy)}
        elseif (cfg.stoppie_assist or S.keys) and brake > 0.7 and sy < -0.5 and S.speed > 5 and not S.comingDown then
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
        if now >= l.untilAt or math.abs(l.goal - pitch) < 1.5 * RAD then S.lift = nil
        else pitchRamp(car, l.goal, l.rate, dt) end
      end
      return
    end
  end
  local wh = S.wh
  local stoppie = wh.kind == "stoppie"
  local sign = stoppie and -1 or 1
  local bpk = stoppie and bp * STOPPIE_MID or bp
  local span = meterSpan(bpk, stoppie)
  -- (where the mod's help ends and the dial's needle begins: a little under the green spot at this speed)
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
  -- the needle takes over once the end is nearly up there (or after a moment, whichever is first)
  if not wh.b then
    if a >= from - 3 * RAD or wh.t > 0.6 then
      wh.b = clamp((a - bpk) / span, -0.85, 0.3)
      -- the green spot starts where the speed has it, but near the bike: it doesn't begin out of the needle's reach
      wh.c = clamp(spotGoal(wh, stoppie), wh.b - WH.SPOT_NEAR, wh.b + WH.SPOT_NEAR)
    else
      -- still coming up: on the throttle (a stoppie: on the brake) the mod helps it up to where the needle begins
      local going = stoppie and brake > 0.3 or (not stoppie and throttle > 0.3)
      if going then pitchRamp(car, sign * from, LIFT_RATE * 0.8, dt) end
      -- The dial is there from the first moment, with the end on its way up as its needle: a stoppie on a short
      -- press of the brake, down again before the back was up there, still gets its dial.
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
  -- it): less of it and the bike slows, the spot comes down and the needle with it; more and both go up.
  -- That is where it begins. From there the holding throttle goes to the rider's own: the mean of what they have
  -- been giving for the last second or so (WH.HOLD_TAU), the stick held back counted as the throttle it is worth
  -- to the needle, between WH.HOLD_MIN and WH.HOLD_MAX. Ride the wheelie on more throttle and after a moment that
  -- is what holds the needle, and the bike gains speed; on less, and it slows down. The speed is the rider's to
  -- choose and the balance is kept about it, with a little more or less throttle than they have been giving.
  -- (With one holding throttle for everyone, a needle kept up was a bike gaining speed, 1 to 3 m/s2 in the rides'
  -- recordings: a wheelie could only get faster.) The full throttle still lifts the nose whatever came before
  -- it, and shut it still drops. A stoppie's brake the same way.
  local hold = wh.hold or (stoppie and WH.ST_HOLD or
    (WH.HOLD_SLOW + (WH.HOLD_FAST - WH.HOLD_SLOW) * clamp((S.speed - 8) / (15 - 8), 0, 1)))
  -- on the keys: held, the throttle is the holding one, and the key that lifts this end takes it on up to the full one
  if S.keys then
    gas = (stoppie and S.keyBrake or S.keyGas) * (hold + (1 - hold) * clamp(lean, 0, 1))
  end
  local down = stoppie and WH.ST_DOWN or WH.DOWN
  local given = gas + LEAN_BACK * math.max(lean, 0) / math.max(GAS, down / hold)
  -- (not in the wheelie's first second: the full throttle that brought the front up isn't what the rider rides on)
  if wh.tm > WH.HOLD_AFTER and not S.keys then
    hold = hold + (clamp(given, WH.HOLD_MIN, WH.HOLD_MAX) - hold) * math.min(1, dt / WH.HOLD_TAU)
  end
  wh.hold = hold
  wh.leanAvg = wh.leanAvg or lean
  wh.leanAvg = wh.leanAvg + (lean - wh.leanAvg) * math.min(1, dt / LEAN_TAU)
  wh.weight = (lean >= 0 and LEAN_BACK or LEAN_DOWN) * lean + LEAN_KICK * (lean - wh.leanAvg)
  -- (a key is always the whole way over: it weighs less than a stick at its end)
  if S.keys then wh.weight = (lean >= 0 and KEYS.UP or KEYS.DOWN) * lean end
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
  -- (on the keys the throttle is held all along, so the key that takes this end down is what says "down")
  if S.keys then help = help * (1 - clamp(-lean, 0, 1)) end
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
end

-- What goes on after a wheelie's end, each frame on the ground: a loop-out carries the nose on up, gently, until the
-- bike is past its own balance and goes over by itself; otherwise the end that was up is set down, not dropped.
local function afterWheelie(now, dt, car)
  local lo = S.loopOut
  if lo then
    local a = S.pitch * lo.sign
    local mid = balancePoint() * (lo.sign < 0 and STOPPIE_MID or 1)
    -- (a wheelie: on up to where the bike really goes over, whatever the dial's OVER end is)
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
-- One push straight up at the bike's middle, over two frames. (No turning push with it: the bike stays as it is,
-- and in the air it is the game's.) Held, the button preloads the hop; let go, it pops. How much the game makes of
-- the push is learnt for each model from its hops on flat ground, and kept in store.json.

local HOP_CHARGE = 0.35   -- seconds of preload for the full hop
local HOP_MIN = 0.3       -- share of the full hop's height from a tap
local COYOTE = 0.18       -- seconds after leaving the ground that a hop still pops
local HOP_FRAMES = 2
-- m/s up or down: the hop's push is learnt only from a hop on flatter ground than this. On a ramp the ramp's own lift
-- was taken for the push (recorded: "asked for 5.2 m/s up and got 8.7", climbing at 10), and the next hops were low.
local HOP_FLAT = 1

-- The hop's other way in: the left stick flicked from its bottom to its top, a full hop at once. The stick has other
-- jobs, so it only counts when it is none of them:
--   * quick: from the last moment at the bottom to the first at the top in STROKE_MS, and straight through the middle
--     (a sweep round the rim is steering);
--   * not in a wheelie or a stoppie, nor just out of one: there forward brings the front down. (One younger than
--     YOUNG_MS is only what the flick's own pull at the bottom started on the throttle, and doesn't count);
--   * not on the brake (forward is a stoppie), not in the air, and not in the kickstart or straight after it.
local FLICK = {FAR = 0.7, SIDE = 0.6, STROKE_MS = 180, YOUNG_MS = 250, AFTER_MS = 400}

-- True on the frame the flick is made.
function FLICK.tick(now, pad, brake)
  if S.wh and now - S.wh.since > FLICK.YOUNG_MS then S.ridWhAt = now end
  local inAir = S.inAir and not (S.airSince and (now - S.airSince) / 1000 <= COYOTE)
  if not (cfg.hop and cfg.hop_flick and pad) or S.kick or S.hop or inAir or brake > 0.15
     or now - (S.ridWhAt or -1e9) < FLICK.AFTER_MS or math.abs(tonumber(pad.lx) or 0) > FLICK.SIDE then
    S.lowAt = nil
    return false
  end
  local y = stickY(pad)  -- (over zero: pulled back, the bottom)
  if y >= FLICK.FAR then
    S.lowAt = now
  elseif y <= -FLICK.FAR and S.lowAt then
    local quick = now - S.lowAt <= FLICK.STROKE_MS
    S.lowAt = nil
    return quick
  end
  return false
end

-- The hop itself, asked for: CHARGE is how much of its preload it has, 0 to 1.
function FLICK.pop(now, charge)
  local justLeft = S.airSince and (now - S.airSince) / 1000 <= COYOTE
  if (not S.inAir or justLeft) and now - S.lastHopAt > 350 and now >= (S.quietUntil or 0) then
    local h = cfg[S.kind.hopKey] * (HOP_MIN + (1 - HOP_MIN) * charge)
    local vz = math.sqrt(2 * G * h)
    local add = justLeft and vz * 0.75 or vz  -- off a lip: on top of what the ramp gave
    S.hopPush = {left = HOP_FRAMES, each = add * S.hopGain / HOP_FRAMES, want = add, fromVz = S.vz, at = now,
      h = h, frames = 0, best = S.vz, flat = not justLeft and math.abs(S.vz) < HOP_FLAT}
    S.lastHopAt = now
  end
end

local function hopTick(now, car, downNow, wasDown, flicked)
  if downNow and not wasDown then S.hop = {since = now} end
  if S.hop and downNow then S.hop.charge = clamp((now - S.hop.since) / 1000 / HOP_CHARGE, 0, 1) end
  if S.hop and not downNow and wasDown then
    local charge = S.hop.charge or 0
    S.hop = nil
    FLICK.pop(now, charge)
  end
  if flicked then
    S.lift = nil  -- (the front the flick's pull began to bring up)
    FLICK.pop(now, 1)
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
              local g = S.unsaved and S.unsaved.hop or vh.store.get("hop", {})
              if type(g) ~= "table" then g = {} end
              g[S.name] = math.floor(S.hopGain * 100 + 0.5) / 100
              SAVE.later("hop", g)
            end
          end
        end
        S.hopPush = nil
      end
    end
  end
end

-- ---- the ride recorder ---------------------------------------------------------------------------------------------
-- With record = true in config.lua, every tick of a wheelie or a hop (and half a second before and after) goes to
-- bikelog-<model>.csv beside config.lua: what the bike did, what the pad asked and what the mod pushed. That is
-- what shows how the game takes the pushes, and what a bike's numbers are tuned from. The newest thousand rows are
-- kept; the file is written when the bike is back to plain riding, at most every minute, and on leaving the bike.
-- Off as the mod comes, and not in the menu: it is for tuning a bike, not for riding one.

local REC = {rows = {}, ring = {}, hot = -1, dirty = false, wroteAt = -1e9,
  MOST = 1000, RING = 12, EVERY_MS = 30, SAVE_MS = 60000}
-- (how long a save takes is timed with os.clock where the mod has it, to the millisecond; vh.ticks moves in steps of
-- some 16 ms on Windows, so with it only a save of two steps is called slow)
if type(os) == "table" and type(os.clock) == "function" then
  REC.clock, REC.SLOW = function() return os.clock() * 1000 end, 4
else
  REC.clock, REC.SLOW = vh.ticks, 20
end
-- (kept light: a row every 30 ms at most, the last thousand rows, and the file, some 170 KB, saved no more than
-- every minute and only while just riding, so that no save is felt as a hitch as the dial goes away)
local REC_HEAD = "t_ms,dt_ms,mode,z,hag,speed,vz,pitch,roll,wp,wy,wr,air,all,thr,brk,ly,lx,needle,target,up,hdg," ..
  "x,y,held,spot"

local function recMode()
  if S.loopOut then return "loop" end
  if S.wh then return S.wh.kind .. (S.wh.b and "" or "-up") end
  if S.hopPush then return "hop" end
  if S.lift then return "lift" end
  if S.setDown then return "setdown" end
  if S.inAir then return "air" end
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
    vh.log(string.format("%s: saving the ride recording took %.0f ms (%d rows): record = false in config.lua " ..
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
  local row = string.format("%.0f,%.1f,%s,%.2f,%.2f,%.1f,%.2f,%.1f,%.1f,%.2f,%.2f,%.2f,%d,%d,%.2f,%.2f,%.2f,%.2f," ..
    "%s,%s,%.3f,%.1f,%.1f,%.1f,%.1f,%s", now, dt * 1000, mode, S.pos and S.pos.z or 0, S.hag or -1,
    S.speed, S.vz, S.pitch / RAD, S.roll / RAD, S.w.p, S.w.y, S.w.r, S.inAir and 1 or 0, S.onAll and 1 or 0,
    throttle, brake, S.keys and -(S.keyLean or 0) or pad and tonumber(pad.ly) or 0, pad and tonumber(pad.lx) or 0,
    S.wh and S.wh.b and string.format("%.2f", S.wh.b) or "", S.pc and string.format("%.1f", S.pc.target / RAD) or "",
    S.pushed or 0, S.prevO and math.atan(S.prevO.F.x, S.prevO.F.y) / RAD or 0, S.pos and S.pos.x or 0,
    S.pos and S.pos.y or 0, S.pc and S.pc.i or 0, S.wh and S.wh.c and string.format("%.2f", S.wh.c) or "")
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

-- The lettering: Impact (ViceHook's font 1) with a thin outline in deep sea green, so it reads over the sky and
-- the road with no box behind it. A style is made once for each size, colour and alignment and kept (ViceHook keeps
-- no more than 256: past 200 the text is plain).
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

-- The menu's lettering: ViceHook's window draws its rows with the mod's own vh.draw.text, so that is stood in for
-- while the window draws and put back straight after: the rows in Impact, the title outlined.
-- The row the cursor is on is noted too, for the line at the menu's foot that says what that row does (DIAL.tip):
-- the window draws the row's highlight (a box in the menu's "hot" colour) and then the row's words, so the first
-- words after such a box are that row's label.
DIAL.HOT = 0x3E9AFF55  -- (the highlight where the window can't be given the mod's own colours)
function DIAL.window(...)
  local plain, box = vh.draw.text, vh.draw.rect
  DIAL.hotRow, DIAL.hotNext = nil, false
  local function text(t, x, y, size, color, align)
    if DIAL.hotNext then DIAL.hotNext, DIAL.hotRow = false, t end
    if t == MENU and HAS.styled then
      if DIAL.title == nil then
        DIAL.title = vh.text_style({size = size * 1.15, font = 1, color = GREEN, gradient = WHITE,
          outline = 0.0018, outline_color = DIAL.OUTLINE}) or false
      end
      if DIAL.title then return vh.draw.text_styled("VICE WHEELIE", x, y - size * 0.15, 0, 0, DIAL.title) end
    end
    plain(t, x, y - size * 0.02, size, color, align or 0, 1)
  end
  local function rect(x, y, w, h, c, ...)
    if c == DIAL.MENU.hot or c == DIAL.HOT then DIAL.hotNext = true end
    return box(x, y, w, h, c, ...)
  end
  vh.draw.text, vh.draw.rect = text, rect  -- luacheck: ignore 122
  local good, open = pcall(vh.ui.window, ...)
  vh.draw.text, vh.draw.rect = plain, box  -- luacheck: ignore 122
  if not good then error(open, 0) end
  return open
end
-- A pad button's name, as it is written on the pad in use.
function DIAL.button(b)
  return (S.padKind == 1 or S.padKind == 3) and XBOX_NAME[b] or PAD_NAME[b] or b
end
-- Is the controller in his hands: touched in the last quarter of a minute?
function DIAL.onPad() return S.pad ~= nil and vh.ticks() - (S.padUsedAt or -1e9) <= DIAL.PAD_MS end
DIAL.PAD_MS = 15000
-- What opens the menu, for a note: its key, or with none, or the controller in his hands, the pad's buttons (nil:
-- nothing does).
function DIAL.opener()
  if cfg.key_menu ~= "" and not (cfg.menu_chord and DIAL.onPad()) then return cfg.key_menu end
  if not cfg.menu_chord then return nil end
  local names = {}
  for i, b in ipairs(cfg.menu_chord) do names[i] = DIAL.button(b) end
  return table.concat(names, " + ")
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

-- The balance dial: small and round, beside the bike (to its right, so the eyes stay on the wheelie): a dotted
-- track round a circle (on a dark disc with a faint rim with meter_back), from DOWN at the lower left over the top
-- to OVER at the lower right, red at both ends. On the track sit the green spot (where the bike balances just now)
-- and the needle, a small bright dot: keep the dot in the green. In its middle, the metres ridden.
-- It is kept light: the track (and the disc) is drawn once into a layer, so a frame is that layer, two dots and
-- the metres.
-- The menu window has colours of its own, sea green like the dial's spot, so it is never taken for another mod's.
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
  DIAL.write(DIAL.text, cx, cy - g.H(9), g.H(18), WHITE, 1)
end

-- ---- the kickstart -------------------------------------------------------------------------------------------------
-- Getting on a motorbike or a quad, its engine is off and stays off whatever is pressed. The throttle brings up the
-- kick's display where the balance dial is, and the left stick is the kick lever: taken to its top and then to its
-- bottom in one quick stroke is a kick (the way back up is only the lever coming up again). How many kicks it takes
-- isn't shown: every time the rider gets on, one kick on a bike he has already been on this run, and one to three,
-- at random, on one he hasn't. A slow stroke is no kick. Each kick dips the bike.
-- The engine: the game is asked to keep it off on every frame (it starts it again by itself otherwise). Kicked
-- over, the game is asked for a second and a half more to keep it running: the throttle, held all the while, has
-- asked the game for a start of its own, and that one otherwise runs on after the kick and takes the engine through
-- its starter once more. The mod only asks, so it checks: a bike that drives off on the throttle all the same is
-- given up on, twice and the kickstart is off for the run (and the log says so).
-- Only a bike the rider is seen getting on: never the one he is riding when the mod loads, nor one already rolling.
-- With no controller in his hands as he gets on, the two lean keys are the lever: forward, then back (the top, then the
-- bottom), within KEYS_MS, for that is two fingers and not one thumb. (config.lua without lean keys: the engine is the
-- game's, a lever needs one or the other.) Whether a bike was left running the game
-- doesn't say, so that is never guessed at.
local KICK = {FAR = 0.6, STROKE_MS = 320, MOST = 3, SHOW_MS = 5000, DONE_MS = 900, HOLD_MS = 1500, PAD_MS = 15000,
  HINT_MS = 2500, WORD_MS = 700, BOB = 0.5, strikes = 0, said = 0, seen = {}, seens = 0,
  HOW = "LEFT STICK UP, THEN DOWN", KEYS_MS = 450, LEVER_X = 21, LEVER_Y = 2.5,
  WALK = 1.5, WALK_P = 6, WALK_I = 12, WALK_MOST = 9, STAND_MS = 600,
  AXES = {"lx", "ly", "rx", "ry", "lt", "rt"}}

-- Is the controller in the rider's hands: a button down, a trigger pressed or a stick moved?
function KICK.touched(pad)
  if (pad.buttons or 0) ~= 0 then return true end
  for b in pairs(PAD_READ) do if pad[b] == true then return true end end
  for _, a in ipairs(KICK.AXES) do
    local v = pad[a]
    if type(v) == "number" and math.abs(v) > 0.3 then return true end
  end
  return false
end

-- Asks the game for the engine on or off. True if the game took the call, false if it didn't, nil if the bike is
-- gone.
function KICK.engine(car, on, auto)
  local good, exists = pcall(vh.native, "ENTITY::DOES_ENTITY_EXIST", car)
  if good and not exists then return nil end
  -- (the vehicle, running or not, at once, and whether the game may not start it by itself)
  return (pcall(vh.native, "VEHICLE::SET_VEHICLE_ENGINE_ON", car, on, true, not auto))
end

-- The first time ever that a rider sits on the throttle with the display up and nothing happens, he is told whose
-- doing it is and where it is switched off: once, kept in store.json. (A bike that doesn't start is the last thing
-- he expects of a wheelie mod. What the lever wants, the display says itself. Short: a note is one line.)
function KICK.hint()
  KICK.hinted = true
  local h = vh.store.get("hints", {})
  if type(h) ~= "table" then h = {} end
  if h.kick == true then return end
  h.kick = true
  vh.store.set("hints", h)
  local with = DIAL.opener()
  SHY.note(TAG .. " kickstart: " .. (with and "the " .. with .. " menu" or "config.lua") .. " switches it off")
end

function KICK.say(text)
  if KICK.said < 80 then
    KICK.said = KICK.said + 1
    vh.log(TAG .. ": kickstart: " .. text)
  end
end

function KICK.arm(car, now, pad)
  S.kick = nil
  if not cfg.kickstart or KICK.off or not S.kind or S.kind == KIND.bicycle then return end
  local onPad = pad and now - (S.padUsedAt or -1e9) <= KICK.PAD_MS
  if not onPad and not KEYS.on() then return end
  if S.speed > 3 then return end
  if not onPad then S.keys = true end
  -- one kick on a bike already been on this run, one to three at random on a new one
  local known = KICK.seen[car] == true
  if KICK.seens > 24 then KICK.seen, KICK.seens = {}, 0 end
  if not known then KICK.seen[car], KICK.seens = true, KICK.seens + 1 end
  local roll = math.random and math.random() or (now % 997) / 997
  local need = known and 1 or clamp(1 + math.floor(roll * KICK.MOST), 1, KICK.MOST)
  S.kick = {car = car, need = need, done = 0, v0 = S.speed, gasMs = 0, fails = 0}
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

-- Off the bike, or the mod or the kickstart turned off: nothing of the engine is left held. Still in the seat of
-- a bike that wasn't started (the mod or the kickstart turned off under him), it runs, the game as it comes; out
-- of the seat, getting off included, it stays off and is free to start by itself.
function KICK.leave()
  local k = S.kick
  S.kick = nil
  if k and not k.startedAt then
    KICK.engine(k.car, S.me ~= nil and try("VEHICLE::GET_PED_IN_VEHICLE_SEAT", k.car, -1) == S.me, true)
  end
end

function KICK.kicked(now, car, ms)
  local k = S.kick
  k.done = k.done + 1
  if not S.inAir and S.speed < 3 then
    try("ENTITY::APPLY_FORCE_TO_ENTITY_CENTER_OF_MASS", car, 1, {x = 0.0, y = 0.0, z = -KICK.BOB}, false, false,
      true, false)
  end
  local started = k.done >= k.need
  KICK.say(string.format("kick %d of %d (a stroke of %d ms)%s", k.done, k.need, ms, started and ": started" or ""))
  if started then
    KICK.engine(car, true, true)
    k.startedAt = now
  else
    k.word, k.wordUntil = "AGAIN", now + KICK.WORD_MS
  end
end

-- With the engine off there is no reverse gear either, so the brake walks the bike back, the rider's feet on the
-- ground: up to WALK m/s by how far it is pressed, straight back along the bike. Let go, he stands it still again.
-- A push by the bike's mass as the hop's is, as big as it takes to hold that speed: a share for the speed still
-- missing and one that builds up (a slope, the tyres), never more than WALK_MOST m/s². Rolling forward the brake is
-- the game's brake, and on the throttle he is starting the bike, not walking it.
function KICK.walk(now, dt, car, throttle, brake)
  local k, o = S.kick, S.prevO
  local was = k.walkPos
  k.walkPos = o.pos
  local along = 0  -- (how fast it goes forward: the game's speed has no direction, where the bike went has)
  if was then
    along = (o.pos.x - was.x) * o.F.x + (o.pos.y - was.y) * o.F.y + (o.pos.z - was.z) * o.F.z
    along = along < 0 and -S.speed or S.speed
  end
  local want = brake > 0.15 and throttle < 0.2 and -KICK.WALK * brake or nil
  if S.inAir or math.abs(S.roll) > 40 * RAD or (want and along > 0.5 and not k.walkAt) then want = false end
  if want then
    if not k.walkAt then k.walkFrom, k.walkI, k.walkFast = o.pos, 0, 0 end
    k.walkAt = now
  elseif not k.walkAt then
    return
  elseif want == false or along > -0.1 or now - k.walkAt > KICK.STAND_MS then
    -- (how it went, for the log: the game doesn't have to do with a push what the mod thinks)
    local a, b = k.walkFrom, o.pos
    KICK.say(string.format("walked %.1f m with the engine off, up to %.1f m/s",
      math.sqrt((b.x - a.x) ^ 2 + (b.y - a.y) ^ 2), k.walkFast))
    k.walkAt = nil
    return
  end
  k.walkFast = math.max(k.walkFast, -along)
  local miss = (want or 0) - along  -- (under zero: faster backwards)
  if want then k.walkI = clamp(k.walkI + KICK.WALK_I * miss * dt, -KICK.WALK_MOST, KICK.WALK_MOST) else k.walkI = 0 end
  local push = clamp(KICK.WALK_P * miss + k.walkI, -KICK.WALK_MOST, KICK.WALK_MOST) * dt
  try("ENTITY::APPLY_FORCE_TO_ENTITY_CENTER_OF_MASS", car, 1, {x = o.F.x * push, y = o.F.y * push, z = o.F.z * push},
    false, false, true, false)
end

-- each frame on the bike; true while the engine is kept off
function KICK.tick(now, dt, car, pad, throttle, brake)
  local k = S.kick
  if not k then return false end
  if k.startedAt then
    -- kicked over: kept running for a moment, then the engine is the game's
    if now - k.startedAt > KICK.HOLD_MS then S.kick = nil else KICK.engine(car, true, true) end
    return false
  end
  -- (turned off in the menu, or nothing left to kick with: the game's own start)
  if not cfg.kickstart or not (pad or KEYS.on()) then
    KICK.leave()
    return false
  end
  local held = KICK.engine(car, false, false)
  if held == nil then  -- (the bike is gone from under him)
    S.kick = nil
    return false
  end
  if not held then
    k.fails = k.fails + 1
    if k.fails >= 3 then KICK.give("the game didn't take the engine being turned off") end
    return S.kick ~= nil
  end
  KICK.walk(now, dt, car, throttle, brake)
  if throttle > 0.5 then k.gasMs = k.gasMs + dt * 1000 end
  if k.gasMs > 800 and S.speed > k.v0 + 4 then
    KICK.give(string.format("the engine didn't stay off (%.0f m/s on the throttle)", S.speed))
    return false
  end
  if throttle > 0.2 then
    k.showUntil = now + KICK.SHOW_MS
    if k.done == 0 and not KICK.hinted then
      k.waitMs = (k.waitMs or 0) + dt * 1000
      if k.waitMs > KICK.HINT_MS then KICK.hint() end
    end
  end
  -- whose lever it is: the keys' from a press of one, the stick's from a touch of the controller
  local y  -- (over zero: up)
  if S.keyBack or S.keyForward then
    S.keys, y = true, S.keyBack and -1 or 1
  else
    if pad and KICK.touched(pad) then S.keys = false end
    y = -stickY(pad)
  end
  k.y = y
  local side = y >= KICK.FAR and 1 or (y <= -KICK.FAR and -1 or 0)
  if (k.showUntil or 0) <= now then
    k.side = nil  -- (where the stick was before the display came up is nothing to it)
  elseif side ~= 0 then
    -- from the top to the bottom: how long since it was last seen at the top
    if side == -1 and k.side == 1 then
      local ms = now - k.leftAt
      if ms <= (S.keys and KICK.KEYS_MS or KICK.STROKE_MS) then
        KICK.kicked(now, car, ms)
      else
        k.word, k.wordUntil = S.keys and "FASTER" or "HARDER", now + KICK.WORD_MS
      end
    end
    k.showUntil = now + KICK.SHOW_MS
    k.side, k.leftAt = side, now
  end
  return not k.startedAt
end

-- What the display says under the lever just now: what to do; for a moment AGAIN after a kick that didn't start
-- it, or HARDER after a stroke that was too slow to be one; and STARTED as the engine fires.
function KICK.says(k, now)
  if k.startedAt then return "STARTED" end
  return (k.wordUntil or 0) > now and k.word or S.keys and KICK.keysHow() or KICK.HOW
end
function KICK.keysHow()
  KICK.keysText = KICK.keysText or "PRESS " .. cfg.keys.key_lean_forward[1] .. ", THEN " .. cfg.keys.key_lean_back[1]
  return KICK.keysText
end

-- The kick's display, where the balance dial sits. The word KICK and, right of it, the lever's way: a straight row
-- of dots from top to bottom with the lever on it, a bright dot that goes where the left stick goes (up at the top,
-- at rest in the middle, level with the word, down at the bottom). Under them, small, what KICK.says: HARDER in
-- red, and as the engine fires all of it green, the lever at the bottom. The lettering is Bahnschrift (ViceHook's
-- fonts 2 and 3), plain, as when the kickstart first came.
-- (LEVER_X, LEVER_Y: where the row's middle is from the dial's, in the dial's pixels. The word's letters stand a
-- little under the middle of their line, and the row is level with the letters.)
function KICK.draw(g, now)
  local k = S.kick
  if not k then return end
  local done = k.startedAt ~= nil
  if done and now - k.startedAt > KICK.DONE_MS then return end
  if not done and (k.showUntil or 0) <= now then return end
  S.drew = true
  local cx, cy = cfg.meter_x, cfg.meter_y
  local x, y, half = cx + g.W(KICK.LEVER_X), cy + g.H(KICK.LEVER_Y), g.H(DIAL.R)
  for i = -4, 4 do DIAL.dot(g, x, y + half * i / 4, 4, 0xFFFFFFB0) end
  DIAL.dot(g, x, y - half * (done and -1 or clamp(k.y or 0, -1, 1)), 11, done and GREEN or WHITE)
  vh.draw.text("KICK", cx - g.W(8), cy - g.H(9), g.H(18), done and GREEN or WHITE, 1, 2)
  local word = KICK.says(k, now)
  local slow = word == "HARDER" or word == "FASTER"
  vh.draw.text(word, cx, cy + g.H(DIAL.R + 20), g.H(14), done and GREEN or (slow and RED or DIM), 1, 3)
end

local function drawHopCharge(g)
  S.drew = true
  local w, h = 160, 6
  local x, y = 0.5 - g.W(w) / 2, 0.86
  vh.draw.rect(x, y, g.W(w), g.H(h), 0x0A0A0EB0)
  vh.draw.rect(x, y, g.W(w * (S.hop.charge or 0)), g.H(h), (S.hop.charge or 0) >= 1 and GREEN or WHITE)
end

-- A wheelie's result, under where its dial was: its length in white and under that, small, the longest so far (in
-- green when this one is it); or, in red, that it was lost. Drawn from the frame and not from the bike's tick: a
-- rider thrown off by a loop-out still reads it.
local function drawResult(now)
  local sh = S.shown
  if not sh then return end
  if now >= sh.untilAt then S.shown = nil return end
  if S.paused or S.faded or S.shy or not (cfg.readout and cfg.mod_on and HAS.draw) then return end
  S.drew = true
  local g = geometry()
  local cx, y = cfg.meter_x, cfg.meter_y + g.H(DIAL.R + 24)
  if sh.lost then return DIAL.write(sh.lost, cx, y + g.H(8), g.H(24), RED, 1) end
  if not sh.big then
    local what = sh.stoppie and "STOPPIE" or "WHEELIE"
    sh.big = sh.m .. " m"
    sh.small = sh.best and what .. "  NEW BEST" or what .. "  BEST " .. sh.was .. " m"
  end
  DIAL.write(sh.big, cx, y + g.H(7), g.H(26), WHITE, 1)
  DIAL.write(sh.small, cx, y + g.H(45), g.H(14), sh.best and GREEN or DIM, 1)
end

-- (Nothing over a screen faded to black or one of the game's own menus: SHY; and the game paused, the bike's tick
-- doesn't get here.)
local function hud(now)
  if not HAS.draw or S.faded or S.shy or not (S.wh or S.hop or S.kick) then return end
  local g = geometry()
  if cfg.hud and S.wh and (S.wh.b or S.wh.upB) then
    S.drew = true
    drawBalance(g, now)
  end
  if cfg.hud and S.hop and (S.hop.charge or 0) > 0.05 then drawHopCharge(g) end
  if S.kick and not S.wh then KICK.draw(g, now) end
end

-- ---- the bike: setting up, and each frame -------------------------------------------------------------------------

-- What kind of bike a vehicle is (nil: none), its model's name, and how a motorbike was known.
local function kindOf(car, me)
  local key = vh.model_key and vh.model_key(car)
  local name = key and vh.model_name and vh.model_name(key)
  local found = vh.store.get("bikes", {})
  local how = "by name"
  local bike = name and MOTORBIKES[name] == true
  if not bike and try("PED::IS_PED_ON_ANY_BIKE", me) == true then bike, how = true, "the game says so" end
  if not bike and name and type(found) == "table" and found[name] == true then bike, how = true, "by its lean" end
  -- Whatever the game calls a bike is one here: every motorbike, and a quad the lists don't know rides as a
  -- motorbike (the game has no native that tells them apart; quad_models in config.lua adds a name).
  local kind
  if name and NOT_BIKES[name] then kind = nil
  elseif name and QUADS[name] then kind = KIND.quad
  elseif name and BICYCLES[name] then kind = KIND.bicycle
  elseif bike then kind = KIND.motorbike end
  return kind, name, how
end

local function setUp(car, me)
  SAVE.now()
  local kind, name, how = kindOf(car, me)
  S.name = name
  S.look = nil
  S.kind = kind
  S.skip = kind == nil or (name and SKIP[name]) == true
  S.wh, S.lift, S.setDown, S.hop, S.hopPush, S.loopOut = nil, nil, nil, nil, nil, nil
  S.prevO, S.w, S.vz, S.airSince = nil, {p = 0, y = 0, r = 0}, 0, nil
  S.pc, S.pcUsed, S.hag, S.restHag, S.quietUntil = nil, false, nil, nil, 0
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
-- a slope, where it turns any way or not at all. (Asked only for the lean, a car driven over slopes was taken for a
-- motorbike.)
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
    local found = vh.store.get("bikes", {})
    if type(found) ~= "table" then found = {} end
    found[S.name] = true
    vh.store.set("bikes", found)
  end
  vh.log(string.format("%s: %s leans into its turns like a motorbike: taken for one from now on (skip_models in " ..
    "config.lua if it isn't)", TAG, S.name or "this vehicle"))
  return true
end

local function debugLine(now)
  if not cfg.debug or now - S.dbgAt < 100 then return end
  S.dbgAt = now
  vh.log(string.format("%s debug: v %.1f vz %.1f pitch %.1f roll %.1f w %.2f/%.2f/%.2f air %s all %s wh %s b %s",
    TAG, S.speed, S.vz, S.pitch / RAD, S.roll / RAD, S.w.p, S.w.y, S.w.r, tostring(S.inAir), tostring(S.onAll),
    S.wh and S.wh.kind or "-", S.wh and S.wh.b and string.format("%.2f", S.wh.b) or "-"))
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
    S.vz = S.vz + (mz / dt - S.vz) * math.min(1, dt * 25)
    -- a jump in place far beyond the bike's speed: a respawn or a teleport, nothing to measure from
    if math.sqrt(mx * mx + my * my + mz * mz) > 6 + 2 * speed * dt then
      S.w, S.vz, wWas = {p = 0, y = 0, r = 0}, 0, nil
      S.wh = nil
    end
  else
    S.w, wWas = {p = 0, y = 0, r = 0}, nil
  end
  S.prevO = {pos = pos, F = F, R = R, U = U}
  S.pos = pos
  S.pitch = math.asin(clamp(F.z, -1, 1))
  S.roll = math.asin(clamp(-R.z, -1, 1))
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
  S.inAir = air == true
  pushCheck(car, wWas, now)
  return true
end

-- Asks for ViceWheelie.asi until it answers; after half a minute of silence it isn't there.
local function hello(now)
  if S.plugin ~= nil or now - S.helloAt <= 2000 then return end
  S.hellos, S.helloAt = S.hellos + 1, now
  vh.emit("vicewheelie:hello", {})
  if S.hellos >= 15 then
    S.plugin = false
    vh.log(TAG .. ": ViceWheelie.asi didn't answer: the mod's buttons still do their usual job too. Everything " ..
      "else works without it.")
  end
end

-- The time since the last tick. The game draws frames the mod isn't run on (one in twenty in rides' recordings, one
-- in three at times), and the game's frame time is only the last frame's: so the frames since the last tick are
-- counted by the game's timer, and the tick is that many frame times long. Turning speeds are worked out over this.
local function frameDt(now)
  local step = clamp(((S.lastNow and now - S.lastNow) or 16) / 1000, 0.001, 0.1)
  S.lastNow = now
  local ft = try("MISC::GET_FRAME_TIME")
  ft = type(ft) == "number" and ft == ft and ft > 0.002 and ft < 0.25 and ft or nil
  local gt = S.clock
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

local function pausedNow(now)
  local gt = S.clock
  if type(gt) ~= "number" then return false end
  if gt ~= S.gameTime then
    if S.gameTime then S.gameTimeMoves = math.min(S.gameTimeMoves + 1, 10) end
    S.gameTime, S.gameTimeAt = gt, now
  end
  return S.gameTimeMoves >= 3 and now - S.gameTimeAt > 150
end

local function leave(now)
  -- (first of all: with no bike the mod holds no engine off, and keeps no button from the game but the open menu's)
  KICK.leave()
  S.ready = false
  release(now)
  S.wh, S.lift, S.setDown, S.hop, S.hopPush, S.loopOut = nil, nil, nil, nil, nil, nil
  S.pc, S.pushed = nil, nil
  SAVE.now()
  recWrite(now)
end

-- Vice Bike, the mod this one grew out of, moves the same bikes and has the same menu keys. It says every half
-- second that it is there ("vicebike:alive"). While it is switched on the bike is left to it, so the two never push
-- one bike, and the rider is told once to take it out.
local RIVAL_MS = 3000
local function rivalOn(now) return S.rivalAt ~= nil and now - S.rivalAt < RIVAL_MS end

-- Switched off in its menu the mod does nothing at all. Once in a run it says so, the first time the rider is then
-- seen getting on a bike: the menu opens with its cursor on that switch, so a slip of the thumb turns the mod off,
-- and nothing else would ever say why the bike has no wheelies. (Looked at once a second: off is off.)
local function offNote(now)
  if S.offSaid or now - (S.offAt or -1e9) < 1000 then return end
  S.offAt = now
  local me = try("PLAYER::PLAYER_PED_ID")
  local car = me and try("PED::GET_VEHICLE_PED_IS_USING", me, false)
  local riding = car and car ~= 0 and try("VEHICLE::GET_PED_IN_VEHICLE_SEAT", car, -1) == me
  if not riding or not kindOf(car, me) then
    S.offFoot = true
    return
  end
  if not S.offFoot then return end  -- (already on it as the mod went off: he has just been told)
  S.offSaid = true
  local with = DIAL.opener()
  SHY.note(TAG .. " is switched off" .. (with and ": " .. with .. " opens its menu" or ""))
  vh.log(TAG .. ": on a bike with the mod switched off in its menu: said once")
end

-- The screen faded to black (a respawn, a shop, a mission's cut): the game is asked a few times a second. What the
-- mod draws would lie over the black too, so while it is faded nothing is drawn (hud, drawResult), and a wheelie's
-- result from before it doesn't come back after it.
DIAL.FADE_MS = 150
function DIAL.fade(now)
  if now - (S.fadeAt or -1e9) < DIAL.FADE_MS then return end
  S.fadeAt = now
  S.faded = try("CAM::IS_SCREEN_FADED_OUT") == true
  if S.faded then S.shown = nil end
end

local function tick(now)
  local paused = pausedNow(now)
  if paused ~= S.paused then
    S.paused = paused
    if paused then release(now) end
  end
  if paused then return end
  hello(now)
  if not cfg.mod_on or rivalOn(now) then
    if S.ready then leave(now) end
    S.onFoot = false  -- (what he gets on meanwhile isn't seen: no kickstart on it)
    if not cfg.mod_on then offNote(now) end
    return
  end
  S.offFoot = false
  DIAL.fade(now)
  local me = vh.native("PLAYER::PLAYER_PED_ID")
  S.me = me
  local car = me and vh.native("PED::GET_VEHICLE_PED_IS_USING", me, false)
  if car ~= S.car then
    leave(now)
    S.car = car
    S.fresh = car ~= nil and S.onFoot == true  -- (seen getting on it: the kickstart's bike)
    S.onFoot = false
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
  local dt = frameDt(now)  -- (only for a vehicle he drives: nothing else asks)
  if not S.ready then setUp(car, me) end
  if S.skip then
    S.fresh = false
    release(now)
    if not S.kind and not (S.name and (NOT_BIKES[S.name] or SKIP[S.name])) and lookAgain(car, me, now, dt) then
      S.ready = false
    end
    return
  end
  if not motion(car, now, dt) then return end
  if S.unsaved and S.speed < 0.5 and not S.inAir then SAVE.now() end

  local pad = S.pad
  local throttle, brake = pedals(pad)
  -- The wheelie the mod carries is balanced with the stick or the lean keys: with no controller and no such keys the
  -- wheelie is the game's own with the dial as its guide. (A controller not read for a moment is still there.)
  local gone = KEYS.tick(now, dt, pad, throttle, brake)
  KEYS.hint(now, gone)
  -- The kickstart: until the engine is kicked into life there are no wheelies and no hops, and no button of the
  -- ride's is kept from the game: only the kick's display.
  if S.fresh then
    S.fresh = false
    KICK.arm(car, now, pad)
  end
  if KICK.tick(now, dt, car, pad, throttle, brake) then
    if S.plugin then sendState(now, hideMask(true)) end
    S.wh, S.lift, S.hop = nil, nil, nil
    hud(now)
    return
  end
  local guide = cfg.wheelie_guide or (gone and not S.keys)
  if guide ~= S.guide then
    -- the wheelie changes hands: one that is up counts as far as it got, and nothing of the old kind is left to do
    if S.wh then wheelieEnd(now, "handed over") end
    S.lift, S.setDown, S.loopOut = nil, nil, nil
    S.guide = guide
  end
  local hopBtn = hopButton()
  -- R3, if config.lua puts the hop there, is the game's look-back camera too. ViceWheelie.asi keeps the button from
  -- the game; the game is also asked not to look back while the hop is on (it doesn't always listen: that is what
  -- the plugin is for).
  if cfg.hop and hopBtn == "rs" then
    try("PAD::DISABLE_CONTROL_ACTION", 0, WH.LOOK_BEHIND, true)
  end
  local hopDown = cfg.hop and ((hopBtn ~= "" and pad and pad[hopBtn] == true) or S.keyHop) or false
  local hopWas = S.hopWas or false
  S.hopWas = hopDown

  if S.plugin then sendState(now, hideMask()) end

  S.pcUsed = false
  hopTick(now, car, hopDown, hopWas, FLICK.tick(now, pad, brake))
  -- (in the air the bike is the game's: only a wheelie that is on is looked at, for how long it has been off the
  -- ground)
  if not afterWheelie(now, dt, car) and (not S.inAir or S.wh) then
    wheelieTick(now, dt, car, pad, throttle, brake)
  end
  if not S.pcUsed then S.pc = nil end

  hud(now)
  debugLine(now)
  recTick(now, dt, pad, throttle, brake)
end

-- ---- the menu ------------------------------------------------------------------------------------------------------

local STEPS = {wheelie_difficulty = 1, hop_height = 0.1, hop_height_bicycle = 0.1, hop_height_quad = 0.1}
local DIMC, HEADC = 0xB0B0B8FF, 0xFFD060FF
local MENU_ROWS = 19   -- the rows under the top one, about

-- A row's description: one line at the menu's foot, for the row the cursor is on. {how the row's label begins, what
-- the line says}: the first that fits is taken; a third is for a rider on the keyboard. (Short: the
-- window is 27 % of the screen wide, some fifty letters.)
-- The rows' names say what a thing is, in two or three words, and this line what it does.
DIAL.TIPS = {
  {"Vice Wheelie (everything)", "The whole mod, on or off"},
  {"Balance wheelies", "You hold the balance. Off: the game's own wheelie"},
  {"Wheelie start assist", "Full throttle + stick back lifts the front wheel",
    "Always on when you ride on the keyboard"},
  {"Stoppie start assist", "Hard brake + stick forward lifts the back wheel",
    "Always on when you ride on the keyboard"},
  {"Difficulty", "Higher: less help and a livelier needle"},
  {"Flip over when too far back", "Off: the front only drops, the bike never flips"},
  {"Bunny hop", "Flick the left stick from bottom to top",
    "Hold its key for a higher hop, let go to jump"},
  {"Hop height", "How high a full hop goes, in metres"},
  {"Bikes need a kick to start", "Hold the throttle: left stick up, then down",
    "Hold the throttle: lean key forward, then back"},
  {"Balance dial", "The round dial beside the bike in a wheelie"},
  {"Wheelie length", "Its metres and your best, as a wheelie ends"},
  {"Reset all settings", "Every setting back to the config file's value"},
  {"Close", "Closes the menu"},
}
function DIAL.tip()
  local row, says = DIAL.hotRow, ""
  if type(row) == "string" then
    for _, t in ipairs(DIAL.TIPS) do
      if row:sub(1, #t[1]) == t[1] then says = S.keys and t[3] or t[2] break end
    end
  end
  vh.ui.label(says, DIAL.MENU.dim)
end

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

local function statusLine(now)
  if rivalOn(now) then return "Vice Bike is on too: this mod waits. Take Vice Bike out." end
  if not S.kind and not S.car then return "Get on a bike, a quad or a bicycle" end
  if S.kick and not S.kick.startedAt then return "Engine off: hold the throttle and kick it over" end
  local button = cfg.hop and hopButton() ~= ""
  if button and S.plugin == false then return "No ViceWheelie.asi: the hop button does its usual job too" end
  if button and S.plugin and not S.hooked then
    return "ViceWheelie.asi isn't keeping the hop button from the game"
  end
  if S.guide and not cfg.wheelie_guide then return "No controller: the game's own wheelie, the dial as a guide" end
  if S.keys and not S.guide then return "Keyboard: " .. KEYS.says() end
  return string.format("Longest wheelie %d m, stoppie %d m", S.best.wheelie, S.best.stoppie)
end

local function menu(now)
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
      vh.ui.checkbox("Vice Wheelie (everything)", cfg.mod_on)
      for _ = 1, MENU_ROWS do vh.ui.label("") end
      return
    end
    local all = vh.ui.checkbox("Vice Wheelie (everything)", cfg.mod_on)
    if all ~= cfg.mod_on then
      keep("mod_on", all)
      SHY.note(all and "Vice Wheelie ON" or "Vice Wheelie OFF: the game as it comes")
    end
    if not cfg.mod_on then
      if vh.ui.button("Close") then S.closeMenu = true end
      DIAL.tip()
      return
    end
    vh.ui.label(statusLine(now), DIMC)
    vh.ui.label("WHEELIES", HEADC)
    -- The wheelie the mod carries, the rider keeping its balance (and then its settings), or with the switch off
    -- the game's own wheelie with the dial as a guide. (The setting is the other way round: wheelie_guide.)
    local balance = vh.ui.checkbox("Balance wheelies", not cfg.wheelie_guide)
    if balance == cfg.wheelie_guide then keep("wheelie_guide", not balance) end
    if cfg.wheelie_guide then
      vh.ui.label("   The game's own wheelie, the dial as a guide", DIMC)
    else
      checkbox("wheelie_assist", "Wheelie start assist")
      checkbox("stoppie_assist", "Stoppie start assist")
      -- one difficulty, harder upwards like any other: the help and the needle's liveliness both come from it
      if slider("wheelie_difficulty", "Difficulty") then
        cfg.wheelie_difficulty = math.floor(cfg.wheelie_difficulty + 0.5)
        applyLevel(cfg)
      end
      vh.ui.label("   " .. cfg.wheelie_difficulty .. " of 10: " .. LEVEL_NAME[cfg.wheelie_difficulty] ..
        " (higher is harder)", DIMC)
      checkbox("loop_out", "Flip over when too far back")
    end
    vh.ui.label("BUNNY HOP", HEADC)
    checkbox("hop", "Bunny hop")
    if cfg.hop then
      slider(S.kind == KIND.bicycle and "hop_height_bicycle" or S.kind == KIND.quad and "hop_height_quad"
        or "hop_height", "Hop height")
    end
    vh.ui.label("KICKSTART", HEADC)
    checkbox("kickstart", "Bikes need a kick to start")
    vh.ui.label("DISPLAY", HEADC)
    checkbox("hud", "Balance dial")
    checkbox("readout", "Wheelie length")
    if vh.ui.button("Reset all settings") then
      vh.store.delete("menu")
      cfg = loadConfig()
      reset = true
      SHY.note(TAG .. ": every setting is back at its default")
    end
    if vh.ui.button("Close (" .. (DIAL.onPad() and DIAL.button("b") or cfg.key_menu ~= "" and cfg.key_menu or "Esc") ..
        ")") then S.closeMenu = true end
    DIAL.tip()
  end)
  if tinted > 0 then vh.ui.pop_color(tinted) end
  if reset then S.ready = false end
  if not open or S.closeMenu then
    S.menuOpen, S.closeMenu = false, false
    vh.ui.focus(nil)
  end
end

-- The menu's own keys: F11, and R1 + D-pad down held for half a second (key_menu and pad_menu in config.lua).
-- (BYPAD: with the pad's buttons, whose arrow is the mod's.)
local function toggleMenu(byPad)
  if not HAS.ui then return vh.notify(TAG .. ": this ViceHook has no in-game windows (needs 0.12 or newer)") end
  -- (not over the pause menu, the map or one of the arrows' menus: DIAL.menuShut, SHY)
  if not S.menuOpen and (S.paused or S.shyUntil or (S.shy and byPad ~= true)) then return end
  S.menuOpen = not S.menuOpen
  S.menuTop = S.menuOpen  -- the cursor starts on the top row every time
  vh.ui.focus(S.menuOpen and MENU or nil)
end

-- The game paused (the pause menu, the map): the mod's menu leaves the screen and gives the keys and the pad back,
-- so nothing of the mod's lies over the game's own screens. It stays shut until it is opened again with the game
-- running: its key and the pad's buttons don't open it over a pause. What it had changed is kept, as with any
-- closing.
function DIAL.menuShut()
  if not S.menuOpen then return end
  S.menuOpen, S.closeMenu, S.menuDrain = false, false, nil  -- (its buttons are the game's screen's at once)
  pcall(vh.ui.focus, nil)
end

local PAD_MENU_MS = 500
local function padMenu(now)
  local chord = cfg.menu_chord
  local pad = not S.paused and S.pad or nil
  -- (when the controller was last in the rider's hands: the kickstart asks, as he gets on a bike)
  if pad and now - (S.padUsedAt or -1e9) >= 250 and KICK.touched(pad) then S.padUsedAt = now end
  local all = pad ~= nil and chord ~= nil
  if all then for _, b in ipairs(chord) do all = all and pad[b] == true end end
  -- (an arrow that was down well before the other button is the game's: its menu is up, and R1 works that one)
  if all and not S.menuHeld and not S.menuOpen and S.arrowAt and now - S.arrowAt > SHY.GRACE_MS then all = false end
  if all then
    S.arrowOurs = true
    S.menuHeld = S.menuHeld or now
    if not S.menuDone and now - S.menuHeld >= PAD_MENU_MS then
      S.menuDone = true
      toggleMenu(true)
    end
  else
    S.menuHeld, S.menuDone = nil, false
  end
end

-- ---- the game's own screens ---------------------------------------------------------------------------------------

-- Nothing of the mod's lies over the game's own screens and menus: not its menu, the dial, the hop's bar, the
-- kick's display, a wheelie's length or a note. There are two kinds.
--
-- The pause menu and the map hold the game's scripts, and ViceHook runs its mods from one of them: no frame of the
-- mod's runs while such a screen is up, and ViceHook goes on showing the last picture the mod drew. So the picture
-- has to be gone before the screen comes. Options opens the pause menu and Share (or the touchpad) the map: from the
-- frame one of them is seen down the menu is shut and nothing is drawn, until MS after it was last down (no screen
-- came after all) or until frames that stopped for GAP come again (one did). ViceWheelie.asi makes it certain: while
-- it is told that something of the mod's is on the screen ("vicewheelie:shown") it holds such a press back from the
-- game until the picture is gone, a frame or two, and tells the mod of it ("vicewheelie:hold": the touchpad too,
-- which vh.pad doesn't give). Escape counts as well, but in the mod's menu, where it is that menu's own key.
-- (Before 1.3.0 a pause was looked for in the game's clock alone: pausedNow. No frame runs that could see it.)
--
-- The D-pad's arrows held down, left and right are the game's Quick Navigation, vehicle menu and partner menu. The
-- game runs on under those: nothing is drawn while an arrow is down, from its first frame, and for AFTER_MS more
-- when it was held long enough for its menu to have come. Not while the arrows are the mod's: in its own menu, and
-- held with R1 for it.
SHY.MS, SHY.GAP, SHY.BUTTONS, SHY.KEY = 2000, 400, {"start", "back"}, "ESCAPE"
-- (the keys that are those buttons in a runner's own bindings, asked for only while something of the mod's is up)
SHY.KEYS, SHY.ARROW_KEYS = {"V"}, {"DOWN", "LEFT", "RIGHT", "E"}
SHY.ARROWS, SHY.GRACE_MS, SHY.HOLD_MS, SHY.AFTER_MS = {"down", "left", "right"}, 150, 200, 400
SHY.late = 0

function SHY.anyKey(names)
  if not vh.key_down or not (S.drewLast or S.shy) then return false end
  for _, k in ipairs(names) do
    local good, down = pcall(vh.key_down, k)
    if good and down == true then return true end
  end
  return false
end

-- The buttons of the pause menu and the map: sets S.shyUntil while such a screen may be coming.
function SHY.screens(now, pad)
  local gap = S.frameAt and now - S.frameAt or 0
  S.frameAt = now
  local down = S.shyAsk == true  -- (a press the plugin holds back)
  S.shyAsk = nil
  if pad then for _, b in ipairs(SHY.BUTTONS) do down = down or pad[b] == true end end
  if SHY.KEY and vh.key_down then
    local good, esc = pcall(vh.key_down, SHY.KEY)
    if not good then SHY.KEY = nil end  -- (a ViceHook that doesn't know the key's name)
    esc = good and esc == true
    -- (a press that began in the mod's menu is that menu's until the key is let go)
    if not esc then S.escMenu = false elseif S.menuOpen then S.escMenu = true end
    down = down or (esc and not S.escMenu)
  end
  down = down or SHY.anyKey(SHY.KEYS)
  if gap > SHY.GAP then
    if S.drewLast and SHY.late < 5 then
      SHY.late = SHY.late + 1
      vh.log(string.format("%s: no frames for %.1f s (the pause menu, the map, or the game out of view) with the " ..
        "mod's picture still up as that came", TAG, gap / 1000))
    end
    S.shyUntil, S.shyWait = nil, down
  end
  -- (the press that closed the screen, still down: it counts for nothing until it is let go)
  if S.shyWait then
    S.shyWait = down
    return
  end
  if down then S.shyUntil = now + SHY.MS
  elseif S.shyUntil and now >= S.shyUntil then S.shyUntil = nil end
end

-- The arrows: since when one is down (S.arrowAt), and whether it is the mod's until it is let go (S.arrowOurs: also
-- padMenu).
function SHY.arrows(now, pad)
  local down = false
  if pad then for _, b in ipairs(SHY.ARROWS) do down = down or pad[b] == true end end
  -- (the arrow keys work the mod's own menu)
  if not down and not S.menuOpen then down = SHY.anyKey(SHY.ARROW_KEYS) end
  if down then
    S.arrowAt = S.arrowAt or now
    if S.menuOpen and S.plugin and S.hooked then S.arrowOurs = true end
  else
    if S.arrowAt and not S.arrowOurs and now - S.arrowAt >= SHY.HOLD_MS then S.arrowUntil = now + SHY.AFTER_MS end
    S.arrowAt, S.arrowOurs = nil, nil
  end
end

-- After those two and the pad's menu buttons: is the mod to keep off the screen in this frame (S.shy)? Its menu is
-- shut then. Without the plugin the arrows work the menu and the game both: a tap is let be, held it is the game's.
function SHY.settle(now)
  if S.arrowUntil and now >= S.arrowUntil then S.arrowUntil = nil end
  local arrow = S.arrowAt ~= nil and not S.arrowOurs
  if arrow and S.menuOpen and now - S.arrowAt < SHY.HOLD_MS then arrow = false end
  S.shy = S.shyUntil ~= nil or S.arrowUntil ~= nil or arrow
  if S.shy then DIAL.menuShut() end
  if S.shyUntil and S.unsaved then SAVE.now() end
end

function SHY.drawNote(now)
  local n = SHY.said
  if not n then return end
  if now - n.at >= SHY.NOTE_MS then SHY.said = nil return end
  if S.shy or S.paused or S.faded then return end
  S.drew = true
  DIAL.write(n.text, 0.5, 0.05, geometry().H(24), WHITE, 1)
end

-- Other mods work the pad too: Circle and Square in this menu shifted another mod's gears. ViceMenu says as it opens
-- and closes ("menu_opened", "menu_closed"), and mods that listen keep their hands still in between; so this menu says
-- the same two, with its name in them. It has closed only once the buttons that worked it are up: the press that shut
-- it is nobody else's, nor the game's (hideMask). While another mod's menu is open its "closed" is left to it.
function SHY.menuTell(force)
  if S.menuOpen then S.menuDrain = true
  elseif S.menuDrain then
    local down = false
    if S.pad and not force then for _, b in ipairs(SHY.MENU_BUTTONS) do down = down or S.pad[b] == true end end
    S.menuDrain = down
  end
  local on = S.menuOpen or S.menuDrain == true
  if on == (S.menuTold == true) and not S.menuAgain then return end
  S.menuTold = on
  if on or not (S.otherMenu or S.menuAgain) then
    vh.emit(on and "menu_opened" or "menu_closed", {by = "vice-wheelie"})
  end
  S.menuAgain = nil
end

-- What the plugin is told: whether anything of the mod's was drawn in this frame, on every change and a few times a
-- second while something is (it stops going by it after 0.4 s of silence).
function SHY.tell(now)
  S.drewLast = S.drew
  if S.plugin ~= true then return end
  local on = S.drew and 1 or 0
  if on ~= (S.toldShown or 0) or (on == 1 and now - S.toldAt >= 150) then
    vh.emit("vicewheelie:shown", {on = on})
    S.toldShown, S.toldAt = on, now
  end
end

-- ---- keys, events, the frame ---------------------------------------------------------------------------------------

local function bind(key, label, fn)
  if type(key) ~= "string" or key == "" then return end
  local good, err = pcall(vh.hotkey, key, fn)
  if not good then vh.log(TAG .. ": can't use key " .. key .. " for " .. label .. ": " .. tostring(err)) end
end
bind(cfg.key_menu, "the menu", function() toggleMenu() end)

-- The plugin says it is there as soon as it is asked, and whether its filter is in the line at the pad's buttons: that
-- it gets into a few seconds after it loads, and says so then. (If it can't, its own line in ViceHook.log says why.)
vh.on("vicewheelie:plugin", function(_, v)
  local info = type(v) == "table" and v or {}
  local hooked = info.hooked == true
  S.padKind = tonumber(info.pad) or S.padKind
  -- (a stand-in for ViceHook, VISE's, may lack some of its drawing, which vh.has can't tell: plain drawing then)
  if info.gradient == false then HAS.gradient = false end
  if info.styled == false then HAS.styled = false end
  if S.plugin ~= true then
    vh.log(TAG .. ": ViceWheelie.asi" .. (type(info.build) == "string" and " " .. info.build or "") .. " is there")
    if (tonumber(info.version) or 1) < PLUGIN_PROTOCOL then
      vh.log(TAG .. ": ViceWheelie.asi is older than this mod knows: install the whole of this Vice Wheelie")
    end
  end
  if hooked ~= S.hooked and (S.hookSaid or 0) < 6 then
    S.hookSaid = (S.hookSaid or 0) + 1
    vh.log(TAG .. (hooked and ": ViceWheelie.asi keeps the mod's buttons from the game" or
      ": ViceWheelie.asi isn't keeping the mod's buttons from the game any more (its own line here says why)"))
  end
  S.plugin, S.hooked = true, hooked
end)

vh.on("vicewheelie:hold", function() S.shyAsk = true end)  -- (it holds a pause or map press back: SHY)

-- other menus: one that closes while this one is open, or a mod that has only just come, is told again
do
  local function other(v) return not (type(v) == "table" and v.by == "vice-wheelie") end
  vh.on("menu_opened", function(_, v) if other(v) then S.otherMenu = true end end)
  vh.on("menu_closed", function(_, v)
    if other(v) then S.otherMenu, S.menuAgain = nil, S.menuTold == true or nil end
  end)
  vh.on("mod_loaded", function() S.menuAgain = S.menuTold == true or nil end)
end

vh.on("vicebike:alive", function(_, v)
  if not S.rivalSaid then
    S.rivalSaid = true
    vh.log(TAG .. ": Vice Bike is installed too. Vice Wheelie takes its place: take Vice Bike out (the folder " ..
      "scripts\\vice-bike and ViceBike.asi). While Vice Bike is switched on, Vice Wheelie leaves the bike to it.")
    SHY.note(TAG .. ": Vice Bike is installed too. Take it out: Vice Wheelie takes its place.")
  end
  if type(v) == "table" and v.on == true then S.rivalAt = vh.ticks() end
end)

-- What is read once for the whole frame, the pad and the game's clock, and the game's screens and the menu's buttons.
local FRAME = {}
function FRAME.first(now)
  local pad = HAS.pad and vh.pad() or nil
  S.pad, S.clock = pad, HAS.game_time and vh.game_time() or nil
  SHY.screens(now, pad)
  SHY.arrows(now, pad)
  padMenu(now)
  SHY.settle(now)
  S.keyHop = S.ready and not S.menuOpen and KEYS.down("key_hop")
end

vh.on_frame(function()
  if S.failed then return end
  local now = vh.ticks()
  S.drew, S.sentFrame = false, false
  local good, err = pcall(FRAME.first, now)
  if good then good, err = pcall(tick, now) end
  if good and S.paused then DIAL.menuShut() end
  if good then good, err = pcall(drawResult, now) end
  if good and S.menuOpen then
    S.drew = true
    good, err = pcall(menu, now)
  end
  if good then good, err = pcall(SHY.drawNote, now) end
  if good then good, err = pcall(SHY.menuTell) end
  -- off a bike the tick says nothing to the plugin: the menu's buttons, then none
  if good and S.plugin and not S.sentFrame and not S.paused then
    local hide = hideMask(true)
    if hide ~= 0 or S.sentHide > 0 then good, err = pcall(sendState, now, hide) end
  end
  if good then good, err = pcall(SHY.tell, now) end
  if not good then
    S.failed = true
    pcall(release, now)
    pcall(SAVE.now)
    pcall(KICK.leave)  -- (an engine held off for its kick is the game's again)
    if S.menuOpen then pcall(vh.ui.focus, nil) end
    S.menuOpen = false
    pcall(SHY.menuTell, true)
    vh.log(TAG .. ": stopped after an error: " .. tostring(err))
    vh.notify(TAG .. " stopped after an error (see ViceHook.log). Save config.lua to start it again.")
  end
end)

vh.on_unload(function()
  pcall(release)
  pcall(KICK.leave)
  pcall(SAVE.now)
  if S.menuOpen then pcall(vh.ui.focus, nil) end
  S.menuOpen = false
  pcall(SHY.menuTell, true)
end)

-- What the mod is doing, for other mods (and the offline tests): a copy, so nothing can change it from outside.
vh.exports.state = function()
  local sh = S.shown
  return {
    kind = S.kind and S.kind.name,
    wheelie = S.wh and S.wh.kind, needle = S.wh and S.wh.b, distance = S.wh and S.wh.dist,
    spot = S.wh and S.wh.c, hold = S.wh and S.wh.hold, weight = S.wh and S.wh.weight,
    dial = S.wh and (S.wh.b or S.wh.upB), ideal = S.wh and S.wh.mid, target = S.pc and S.pc.target,
    guide = S.guide == true, level = cfg.wheelie_difficulty, assist = cfg.balance_assist,
    difficulty = cfg.balance_difficulty,
    hop = S.hop and S.hop.charge, hopGain = S.hopGain, groundGain = GROUND_GAIN,
    shown = sh and {metres = sh.m, lost = sh.lost, best = sh.best == true},
    best = {wheelie = S.best.wheelie, stoppie = S.best.stoppie},
    waiting = rivalOn(vh.ticks()), drew = S.drew == true, note = SHY.said and SHY.said.text,
    keys = S.keys == true, lean = S.keyLean,
    noteAt = SHY.said and SHY.said.at,
    kick = S.kick and {need = S.kick.need, done = S.kick.done, started = S.kick.startedAt ~= nil,
      shown = (S.kick.showUntil or 0) > vh.ticks(), word = KICK.says(S.kick, vh.ticks()), lever = S.kick.y},
  }
end

S.helloAt = vh.ticks()
vh.emit("vicewheelie:hello", {})
vh.log(string.format("%s %s loaded: hop on %s (button: %s, bicycles %s), kickstart %s, " ..
  "%s opens the menu; " ..
  "keyboard: lean back %s, forward %s, hop %s", TAG,
  VERSION,
  cfg.hop_flick and "the left stick's flick" or "no flick",
  PAD_NAME[cfg.pad_hop] or "none", PAD_NAME[cfg.pad_hop_bicycle] or "none",
  cfg.kickstart and "on" or "off", cfg.key_menu ~= "" and cfg.key_menu or "no key",
  cfg.keys.key_lean_back[1] or "none", cfg.keys.key_lean_forward[1] or "none", cfg.keys.key_hop[1] or "none"))

-- Vice Bike: wheelies, bunny hops, air tricks and a manual gearbox for motorbikes, quads and bicycles in GTA VI story
-- mode. https://github.com/Claus-GS/ViceBike (MIT licence)
--
-- A ViceHook Lua mod (it runs under ViceLua or ViceMenu). For the gears it uses Vice Shift's native plugin,
-- ViceShift.asi: the gearbox's limiter is the bike's own physics speed cap, which only a plugin can set, and the
-- plugin also keeps the mod's buttons from the game. Everything else works without it.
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
--   * A sequential gearbox for motorbikes and quads, as in Vice Shift, with a clutch whose pop brings the front up.
--
-- How it moves the bike. GTA VI has no natives for a bike's wheelie or its rider's lean that a script can set, and
-- setting an entity's speed fights the physics. What works is an impulse (APPLY_FORCE_TO_ENTITY, kind 1, scaled by the
-- vehicle's mass): two equal and opposite pushes at either end of the bike turn it without moving it. The mod measures
-- how fast the bike turns about each of its axes from where its nose and its top point frame by frame, and pushes it
-- towards the turning speed it wants; how much turn a push gives is learnt in the air, where nothing else turns the
-- bike, so it fits every bike and whatever the game makes of the numbers. A hop is one push straight up.

local VERSION = "0.1.0"
local TAG = "Vice Bike"
local MENU = "Vice Bike " .. VERSION
local PLUGIN_PROTOCOL = 2   -- what ViceShift.asi says in "viceshift:plugin"

-- ---- settings ----------------------------------------------------------------------------------------------------

local DEFAULTS = {
  mod_on = true,
  gears_on = true, gears = 6, quad_gears = 5, top_speed = 61.0, spacing = 0.72, shift_time = 0.06,
  protect_downshift = true, low_gear_pull = 1.35, clutch = true, clutch_kick = 1.4, limiter_buzz = true,
  units = "kmh",
  wheelie_assist = true, stoppie_assist = true, balance_point = 34, balance_point_bicycle = 28,
  balance_point_quad = 24, balance_difficulty = 1.0, loop_out = true, soft_set_down = true,
  pad_hop = "a", pad_hop_bicycle = "x", key_hop = "", hop_height = 1.1, hop_height_bicycle = 1.0,
  hop_height_quad = 0.7,
  air_control = true, pad_roll = "rb", flip_speed = 330, spin_speed = 400, roll_speed = 360, air_assist = true,
  landing_assist = true, stay_on = true, quad_flips = true, trick_slowmo = false,
  score = true, hud = true, hud_scale = 1.0,
  pad_up = "b", pad_down = "x", pad_clutch = "lb", pad_menu = "ls+rs",
  key_up = "PAGEUP", key_down = "PAGEDOWN", key_clutch = "", key_menu = "F12", invert_stick = false,
  skip_models = {}, debug = false,
}
local RANGES = {
  gears = {2, 8}, quad_gears = {2, 8}, top_speed = {20, 120}, spacing = {0.4, 1.2}, shift_time = {0, 0.4},
  low_gear_pull = {1, 2.5}, clutch_kick = {0, 3}, balance_point = {12, 60}, balance_point_bicycle = {12, 60},
  balance_point_quad = {10, 50}, balance_difficulty = {0.3, 2.5}, hop_height = {0.2, 2.5},
  hop_height_bicycle = {0.2, 2.5}, hop_height_quad = {0.2, 2.5}, flip_speed = {90, 720}, spin_speed = {90, 900},
  roll_speed = {90, 720}, hud_scale = {0.5, 2},
}
local CHOICES = {units = {kmh = true, mph = true}}
-- what the menu changes (kept in store.json's "menu")
local MENU_KEYS = {
  mod_on = true, gears_on = true, gears = true, quad_gears = true, spacing = true, shift_time = true,
  protect_downshift = true, low_gear_pull = true, clutch = true, clutch_kick = true, limiter_buzz = true,
  wheelie_assist = true, stoppie_assist = true, balance_point = true, balance_point_bicycle = true,
  balance_point_quad = true, balance_difficulty = true, loop_out = true, soft_set_down = true, hop_height = true,
  hop_height_bicycle = true, hop_height_quad = true, air_control = true, flip_speed = true, spin_speed = true,
  roll_speed = true, air_assist = true, landing_assist = true, stay_on = true, quad_flips = true,
  trick_slowmo = true, score = true, hud = true,
}

-- SDL_GamepadButton numbers (what ViceShift.asi's "hide" bits are), the buttons vh.pad() reads, and their names
local SDL_BUTTON = {a = 0, b = 1, x = 2, y = 3, back = 4, start = 6, ls = 7, rs = 8, lb = 9, rb = 10, up = 11,
  down = 12, left = 13, right = 14}
local PAD_READ = {a = true, b = true, x = true, y = true, lb = true, rb = true, ls = true, rs = true, up = true,
  down = true, left = true, right = true}
local PAD_NAME = {a = "Cross", b = "Circle", x = "Square", y = "Triangle", lb = "L1", rb = "R1", up = "D-pad up",
  down = "D-pad down", left = "D-pad left", right = "D-pad right", ls = "L3", rs = "R3"}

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
  local cfg = {}
  for k, v in pairs(DEFAULTS) do cfg[k] = v end
  local text = vh.read_file("config.lua")
  if text then
    local chunk, err = load(text, "=config.lua", "t", {math = math})
    local good, t = false, err
    if chunk then good, t = pcall(chunk) end
    if good and type(t) == "table" then
      for k, v in pairs(t) do accept(cfg, k, v, "config.lua") end
    else
      vh.notify(TAG .. ": config.lua has a mistake, using the defaults")
      vh.log(TAG .. ": config.lua: " .. tostring(t))
    end
  end
  local menu = vh.store.get("menu", {})
  if type(menu) == "table" then
    for k, v in pairs(menu) do if MENU_KEYS[k] then accept(cfg, k, v, "menu") end end
  end
  cfg.gears, cfg.quad_gears = math.floor(cfg.gears), math.floor(cfg.quad_gears)
  for _, k in ipairs({"pad_hop", "pad_hop_bicycle", "pad_roll", "pad_up", "pad_down", "pad_clutch"}) do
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
    vh.log(TAG .. ": pad_menu \"" .. cfg.pad_menu .. "\" isn't two or more pad buttons with + between them: L3 + R3")
    cfg.pad_menu, combo = DEFAULTS.pad_menu, {"ls", "rs"}
  end
  cfg.menu_combo = cfg.pad_menu ~= "" and combo or nil
  if cfg.pad_up ~= "" and cfg.pad_up == cfg.pad_down then
    vh.log(TAG .. ": pad_up and pad_down are the same button: back to Circle and Square")
    cfg.pad_up, cfg.pad_down = DEFAULTS.pad_up, DEFAULTS.pad_down
  end
  for _, k in ipairs({"pad_hop", "pad_clutch"}) do
    if cfg[k] ~= "" and (cfg[k] == cfg.pad_up or cfg[k] == cfg.pad_down) then
      vh.log(TAG .. ": " .. k .. " is a shift button too: none")
      cfg[k] = ""
    end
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
-- From ViceHook's spawn lists (GTA VI 1.0.2.1), as Vice Shift has them.
local BICYCLES = set({"aphid", "bmx", "cruiser", "crusher", "eboost", "erode", "lombike", "nimbe", "scorcher",
  "tribike"})
local NOT_BIKES = set({"mobilityscooter", "wheelchair"})
local QUADS = set({"blast", "blazer4", "verus"})
local SKIP = set(type(cfg.skip_models) == "table" and cfg.skip_models or {})

-- What each kind of bike is like. arm: how far ahead of and behind its middle a turning push is made (metres).
local KIND = {
  motorbike = {name = "motorbike", arm = 0.75, side = 0.35, hopKey = "hop_height", bpKey = "balance_point",
    gears = true, flips = true, wheelieRate = 10, stoppieRate = 20},
  bicycle = {name = "bicycle", arm = 0.55, side = 0.25, hopKey = "hop_height_bicycle", bpKey = "balance_point_bicycle",
    gears = false, flips = true, wheelieRate = 12, stoppieRate = 24},
  quad = {name = "quad", arm = 0.85, side = 0.55, hopKey = "hop_height_quad", bpKey = "balance_point_quad",
    gears = true, flips = true, wheelieRate = 8, stoppieRate = 16},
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
}

-- ---- maths ---------------------------------------------------------------------------------------------------------

local function clamp(x, a, b) if x < a then return a elseif x > b then return b end return x end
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
  gain = {p = 3.0, y = 3.0, r = 3.0}, pushed = nil, noRot = false, rotStrikes = 0, rotStrikeAt = nil,
  hopGain = 1.0,
  -- the gearbox
  gear = 1, n = 6, tops = {}, rpm = 0.15, cutUntil = 0, clutchIn = false, clutchCap = nil, kickUntil = 0,
  kickPower = 1, kickMs = 400, power = 1, powered = false, flash = nil, flashUntil = 0, limiting = false,
  buzzing = false, buzzOff = nil, wantUp = false, wantDown = false,
  -- the event bus: ViceShift.asi, and Vice Shift standing aside for bikes
  plugin = nil, hooked = false, capRefused = false, sentCap = -1, sentHide = -1, sentAt = 0, sending = false,
  yields = nil, aliveAt = -10000, helloAt = 0, hellos = 0, gearsSaid = false,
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

local function toUnits(ms) return ms * (cfg.units == "mph" and 2.23694 or 3.6) end

-- ---- the plugin's messages -----------------------------------------------------------------------------------------

local function sendState(now, cap, hide, force)
  cap = cap or 0
  if force or math.abs(cap - S.sentCap) > 0.01 or hide ~= S.sentHide or now - S.sentAt >= 200 then
    vh.emit("viceshift:state", {cap = cap + 0.0, hide = hide})
    S.sentCap, S.sentHide, S.sentAt = cap, hide, now
  end
  S.sending = true
end

local function bit(b) local n = SDL_BUTTON[b or ""] return n and (1 << n) or 0 end

-- the buttons kept from the game on this bike: the hop, and on a geared bike the shift buttons and the clutch
local function hideMask()
  if not S.ready or S.skip then return 0 end
  local m = 0
  if S.kind == KIND.bicycle then
    m = m | bit(cfg.pad_hop_bicycle)
  else
    m = m | bit(cfg.pad_hop)
    if S.geared then
      m = m | bit(cfg.pad_up) | bit(cfg.pad_down)
      if cfg.clutch then m = m | bit(cfg.pad_clutch) end
    end
  end
  if S.menuOpen then
    for _, b in ipairs({"up", "down", "left", "right", "a", "b", "x", "y"}) do m = m | bit(b) end
  end
  return m
end

local function buzzStop()
  if S.buzzing then try("PAD::STOP_CONTROL_SHAKE", 0) end
  S.buzzing, S.buzzOff = false, nil
end

local function setPower(car, p)
  if math.abs(p - S.power) < 0.02 and not (p == 1 and S.powered) then return end
  try("VEHICLE::SET_VEHICLE_CHEAT_POWER_INCREASE", car, p + 0.0)
  S.power, S.powered = p, p ~= 1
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
local function release(car, now)
  if car and S.powered then
    local good, exists = call("ENTITY::DOES_ENTITY_EXIST", car)
    if good and exists then call("VEHICLE::SET_VEHICLE_CHEAT_POWER_INCREASE", car, 1.0) end
  end
  S.power, S.powered, S.limiting, S.clutchIn, S.clutchCap, S.kickUntil = 1, false, false, false, nil, 0
  buzzStop()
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
-- without moving it. Each is an impulse in the bike's own axes, scaled by its mass. The mod asks for a turning speed
-- about each axis and pushes for it: G[axis] is how much turning speed a push of 1 m/s at the arm gives, learnt in the
-- air. A push is at most ROT_MOST in a frame.

local ROT_MOST = 0.45       -- m/s at each end in one frame
local GAIN_MIN, GAIN_MAX = 0.4, 25

local function rotPush(car, up, left, right)
  if S.noRot then return end
  local k = S.kind
  up, left, right = clamp(up or 0, -ROT_MOST, ROT_MOST), clamp(left or 0, -ROT_MOST, ROT_MOST),
    clamp(right or 0, -ROT_MOST, ROT_MOST)
  -- (entity, 1 = an impulse, the push, where, bone 0, push in the bike's axes, where in the bike's axes, scaled by
  -- its mass, no sound, scaled with slow motion)
  if math.abs(up) > 1e-4 or math.abs(left) > 1e-4 then
    try("ENTITY::APPLY_FORCE_TO_ENTITY", car, 1, {x = -left, y = 0.0, z = up}, {x = 0.0, y = k.arm, z = 0.0}, 0,
      true, true, true, false, true)
    try("ENTITY::APPLY_FORCE_TO_ENTITY", car, 1, {x = left, y = 0.0, z = -up}, {x = 0.0, y = -k.arm, z = 0.0}, 0,
      true, true, true, false, true)
  end
  if math.abs(right) > 1e-4 then
    try("ENTITY::APPLY_FORCE_TO_ENTITY", car, 1, {x = 0.0, y = 0.0, z = -right}, {x = k.side, y = 0.0, z = 0.0}, 0,
      true, true, true, false, true)
    try("ENTITY::APPLY_FORCE_TO_ENTITY", car, 1, {x = 0.0, y = 0.0, z = right}, {x = -k.side, y = 0.0, z = 0.0}, 0,
      true, true, true, false, true)
  end
  local was = S.pushed or {p = 0, y = 0, r = 0}
  S.pushed = {p = was.p + up, y = was.y + left, r = was.r + right}
end

-- WANT: the turning speeds wanted (rad/s) about the axes to steer, nil for one to leave alone. QUICK: how quickly to
-- get there (1/s), one number or one for each axis. The push for an axis is what takes the bike that share of the way
-- in this frame.
local function steer(car, want, dt, quick)
  local u = {}
  for _, a in ipairs({"p", "y", "r"}) do
    local t = want[a]
    if t then
      local q = type(quick) == "table" and quick[a] or quick or 12
      local dw = (t - S.w[a]) * math.min(1, dt * q)
      u[a] = dw / S.gain[a]
    end
  end
  if u.p or u.y or u.r then rotPush(car, u.p, u.y, u.r) end
end

-- Last frame's turning push against how the bike's turning changed since. In the air nothing else turns it, so that
-- is what a push gives: the gain moves a little towards it. On the ground a change far beyond any push, with nothing
-- hit, twice in a second, turns the pushes off until the mod is loaded again (a game that takes them wrongly).
local function pushCheck(car, wWas, now)
  local p = S.pushed
  S.pushed = nil
  if not p or not wWas then return end
  for _, a in ipairs({"p", "y", "r"}) do
    local u = p[a]
    local dw = S.w[a] - wWas[a]
    if S.inAir and S.air and math.abs(u) > 0.03 and S.airFrames and S.airFrames > 2 then
      local seen = dw / u
      if seen > 0 then
        S.gain[a] = clamp(S.gain[a] + (clamp(seen, GAIN_MIN, GAIN_MAX) - S.gain[a]) * 0.12, GAIN_MIN, GAIN_MAX)
      end
    end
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

-- ---- the gearbox ---------------------------------------------------------------------------------------------------
-- As Vice Shift's, smaller: each gear's top speed is the bike's speed cap (its rev limiter), set by ViceShift.asi.
-- A shift up has a short gap in drive; a downshift past the lower gear's top is refused. A short gear pulls harder
-- than the game's automatic would (the power multiplier, which works above 1), which lifts the front in first and
-- second. With the clutch held there is no drive and the revs follow the throttle; let out with the revs up, it
-- kicks, and the front comes up.

local IDLE = 0.15
local KICK_MS = 400

local function gearTops(vmax, n)
  local t = {}
  for g = 1, n do t[g] = vmax * (g / n) ^ cfg.spacing end
  return t
end

local function bestGear(speed)
  for g = 1, S.n do if speed < S.tops[g] * 0.9 then return g end end
  return S.n
end

local function flash(kind, now) S.flash, S.flashUntil, S.flashAt = kind, now + 350, now end

local function pedals(pad)
  local throttle = pad and type(pad.rt) == "number" and pad.rt or 0
  local brake = pad and type(pad.lt) == "number" and pad.lt or 0
  if throttle < 0.05 and try("PAD::IS_CONTROL_PRESSED", 0, INPUT_ACCELERATE) == true then throttle = 1 end
  if brake < 0.05 and try("PAD::IS_CONTROL_PRESSED", 0, INPUT_BRAKE) == true then brake = 1 end
  return throttle, brake
end

local function gearbox(now, dt, car, throttle, pressed, held)
  local speed = S.speed
  -- shifts
  local up = S.wantUp or pressed[cfg.pad_up]
  local down = S.wantDown or pressed[cfg.pad_down]
  S.wantUp, S.wantDown = false, false
  if up then
    if S.gear < S.n then
      S.gear = S.gear + 1
      if not S.clutchIn then S.cutUntil = now + cfg.shift_time * 1000 end
      flash("up", now)
    else
      flash("rev", now)
    end
  elseif down then
    if S.gear > 1 and not (cfg.protect_downshift and speed > S.tops[S.gear - 1] * 1.02 and not S.reversing) then
      S.gear = S.gear - 1
      flash("down", now)
    else
      flash("rev", now)
    end
  end
  -- the clutch
  local clutch = cfg.clutch and (held[cfg.pad_clutch] or S.keyClutch) or false
  local top = S.tops[S.gear]
  local roadRevs = clamp(speed / top, 0, 1.05)
  if clutch then
    if not S.clutchIn then S.clutchCap = speed end
    S.clutchIn = true
    -- the engine out of gear: the revs follow the throttle
    local want = IDLE + (1 - IDLE) * throttle
    S.rpm = S.rpm + (want - S.rpm) * math.min(1, dt * (want > S.rpm and 7 or 4))
  else
    if S.clutchIn then
      -- let out: the gap between the engine's revs and the wheels' sets the kick
      local gap = S.rpm - roadRevs
      if gap > 0.25 and throttle > 0.4 and cfg.clutch_kick > 0 then
        S.kickPower, S.kickUntil, S.kickMs = 1 + cfg.clutch_kick * gap, now + KICK_MS, KICK_MS
        if S.gear <= 2 and speed < S.tops[2] then
          S.lift = {untilAt = now + 300 + 300 * gap, rate = (55 + 60 * gap) * RAD, why = "clutch"}
        end
      end
    end
    S.clutchIn, S.clutchCap = false, nil
    local slip = S.gear == 1 and throttle * 0.35 or 0
    S.rpm = math.max(IDLE, roadRevs, slip)
  end
  -- the cap: the gear's top (none in the top gear), held during a shift's gap, coming down with the clutch in
  local cap = S.gear < S.n and top or 0
  if now < S.cutUntil then cap = math.max(speed, 0.5) end
  if S.clutchIn then
    S.clutchCap = math.max(0.3, math.min(S.clutchCap or speed, speed + 0.05) - 0.8 * dt)
    cap = S.clutchCap
  end
  if S.reversing then cap = S.clutchIn and cap or 0 end
  S.limiting = not S.clutchIn and S.gear < S.n and speed >= top * 0.985 and throttle > 0.3
  -- the power: a short gear pulls harder, and a clutch kick fades out
  local best = bestGear(speed)
  local p = 1 + (cfg.low_gear_pull - 1) * clamp((best - S.gear) / 2, 0, 1)
  if S.gear <= 2 and not S.reversing then p = math.max(p, 1 + (cfg.low_gear_pull - 1) * 0.6) end
  if now < S.kickUntil then
    p = math.max(p, 1 + (S.kickPower - 1) * (S.kickUntil - now) / S.kickMs)
  end
  setPower(car, p)
  -- the limiter's buzz
  if cfg.limiter_buzz and S.limiting then
    try("PAD::SET_CONTROL_SHAKE", 0, 250, 180)
    S.buzzing, S.buzzOff = true, now + 150
  elseif S.buzzing and now >= (S.buzzOff or 0) then
    buzzStop()
  end
  return cap
end

-- ---- wheelies, stoppies and the balance meter ----------------------------------------------------------------------
-- The meter's needle B runs from -1 (the front falling back down) through 0 (the balance point) to +1 (over the
-- top). It drifts away from the middle by itself, quicker the further out it is and the longer the wheelie lasts,
-- with a little wobble; the stick (back = up), the throttle and the brake push it. The mod holds the bike at the
-- angle the needle says: the balance point plus SPAN for each whole needle. Off +1 the bike loops out (a bail), off
-- -1 the front comes down and the wheelie ends.

local WH_MIN = 7 * RAD       -- the front this far up (or the back, for a stoppie) with one end on the ground
local SPAN = 16 * RAD        -- how far the bike's angle moves for a whole needle
local INST0, INST_GROW = 0.9, 0.22  -- the needle's drift away from the middle (1/s), and its growth each second
local CONTROL = 1.7          -- how hard the stick and pedals push the needle (needle per second)
local SET_DOWN_RATE = 70 * RAD
local LIFT_RATE = 75 * RAD
local STOPPIE_RATE = 65 * RAD

local function stickY(pad)
  local ly = pad and type(pad.ly) == "number" and pad.ly or 0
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

local function wheelieStart(kind, now)
  S.wh = {kind = kind, since = now, b = nil, t = 0, dist = 0, scored = false, seed = (now % 997) / 97,
    pts = 0, best = 0}
  S.lift, S.setDown = nil, nil
end

local function wheelieEnd(now, how)
  local wh = S.wh
  S.wh = nil
  if not wh then return end
  if how == "loop" then
    if cfg.loop_out then S.loopOut = {untilAt = now + 450, sign = wh.kind == "wheelie" and 1 or -1} end
    comboLose(now, wh.kind == "wheelie" and "LOOPED OUT" or "ENDO")
    return
  end
  if cfg.soft_set_down and how ~= "air" then
    S.setDown = {untilAt = now + 900, sign = wh.kind == "wheelie" and 1 or -1}
  end
  if S.combo then S.combo.live, S.combo.grace = nil, COMBO_GRACE end
end

local function wheelieTick(now, dt, car, pad, throttle, brake)
  local sy = stickY(pad)
  local bp = balancePoint()
  local pitch = S.pitch
  local grounded = not S.inAir
  -- a wheelie (front up) or a stoppie (back up), one end on the ground and rolling
  if not S.wh then
    if grounded and not S.onAll and S.speed > 1.5 and math.abs(S.roll) < 40 * RAD then
      if pitch > WH_MIN then wheelieStart("wheelie", now)
      elseif pitch < -WH_MIN and S.speed > 3 then wheelieStart("stoppie", now) end
    end
    -- the assists: they bring an end up until the wheelie is there
    if not S.wh and grounded and S.speed > 2 then
      local lowGear = not S.geared or S.gear <= 2
      if cfg.wheelie_assist and lowGear and throttle > 0.8 and sy > 0.5 and S.speed < 30 and pitch < bp then
        S.lift = {untilAt = now + 80, rate = LIFT_RATE * (0.6 + 0.4 * sy), why = "assist"}
      elseif cfg.stoppie_assist and brake > 0.7 and sy < -0.5 and S.speed > 5 and pitch > -bp * 0.8 then
        S.lift = {untilAt = now + 80, rate = -STOPPIE_RATE * (0.6 - 0.4 * sy), why = "stoppie"}
      end
    end
    if S.lift then
      if now >= S.lift.untilAt or S.inAir or (S.lift.rate > 0 and pitch >= bp - 4 * RAD) or
         (S.lift.rate < 0 and pitch <= -(bp * 0.8 - 4 * RAD)) then
        S.lift = nil
      else
        steer(car, {p = S.lift.rate}, dt, 14)
      end
    end
    return
  end
  local wh = S.wh
  local stoppie = wh.kind == "stoppie"
  local sign = stoppie and -1 or 1
  local bpk = stoppie and bp * 0.8 or bp
  local a = pitch * sign  -- how far up this end is
  if S.inAir then wheelieEnd(now, "air") return end
  if S.onAll and a < WH_MIN * 0.6 then wheelieEnd(now, "down") return end
  if S.speed < (stoppie and 1.2 or 0.8) then wheelieEnd(now, "slow") return end
  wh.t = wh.t + dt
  wh.dist = wh.dist + S.speed * dt
  -- the meter takes over once the end is near the balance point (or after a moment, whichever is first)
  if not wh.b then
    if a >= bpk - 10 * RAD or wh.t > 0.6 then
      wh.b = clamp((a - bpk) / SPAN, -0.6, 0.6)
      wh.v = 0
    else
      -- still coming up: on the throttle (a stoppie: on the brake) the mod helps it up to the meter
      local going = stoppie and brake > 0.3 or (not stoppie and throttle > 0.3)
      if going then steer(car, {p = sign * LIFT_RATE * 0.8}, dt, 10) end
      return
    end
  end
  -- the needle
  local diff = cfg.balance_difficulty
  local inst = (INST0 + INST_GROW * math.min(wh.t, 14)) * diff
  local input
  if stoppie then
    input = -sy + (brake - 0.55) * 0.9
  else
    input = sy + (throttle - 0.55) * 0.9 - brake * 0.9
  end
  local drift = inst * wh.b + 0.35 * diff * wobble(wh.t, wh.seed)
  wh.b = wh.b + (drift + CONTROL * input) * dt
  if wh.b >= 1 then wheelieEnd(now, "loop") return end
  if wh.b <= -1 then wheelieEnd(now, "fall") return end
  -- hold the bike where the needle says
  local target = sign * (bpk + wh.b * SPAN)
  local rate = clamp((target - pitch) * 7, -120 * RAD, 120 * RAD)
  steer(car, {p = rate}, dt, 16)
  -- points: so many a metre, more near the middle
  if cfg.score then
    local rateK = stoppie and S.kind.stoppieRate or S.kind.wheelieRate
    local good = 1 + 0.5 * clamp(1 - math.abs(wh.b) / 0.25, 0, 1)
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
end

-- ---- the hop -------------------------------------------------------------------------------------------------------

local HOP_CHARGE = 0.35   -- seconds of preload for the full hop
local HOP_MIN = 0.3       -- share of the full hop's height from a tap
local COYOTE = 0.18       -- seconds after leaving the ground that a hop still pops
local HOP_FRAMES = 2

local function hopTick(now, car, pad, downNow, wasDown)
  if downNow and not wasDown then S.hop = {since = now} end
  if S.hop and downNow then S.hop.charge = clamp((now - S.hop.since) / 1000 / HOP_CHARGE, 0, 1) end
  if S.hop and not downNow and wasDown then
    local charge = S.hop.charge or 0
    S.hop = nil
    local justLeft = S.airSince and (now - S.airSince) / 1000 <= COYOTE and not (S.air and S.air.hopped)
    if (not S.inAir or justLeft) and now - S.lastHopAt > 350 then
      local h = cfg[S.kind.hopKey] * (HOP_MIN + (1 - HOP_MIN) * charge)
      local vz = math.sqrt(2 * G * h)
      local add = justLeft and vz * 0.75 or vz  -- off a lip: on top of what the ramp gave
      S.hopPush = {left = HOP_FRAMES, each = add * S.hopGain / HOP_FRAMES, want = add, fromVz = S.vz, at = now,
        h = h, frames = 0, best = S.vz}
      S.lastHopAt = now
      S.hopAt, S.hopH, S.hopLip = now, h, justLeft
      if S.air then S.air.hopped, S.air.hopH, S.air.lip = true, h, justLeft end
      -- the front comes up first, as in a real bunny hop: more with the stick back
      if not S.wh then
        local sy = stickY(pad)
        S.lift = {untilAt = now + 160, rate = (45 + 50 * math.max(sy, 0)) * RAD, why = "hop"}
      end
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
        if got > 0.2 and hp.want > 0.5 then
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
local LAND_STEADY_MS = 350
local function airStart(now)
  S.air = {since = now, p = 0, y = 0, r = 0, hopped = false, maxZ = S.pos and S.pos.z or 0,
    fromZ = S.pos and S.pos.z or 0}
  S.airFrames = 0
  if cfg.stay_on then knockOff(S.me, true) end
end

local function turns(acc, full, slack)
  return math.floor((math.abs(acc) + slack) / full)
end

local MULTI = {"", "DOUBLE ", "TRIPLE ", "QUAD "}
local function landTricks(a, airTime)
  local list = {}
  local flips = turns(a.p, 2 * math.pi, 50 * RAD)
  if flips > 0 then
    local word = a.p > 0 and "BACKFLIP" or "FRONTFLIP"
    list[#list + 1] = {(MULTI[flips] or (flips .. "x ")) .. word, (a.p > 0 and 1000 or 1200) * flips ^ 1.4,
      word .. flips}
  end
  local halves = turns(a.y, math.pi, 35 * RAD)
  if halves > 0 then
    list[#list + 1] = {tostring(halves * 180), 220 * halves ^ 1.3, "spin" .. halves}
  end
  local rolls = turns(a.r, 2 * math.pi, 50 * RAD)
  if rolls > 0 then
    list[#list + 1] = {(MULTI[rolls] or (rolls .. "x ")) .. "BARREL ROLL", 850 * rolls ^ 1.4, "roll" .. rolls}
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
  local clean = tilt < 45 * RAD and yawErr < 50 * RAD
  local tricks = landTricks(a, airTime)
  if not clean then
    knockOff(S.me, false)
    S.landing = nil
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
  if perfect and (#tricks > 0 or airTime >= 0.8) then
    local bonus = math.floor(math.max(base, airPts) * 0.25 + 50)
    addTrick("PERFECT LANDING", bonus, "perfect")
  elseif tilt > 30 * RAD or yawErr > 32 * RAD then
    if S.combo and #tricks > 0 then S.combo.list[#S.combo.list] = S.combo.list[#S.combo.list] .. " (SKETCHY)" end
  end
  if cfg.landing_assist then S.landing = {untilAt = now + LAND_STEADY_MS} end
  S.knockUntil = now + 900
end

local function airTick(now, dt, car, pad, held)
  local a = S.air
  if not a then return end
  S.airFrames = S.airFrames + 1
  a.p, a.y, a.r = a.p + S.w.p * dt, a.y + S.w.y * dt, a.r + S.w.r * dt
  if S.pos then a.maxZ = math.max(a.maxZ, S.pos.z) end
  if not cfg.air_control or S.noRot then return end
  local airTime = (now - a.since) / 1000
  local sy, sx = stickY(pad), stickX(pad)
  local quadFlips = S.kind ~= KIND.quad or cfg.quad_flips
  local rollHeld = cfg.pad_roll ~= "" and held[cfg.pad_roll]
  local want = {p = 0, y = 0, r = 0}
  local quick = {p = 4, y = 4, r = 4}  -- let go: the turning dies away
  if quadFlips and sy ~= 0 then want.p, quick.p = sy * cfg.flip_speed * RAD, 10 end
  if sx ~= 0 then
    if rollHeld and quadFlips then
      want.r, quick.r = sx * cfg.roll_speed * RAD, 10
    else
      want.y, quick.y = -sx * cfg.spin_speed * RAD, 10
    end
  end
  -- with the assist, a turn let go of goes on to the nearest whole turn (a flip, a 360, a roll) and stops there
  if cfg.air_assist then
    local top = {p = cfg.flip_speed * RAD, y = cfg.spin_speed * RAD, r = cfg.roll_speed * RAD}
    for _, ax in ipairs({"p", "y", "r"}) do
      if want[ax] == 0 and (math.abs(S.w[ax]) > 1 or math.abs(a[ax]) > 0.6) and (ax ~= "p" or quadFlips) then
        local ahead = a[ax] + S.w[ax] * 0.3
        local whole = 2 * math.pi * math.floor(ahead / (2 * math.pi) + 0.5)
        want[ax], quick[ax] = clamp((whole - a[ax]) * 4, -top[ax], top[ax]), 8
      end
    end
  end
  -- just before landing, with the stick let go, the bike lines itself up: wheels down, nose along the way it goes
  local hag = try("ENTITY::GET_ENTITY_HEIGHT_ABOVE_GROUND", car, false)
  local toGround = type(hag) == "number" and hag == hag and
    (S.vz + math.sqrt(math.max(0, S.vz * S.vz + 2 * G * math.max(hag - 0.5, 0)))) / G or 9
  if cfg.air_assist and toGround < 0.7 and airTime > 0.2 then
    local hv = math.sqrt(S.vx * S.vx + S.vy * S.vy)
    local near = function(ax) return math.abs(a[ax] - 2 * math.pi * math.floor(a[ax] / (2 * math.pi) + 0.5)) end
    if sy == 0 and near("p") < 1.2 then
      local slope = math.atan(S.vz, math.max(hv, 1)) * 0.45
      want.p, quick.p = clamp((slope - S.pitch) * 5, -4, 4), 10
    end
    if sx == 0 and near("r") < 1.2 then
      want.r, quick.r = clamp(-S.roll * 5, -4, 4), 10
    end
    if sx == 0 and hv > 2 and near("y") < 1.2 then
      local err = wrap(math.atan(S.vy, S.vx) - math.atan(S.F.y, S.F.x))
      want.y, quick.y = clamp(err * 5, -4, 4), 10
    end
  end
  local steerWant = {}
  for _, ax in ipairs({"p", "y", "r"}) do
    if want[ax] ~= 0 or math.abs(S.w[ax]) > 0.05 then steerWant[ax] = want[ax] end
  end
  steer(car, steerWant, dt, quick)
  if cfg.trick_slowmo then slowmo(airTime > 0.35 and (sy ~= 0 or sx ~= 0)) end
end

-- ---- the HUD -------------------------------------------------------------------------------------------------------

local WHITE, DIM, AMBER, GREEN, RED, BLUE = 0xFFFFFFFF, 0xFFFFFFA0, 0xFFB300FF, 0x6CF08AFF, 0xFF3B30FF, 0x58C8FFFF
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

local function panel(x, y, w, h, g)
  vh.draw.rect(x, y, g.W(w), g.H(h), 0x0A0A0EB0)
end

local function drawGears(g, now)
  local w, h = 230, 84
  local x, y = 0.985 - g.W(w), 0.94 - g.H(h)
  panel(x, y, w, h, g)
  local function X(px) return x + g.W(px) end
  local function Y(px) return y + g.H(px) end
  local segs = 20
  local lit = math.floor(clamp(S.rpm, 0, 1) * segs + 0.5)
  local blink = S.limiting and (now // 70) % 2 == 0
  for i = 1, segs do
    local c = 0xFFFFFF22
    if i <= lit then c = blink and BLUE or (i > 17 and RED or (i > 14 and AMBER or 0xF2F2F2FF)) end
    vh.draw.rect(X(10 + (i - 1) * 10.5), Y(10), g.W(8.5), g.H(12), c)
  end
  local gc = WHITE
  if now < S.flashUntil then gc = S.flash == "up" and GREEN or (S.flash == "down" and AMBER or RED) end
  local gear = S.reversing and "R" or tostring(S.gear)
  vh.draw.text(gear, X(12), Y(26), g.H(54), gc, 0, 2)
  if S.clutchIn then vh.draw.text("CLUTCH", X(58), Y(62), g.H(14), BLUE, 0, 3)
  elseif S.limiting then vh.draw.text("LIMITER", X(58), Y(62), g.H(14), RED, 0, 3) end
  vh.draw.text(tostring(math.floor(toUnits(S.speed) + 0.5)), X(220), Y(26), g.H(36), WHITE, 2, 2)
  vh.draw.text(cfg.units == "mph" and "MPH" or "KM/H", X(220), Y(62), g.H(14), DIM, 2, 3)
end

-- The balance meter: a bar across the bottom middle, the middle green, the ends red, and the needle.
local function drawBalance(g, now)
  local wh = S.wh
  local w, h = 460, 16
  local cx, y = 0.5, 0.80
  local x = cx - g.W(w) / 2
  local label = wh.kind == "stoppie" and "STOPPIE" or "WHEELIE"
  vh.draw.text(string.format("%s  %d m", label, math.floor(wh.dist + 0.5)), cx, y - g.H(30), g.H(20), WHITE, 1, 2)
  vh.draw.rect(x - g.W(4), y - g.H(4), g.W(w + 8), g.H(h + 8), 0x0A0A0EB8)
  vh.draw.rect(x, y, g.W(w * 0.18), g.H(h), 0xFF3B3070)
  vh.draw.rect(x + g.W(w * 0.18), y, g.W(w * 0.22), g.H(h), 0xFFB30050)
  vh.draw.rect(x + g.W(w * 0.40), y, g.W(w * 0.20), g.H(h), 0x6CF08A70)
  vh.draw.rect(x + g.W(w * 0.60), y, g.W(w * 0.22), g.H(h), 0xFFB30050)
  vh.draw.rect(x + g.W(w * 0.82), y, g.W(w * 0.18), g.H(h), 0xFF3B3070)
  vh.draw.rect(cx - g.W(1), y - g.H(3), g.W(2), g.H(h + 6), 0xFFFFFF60)
  if wh.b then
    local b = clamp(wh.b, -1, 1)
    local c = math.abs(b) < 0.2 and GREEN or (math.abs(b) < 0.64 and AMBER or RED)
    if math.abs(b) >= 0.64 and (now // 90) % 2 == 0 then c = WHITE end
    vh.draw.rect(cx + g.W(w / 2) * b - g.W(4), y - g.H(8), g.W(8), g.H(h + 16), c)
    vh.draw.text(wh.kind == "stoppie" and "UP" or "DOWN", x - g.W(10), y - g.H(1), g.H(14), DIM, 2, 3)
    vh.draw.text("OVER", x + g.W(w + 10), y - g.H(1), g.H(14), DIM, 0, 3)
  end
end

local function drawHopCharge(g)
  local w, h = 160, 6
  local x, y = 0.5 - g.W(w) / 2, 0.86
  vh.draw.rect(x, y, g.W(w), g.H(h), 0x0A0A0EB0)
  vh.draw.rect(x, y, g.W(w * (S.hop.charge or 0)), g.H(h), (S.hop.charge or 0) >= 1 and GREEN or WHITE)
end

local function drawCombo(g, now)
  local y = 0.70
  local c = S.combo
  if c and c.mult > 0 then
    local from = math.max(1, #c.list - 3)
    local names = {}
    for i = from, #c.list do names[#names + 1] = c.list[i] end
    local text = (from > 1 and "... + " or "") .. table.concat(names, " + ")
    vh.draw.text(text, 0.5, y, g.H(22), WHITE, 1, 2)
    vh.draw.text(string.format("%d  x  %d", math.floor(c.pts + 0.5), c.mult), 0.5, y + g.H(28), g.H(30), AMBER, 1, 2)
    if not S.wh and not S.air and c.grace < COMBO_GRACE then
      local w = 220 * c.grace / COMBO_GRACE
      vh.draw.rect(0.5 - g.W(w) / 2, y + g.H(64), g.W(w), g.H(3), AMBER)
    end
  elseif S.shown and now < S.shown.untilAt then
    local sh = S.shown
    if sh.kind == "bank" then
      vh.draw.text(tostring(sh.total), 0.5, y + g.H(6), g.H(38), WHITE, 1, 2)
      local word = sh.word
      if sh.best then word = word == "" and "NEW BEST" or (word .. "  NEW BEST") end
      if word ~= "" then vh.draw.text(word, 0.5, y + g.H(48), g.H(22), GREEN, 1, 2) end
    else
      vh.draw.text(sh.word, 0.5, y + g.H(6), g.H(38), RED, 1, 2)
    end
  end
end

local function hud(now)
  if not HAS.draw then return end
  local g = geometry()
  if cfg.hud and S.geared then drawGears(g, now) end
  if cfg.hud and S.wh and S.wh.b then drawBalance(g, now) end
  if cfg.hud and S.hop and (S.hop.charge or 0) > 0.05 then drawHopCharge(g) end
  if cfg.score then drawCombo(g, now) end
end

-- ---- the bike: setting up, and each frame -------------------------------------------------------------------------

local function setUp(car, me)
  local key = vh.model_key and vh.model_key(car)
  local name = key and vh.model_name and vh.model_name(key)
  S.name = name
  local bike = try("PED::IS_PED_ON_ANY_BIKE", me) == true
  local kind
  if name and QUADS[name] then kind = KIND.quad
  elseif name and BICYCLES[name] then kind = KIND.bicycle
  elseif bike and not (name and NOT_BIKES[name]) then kind = KIND.motorbike end
  S.kind = kind
  S.skip = kind == nil or (name and SKIP[name]) == true
  S.n = kind == KIND.quad and cfg.quad_gears or cfg.gears
  S.tops = gearTops(cfg.top_speed, S.n)
  S.gear, S.rpm, S.cutUntil, S.clutchIn, S.clutchCap, S.kickUntil = 1, IDLE, 0, false, nil, 0
  S.wh, S.lift, S.setDown, S.hop, S.hopPush, S.air, S.landing, S.loopOut = nil, nil, nil, nil, nil, nil, nil, nil
  S.prevO, S.w, S.vz, S.airSince = nil, {p = 0, y = 0, r = 0}, 0, nil
  S.gain = {p = 3.0, y = 3.0, r = 3.0}
  local hg = vh.store.get("hop", {})
  S.hopGain = type(hg) == "table" and name and type(hg[name]) == "number" and clamp(hg[name], 0.25, 4) or 1.0
  S.ready = true
  if S.skip then
    if kind then vh.log(string.format("%s: %s, left alone (skip_models)", TAG, name or "unknown model")) end
    return
  end
  local t = {}
  for i, top in ipairs(S.tops) do t[i] = string.format("%d", math.floor(top * 3.6 + 0.5)) end
  vh.log(string.format("%s: %s, %s%s", TAG, name or "unknown model", kind.name,
    kind.gears and string.format(", %d gears, top speeds %s km/h", S.n, table.concat(t, "/")) or ""))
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

local function debugLine(now, cap)
  if not cfg.debug or now - S.dbgAt < 100 then return end
  S.dbgAt = now
  vh.log(string.format("%s debug: v %.1f vz %.1f pitch %.1f roll %.1f w %.2f/%.2f/%.2f gain %.1f/%.1f/%.1f air %s " ..
    "all %s wh %s b %s gear %d cap %.1f", TAG, S.speed, S.vz, S.pitch / RAD, S.roll / RAD, S.w.p, S.w.y, S.w.r,
    S.gain.p, S.gain.y, S.gain.r, tostring(S.inAir), tostring(S.onAll), S.wh and S.wh.kind or "-",
    S.wh and S.wh.b and string.format("%.2f", S.wh.b) or "-", S.gear, cap or 0))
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
  if air == nil then
    local hag = try("ENTITY::GET_ENTITY_HEIGHT_ABOVE_GROUND", car, false)
    air = type(hag) == "number" and hag > 1.6
  end
  S.onAll = try("VEHICLE::IS_VEHICLE_ON_ALL_WHEELS", car) ~= false
  if air and not S.inAir then S.airSince = now end
  if not air and S.inAir then S.groundSince = now end
  S.inAir = air == true
  pushCheck(car, wWas, now)
  return true
end

local function hello(now)
  if S.plugin ~= nil or now - S.helloAt <= 2000 then return end
  S.hellos, S.helloAt = S.hellos + 1, now
  vh.emit("viceshift:hello", {})
  if S.hellos >= 15 then
    S.plugin = false
    vh.log(TAG .. ": ViceShift.asi didn't answer: no gears this run (it holds their limiter), and the hop and " ..
      "shift buttons still do their usual job too. Wheelies, hops and tricks work without it.")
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
  release(S.car, now)
  if S.combo then comboBank(now) end
  S.wh, S.air, S.lift, S.setDown, S.hop, S.hopPush, S.landing, S.loopOut = nil, nil, nil, nil, nil, nil, nil, nil
  S.ready = false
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
    vh.emit("vicebike:alive", {version = VERSION, on = cfg.mod_on})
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
  end
  if not car then return end
  local driving = try("VEHICLE::GET_PED_IN_VEHICLE_SEAT", car, -1) == me
  if not driving then
    if S.ready then leave(now) end
    return
  end
  if not S.ready then setUp(car, me) end
  if S.skip then
    release(car, now)
    return
  end
  if not motion(car, now, dt) then return end
  S.geared = S.kind.gears and cfg.gears_on and S.plugin == true and not S.capRefused
  if S.kind.gears and cfg.gears_on and S.plugin == false and not S.gearsSaid then
    S.gearsSaid = true
    vh.notify(TAG .. ": no gears (ViceShift.asi isn't in the mods folder). Wheelies, hops and tricks work.")
  end

  local pad, held, pressed = readPad()
  local throttle, brake = pedals(pad)
  S.throttle = throttle
  local hopBtn = S.kind == KIND.bicycle and cfg.pad_hop_bicycle or cfg.pad_hop
  local hopDown = (hopBtn ~= "" and held[hopBtn]) or S.keyHop
  local hopWas = S.hopWas or false
  S.hopWas = hopDown

  -- the gears
  local cap = 0
  if S.geared then
    cap = gearbox(now, dt, car, throttle, pressed, held)
  elseif S.powered then
    setPower(car, 1)
  end
  if S.plugin then sendState(now, cap, hideMask()) end

  -- the air: a jump starts on leaving the ground, and lands on touching it again
  if S.inAir and not S.air then airStart(now) end
  if S.air and not S.inAir then airLand(now) end
  if S.knockUntil and now >= S.knockUntil and not S.air then
    S.knockUntil = nil
    knockOff(me, false)
  end
  hopTick(now, car, pad, hopDown, hopWas)
  if S.air then
    airTick(now, dt, car, pad, held)
    if S.wh then wheelieEnd(now, "air") end
  elseif S.loopOut then
    -- over the top: the mod carries the bike on over its back wheel (or, a stoppie, over its front)
    if now >= S.loopOut.untilAt then S.loopOut = nil
    else steer(car, {p = S.loopOut.sign * 200 * RAD}, dt, 12) end
  elseif S.landing and now < S.landing.untilAt then
    -- a clean landing held steady: no roll or yaw left over, the wheels kept down
    steer(car, {y = 0, r = clamp(-S.roll * 4, -3, 3)}, dt, 18)
    if S.wh == nil then wheelieTick(now, dt, car, pad, throttle, brake) end
  else
    S.landing = nil
    wheelieTick(now, dt, car, pad, throttle, brake)
    if S.setDown and not S.wh then
      local a = S.pitch * S.setDown.sign
      if now >= S.setDown.untilAt or S.onAll or a < 2 * RAD then S.setDown = nil
      else steer(car, {p = -S.setDown.sign * SET_DOWN_RATE * clamp(a / (12 * RAD), 0.3, 1)}, dt, 12) end
    end
  end

  -- the combo waits on the ground for the next trick
  local c = S.combo
  if c and not S.air and not S.wh then
    c.grace = c.grace - dt
    if c.grace <= 0 then comboBank(now) end
  end
  if S.shown and now >= S.shown.untilAt then S.shown = nil end
  -- upside down on the ground: a bail
  if c and not S.air and S.U and S.U.z < 0.2 and S.speed < 3 then comboLose(now, "BAIL") end

  hud(now)
  debugLine(now, cap)
end

-- ---- the menu ------------------------------------------------------------------------------------------------------

local STEPS = {
  gears = 1, quad_gears = 1, spacing = 0.04, shift_time = 0.02, low_gear_pull = 0.05, clutch_kick = 0.1,
  balance_point = 1, balance_point_bicycle = 1, balance_point_quad = 1, balance_difficulty = 0.1, hop_height = 0.1,
  hop_height_bicycle = 0.1, hop_height_quad = 0.1, flip_speed = 10, spin_speed = 10, roll_speed = 10,
}
local DIMC = 0xB0B0B8FF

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
  if S.plugin == false then return "No ViceShift.asi: no gears, and the buttons still do their usual job" end
  if S.capRefused then return "This bike's speed cap can't be set: no gears on it" end
  if S.yields == nil and S.plugin then return "Using ViceShift.asi for the gears" end
  return "Best combo: " .. S.best
end

local function menu()
  local regear = false
  local open = vh.ui.window(MENU, 0.04, 0.02, 0.27, function()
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
    checkbox("wheelie_assist", "Wheelie on throttle + stick back")
    checkbox("stoppie_assist", "Stoppie on brake + stick forward")
    slider("balance_difficulty", "Balance difficulty")
    if S.kind == KIND.bicycle then slider("balance_point_bicycle", "Balance point (degrees)")
    elseif S.kind == KIND.quad then slider("balance_point_quad", "Balance point (degrees)")
    else slider("balance_point", "Balance point (degrees)") end
    checkbox("loop_out", "Loop out off the back end")
    vh.ui.separator()
    if S.kind == KIND.bicycle then slider("hop_height_bicycle", "Hop height (m)")
    elseif S.kind == KIND.quad then slider("hop_height_quad", "Hop height (m)")
    else slider("hop_height", "Hop height (m)") end
    checkbox("air_control", "Flips and spins in the air")
    if cfg.air_control then
      slider("flip_speed", "Flip speed")
      slider("spin_speed", "Spin speed")
      checkbox("air_assist", "Line up for the landing")
    end
    checkbox("landing_assist", "Steady landings")
    checkbox("stay_on", "Stay on through hard landings")
    vh.ui.separator()
    checkbox("gears_on", "Manual gears (motorbikes and quads)")
    if cfg.gears_on then
      regear = slider("gears", "Motorbike gears") or regear
      regear = slider("quad_gears", "Quad gears") or regear
      regear = slider("spacing", "Gear spread") or regear
      slider("low_gear_pull", "Low-gear pull")
      checkbox("clutch", "Clutch on " .. (PAD_NAME[cfg.pad_clutch] or "no button"))
      if cfg.clutch then slider("clutch_kick", "Clutch kick") end
    end
    vh.ui.separator()
    checkbox("score", "Trick score")
    checkbox("hud", "Gear panel and balance meter")
    if vh.ui.button("Reset to config.lua") then
      vh.store.delete("menu")
      cfg = loadConfig()
      regear = true
      vh.notify(TAG .. ": back to config.lua's values")
    end
    if vh.ui.button("Close (" .. (cfg.key_menu ~= "" and cfg.key_menu or "Esc") .. ")") then S.closeMenu = true end
  end)
  if regear then S.ready = false end
  if not open or S.closeMenu then
    S.menuOpen, S.closeMenu = false, false
    vh.ui.focus(nil)
  end
end

-- F12 and L3 + R3 are Vice Shift's menu too. With Vice Shift there (it says so: "viceshift:yields"), this menu opens
-- only on a bike this mod has, and Vice Shift's everywhere else, so one press never opens both.
local function toggleMenu()
  if not HAS.ui then return vh.notify(TAG .. ": this ViceHook has no in-game windows (needs 0.12 or newer)") end
  if not S.menuOpen and S.yields and not (S.car and S.ready and S.kind and not S.skip) then return end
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

local function bind(key, label, fn)
  if type(key) ~= "string" or key == "" then return end
  local good, err = pcall(vh.hotkey, key, fn)
  if not good then vh.log(TAG .. ": can't use key " .. key .. " for " .. label .. ": " .. tostring(err)) end
end
bind(cfg.key_up, "shift up", function() S.wantUp = true end)
bind(cfg.key_down, "shift down", function() S.wantDown = true end)
bind(cfg.key_menu, "the menu", toggleMenu)

local function keyHeld(key)
  if key == "" or not vh.key_down then return false end
  local good, d = pcall(vh.key_down, key)
  return good and d == true
end

vh.on("menu_opened", function() S.viceMenu = true end)
vh.on("menu_closed", function() S.viceMenu = false end)
vh.on("viceshift:plugin", function(_, v)
  local info = type(v) == "table" and v or {}
  local first = S.plugin ~= true
  S.plugin, S.hooked = true, info.hooked == true
  if first then
    vh.log(TAG .. ": ViceShift.asi" .. (type(info.build) == "string" and " " .. info.build or "") ..
      " is there: gears on motorbikes and quads" .. (S.hooked and ", and the mod's buttons kept from the game" or ""))
    if (tonumber(info.version) or 1) < PLUGIN_PROTOCOL then
      vh.log(TAG .. ": ViceShift.asi is older than this mod knows: update Vice Shift")
    end
  end
end)
vh.on("viceshift:cap_refused", function() S.capRefused = true end)
-- Vice Shift (1.5.0 and newer) says it leaves bikes, quads and bicycles to this mod
vh.on("viceshift:yields", function() S.yields = true end)

vh.on_frame(function()
  if S.failed then return end
  local now = vh.ticks()
  local ft = try("MISC::GET_FRAME_TIME")
  local dt = type(ft) == "number" and ft == ft and ft > 0 and ft < 0.25 and ft or
    clamp(((S.lastNow and now - S.lastNow) or 16) / 1000, 0.001, 0.1)
  S.lastNow = now
  S.keyHop, S.keyClutch = keyHeld(cfg.key_hop), keyHeld(cfg.key_clutch)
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
    kind = S.kind and S.kind.name, gear = S.gear, gears = S.geared and S.n or 0, rpm = S.rpm,
    wheelie = S.wh and S.wh.kind, needle = S.wh and S.wh.b, distance = S.wh and S.wh.dist,
    air = S.air ~= nil, hop = S.hop and S.hop.charge, gain = {p = S.gain.p, y = S.gain.y, r = S.gain.r},
    hopGain = S.hopGain, combo = c and {points = c.pts, mult = c.mult, tricks = table.concat(c.list, " + ")},
    shown = S.shown and {kind = S.shown.kind, total = S.shown.total, word = S.shown.word}, best = S.best,
  }
end

S.helloAt = vh.ticks()
vh.emit("viceshift:hello", {})
vh.emit("vicebike:alive", {version = VERSION, on = cfg.mod_on})
vh.log(string.format("%s %s loaded: hop on %s (bicycles %s), %s up / %s down on motorbikes and quads, %s opens the " ..
  "menu", TAG, VERSION, PAD_NAME[cfg.pad_hop] or "no button", PAD_NAME[cfg.pad_hop_bicycle] or "no button",
  PAD_NAME[cfg.pad_up] or "no button", PAD_NAME[cfg.pad_down] or "no button",
  cfg.key_menu ~= "" and cfg.key_menu or "no key"))

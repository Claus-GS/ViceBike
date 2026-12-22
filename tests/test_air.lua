-- The hop, flips and spins in the air, and the landing.
local H = dofile("tests/support/bikesim.lua")
local function state() return fake.mod_vh.exports.state() end

local function peak(w, frames)
  local top = w.bike.pos.z
  for _ = 1, frames do w.step(1, 0.5) top = math.max(top, w.bike.pos.z) end
  return top - w.st.kind.ride
end

test("a tap hops a little, a full preload hops to hop_height", function()
  local w = H.sim()
  w.step(30)
  w.rollTo(10)
  w.press("rs", 1, 0.5)
  local low = peak(w, 90)
  w.step(60, 0.5)
  w.press("rs", 30, 0.5)
  local high = peak(w, 120)
  ok(low > 0.15 and low < 0.6, "a tap: " .. low)
  ok(math.abs(high - 1.1) < 0.2, "full preload: " .. high)
  ok(w.st.driver, "still on")
end)

test("the hop learns what the game makes of its push", function()
  local w = H.sim({hopGain = 0.5})
  w.step(30)
  w.rollTo(10)
  w.press("rs", 30, 0.5)
  local first = peak(w, 120)
  w.step(60, 0.5)
  w.press("rs", 30, 0.5)
  local second = peak(w, 120)
  w.step(60, 0.5)
  w.press("rs", 30, 0.5)
  local third = peak(w, 120)
  ok(first < 0.5, "the first is low: " .. first)
  ok(math.abs(third - 1.1) < 0.25, "then about right: " .. second .. ", " .. third)
  ok(w.store():find('"hop"', 1, true), "kept for this bike")
end)

test("no hop in the air, and bicycles hop on R3 too", function()
  local w = H.sim()
  w.step(30)
  w.rollTo(10)
  w.launch(6)
  w.step(30, 0.5)
  local hops = w.st.hops
  w.press("rs", 10, 0.5)
  eq(w.st.hops, hops, "no push in mid-air")
  fake.reset()
  w = H.sim({kind = "bicycle"})
  w.step(30)
  w.rollTo(6)
  w.press("x", 10, 0.5)
  eq(w.st.hops, 0, "Square is the game's")
  w.press("rs", 10, 0.5)
  ok(w.st.hops > 0, "R3 hops it")
end)

test("the stick back in the air backflips, and a clean landing scores it", function()
  local w = H.sim()
  w.step(30)
  w.rollTo(12)
  w.launch(10)
  local frames = 0
  while w.st.air and frames < 300 do
    local s = state()
    local done = s.gain and false
    w.step(1, 0.5, 0, 0, frames < 70 and 1 or 0)
    frames = frames + 1
    if done then break end
  end
  ok(w.st.driver, "landed on the wheels (tilt " .. math.deg(w.st.lastTilt or 0) .. ")")
  local c = state().combo
  ok(c and c.tricks:find("BACKFLIP", 1, true), "a backflip: " .. tostring(c and c.tricks))
  w.step(120, 0.5)
  local sh = state().shown
  ok(sh and sh.kind == "bank" and sh.total >= 1000, "banked: " .. tostring(sh and sh.total))
end)

test("left and right spin it, R1 rolls it", function()
  local w = H.sim()
  w.step(30)
  w.rollTo(12)
  w.launch(10)
  local f = 0
  while w.st.air and f < 300 do w.step(1, 0.5, 0, f < 50 and 1 or 0, 0) f = f + 1 end
  local c = state().combo
  ok(c and (c.tricks:find("360", 1, true) or c.tricks:find("540", 1, true)), "a spin: " .. tostring(c and c.tricks))
  w.step(120, 0.5)
  w.hold("rb", true)
  w.launch(10)
  f = 0
  while w.st.air and f < 300 do w.step(1, 0.5, 0, f < 60 and 1 or 0, 0) f = f + 1 end
  w.hold("rb", false)
  c = state().combo
  ok(w.st.driver, "on the wheels")
  ok(c and c.tricks:find("BARREL ROLL", 1, true), "a roll: " .. tostring(c and c.tricks))
end)

test("let go before landing and the bike lines itself up", function()
  local w = H.sim()
  w.step(30)
  w.rollTo(12)
  w.launch(8)
  local f = 0
  -- a third of a flip and let go: the assist brings the wheels down
  while w.st.air and f < 300 do w.step(1, 0.5, 0, 0, f < 18 and 1 or 0) f = f + 1 end
  ok(w.st.driver, "landed (tilt " .. math.deg(w.st.lastTilt or 0) .. ")")
  fake.reset()
  w = H.sim({config = H.with({air_assist = false})})
  w.step(30)
  w.rollTo(12)
  w.launch(8)
  f = 0
  while w.st.air and f < 300 do w.step(1, 0.5, 0, 0, f < 18 and 1 or 0) f = f + 1 end
  ok(not w.st.driver, "without it the half-turned bike crashes")
  local sh = state().shown
  ok(not sh or sh.kind ~= "bank", "no score for a crash")
end)

test("landing upside down is a bail and loses the combo", function()
  local w = H.sim()
  w.step(30)
  w.rollTo(12)
  w.launch(9)
  local f = 0
  while w.st.air and f < 300 do w.step(1, 0.5, 0, 0, 1) f = f + 1 end  -- flipping all the way down
  ok(not w.st.driver or math.deg(w.st.lastTilt) < 45, "either crashed or by chance upright")
  if not w.st.driver then
    w.step(2)
    local sh = state().shown
    ok(sh and sh.kind == "lost", "the combo is lost")
  end
end)

test("stay_on keeps the rider on through the air, and lets go after", function()
  local w = H.sim()
  w.step(30)
  w.rollTo(12)
  w.launch(8)
  w.step(5, 0.5)
  eq(w.st.knockNow, 1, "never knocked off in the air")
  local f = 0
  while w.st.air and f < 300 do w.step(1, 0.5) f = f + 1 end
  w.step(90, 0.5)
  eq(w.st.knockNow, 0, "the game's own again")
end)

test("with hop_flick a flick of the stick hops: a quick pull back and at once forward, higher the quicker",
function()
  local function flick(pull, push)
    fake.reset()
    local w = H.sim({config = H.with({hop_flick = true})})
    w.step(30)
    w.rollTo(10)
    w.step(pull, 0.5, 0, 0, 1)     -- pulled back
    w.step(push, 0.5, 0, 0, -1)    -- and pushed forward
    local hops = w.st.hops
    local high = peak(w, 120)
    return hops, high, w
  end
  local hops, quick = flick(3, 2)
  ok(hops > 0, "it hops")
  ok(math.abs(quick - 1.1) < 0.25, "a quick flick is the full hop: " .. quick)
  local _, slow = flick(18, 2)
  ok(slow > 0.2 and slow < quick - 0.2, "a slower one is lower: " .. slow)
  -- held back (a wheelie's pull) and then pushed forward: no hop
  local none = flick(40, 4)
  eq(none, 0, "a stick held back and then pushed forward is no hop")
  -- pushed forward alone, or pulled back alone: no hop
  fake.reset()
  local w = H.sim({config = H.with({hop_flick = true})})
  w.step(30)
  w.rollTo(10)
  w.step(10, 0.5, 0, 0, -1)
  w.step(10, 0.5, 0, 0, 0)
  w.step(4, 0.5, 0, 0, 1)
  w.step(20, 0.5, 0, 0, 0)
  eq(w.st.hops, 0, "half a flick is none")
  -- and as the mod comes (hop_flick off) the stick doesn't hop: only R3 does
  fake.reset()
  w = H.sim()
  w.step(30)
  w.rollTo(10)
  w.step(3, 0.5, 0, 0, 1)
  w.step(3, 0.5, 0, 0, -1)
  eq(w.st.hops, 0, "off in config.lua")
end)

test("the stick still forward from a flick doesn't front-flip the bike in the air", function()
  local w = H.sim({config = H.with({hop_flick = true})})
  w.step(30)
  w.rollTo(10)
  w.step(3, 0.5, 0, 0, 1)
  local top = 0
  for _ = 1, 40 do
    w.step(1, 0.5, 0, 0, -1)  -- the stick kept forward all the way through the hop
    top = math.max(top, math.abs(w.st.w.p))
  end
  ok(w.st.hops > 0, "it hopped")
  ok(top < 0.6, "and wasn't flipped: " .. top)
  ok(w.st.driver, "still on")
end)

test("the stick is a push: the turn builds up, carries on when let go, and the stick the other way slows it", function()
  local w = H.sim()
  w.step(30)
  w.rollTo(12)
  w.launch(14)
  for _ = 1, 12 do w.step(1, 0.5) end  -- (the control starts a moment after take-off)
  w.step(3, 0.5, 0, 1, 0)
  local early = math.abs(w.st.w.y)
  w.step(15, 0.5, 0, 1, 0)
  local later = math.abs(w.st.w.y)
  ok(later > early * 1.5, "it builds up: " .. math.deg(early) .. " then " .. math.deg(later) .. " deg/s")
  w.step(10, 0.5, 0, 0, 0)
  ok(math.abs(w.st.w.y) > later * 0.7, "let go high up, it carries on: " .. math.deg(math.abs(w.st.w.y)))
  local before = math.abs(w.st.w.y)
  w.step(8, 0.5, 0, -1, 0)
  ok(math.abs(w.st.w.y) < before * 0.8, "the stick the other way slows it: " .. math.deg(math.abs(w.st.w.y)))
end)

test("a flip with the stick a little to one side, let go, lands on its wheels; so do a spin and a diagonal", function()
  for _, c in ipairs({{0.38, 1, 40}, {0.38, 1, 75}, {1, 0, 35}, {0.8, 0.8, 50}, {0, 1, 60}, {0, -1, 60}}) do
    fake.reset()
    local w = H.sim()
    w.step(30)
    w.rollTo(15)
    w.launch(11)
    local f = 0
    while w.st.air and f < 300 do
      local on = f < c[3]
      w.step(1, 0.4, 0, on and c[1] or 0, on and c[2] or 0)
      f = f + 1
    end
    local what = string.format("stick %.1f across, %.1f back for %d frames: ", c[1], c[2], c[3])
    ok(w.st.driver, what .. "landed")
    ok(math.deg(w.st.lastTilt) < 25 and math.deg(w.st.lastYawErr) < 25,
      what .. math.deg(w.st.lastTilt) .. " leaning, " .. math.deg(w.st.lastYawErr) .. " off its way")
  end
end)

test("a quad that doesn't flip still lands with its nose the way it goes", function()
  local w = H.sim({kind = "quad", config = H.with({quad_flips = false, ride_backwards = false})})
  w.step(30)
  w.rollTo(15)
  w.launch(8)
  local f = 0
  while w.st.air and f < 300 do w.step(1, 0.4, 0, f < 30 and 1 or 0, 0) f = f + 1 end
  ok(w.st.driver and math.deg(w.st.lastYawErr) < 25, "off its way: " .. math.deg(w.st.lastYawErr or 9))
end)

test("a flip with the stick a little to one side stays straight, and a diagonal still does both", function()
  local function spinOf(x, y)
    fake.reset()
    local w = H.sim()
    w.step(30)
    w.rollTo(15)
    w.launch(14)
    w.step(12, 0.4, 0, 0, 0)
    w.step(20, 0.4, 0, x, y)
    return math.deg(math.abs(w.st.w.y)), math.deg(math.abs(w.st.w.p))
  end
  local yaw, flip = spinOf(0.4, 1)
  ok(yaw < 5 and flip > 150, "straight: spin " .. yaw .. ", flip " .. flip)
  yaw, flip = spinOf(1, 0.4)
  ok(flip < 5 and yaw > 150, "a flat stick only spins: spin " .. yaw .. ", flip " .. flip)
  yaw, flip = spinOf(0.8, 0.8)
  ok(yaw > 100 and flip > 100, "a diagonal does both: spin " .. yaw .. ", flip " .. flip)
end)

test("the stick held back since a hop stays ignored while it is also pushed to one side", function()
  local w = H.sim()
  w.step(30)
  w.rollTo(10)
  w.hold("rs", true)
  w.step(20, 0.5, 0, 0, 1)
  w.hold("rs", false)
  w.step(16, 0.5, 0, 0, 1)
  w.step(6, 0.5, 0, 1, 0.4)
  local top = 0
  for _ = 1, 12 do w.step(1, 0.5, 0, 0, 1) top = math.max(top, math.abs(w.st.w.p)) end
  ok(math.deg(top) < 60, "no flip from the hop's own pull: " .. math.deg(top))
end)

test("a spin off a ramp, nose up, stays flat and counts whole", function()
  local w = H.sim()
  w.step(30)
  w.rollTo(15)
  w.launch(12)
  -- the nose 30 degrees up, as a ramp's lip leaves it
  local h, p = math.atan(w.st.F.y, w.st.F.x), math.rad(30)
  w.st.F = {x = math.cos(h) * math.cos(p), y = math.sin(h) * math.cos(p), z = math.sin(p)}
  w.st.R = {x = math.sin(h), y = -math.cos(h), z = 0}
  w.st.U = {x = -math.cos(h) * math.sin(p), y = -math.sin(h) * math.sin(p), z = math.cos(p)}
  local lean, f, true_turn, was = 0, 0, 0, h
  while w.st.air and f < 300 do
    w.step(1, 0.4, 0, f < 75 and 1 or 0, 0)
    local now = math.atan(w.st.F.y, w.st.F.x)
    true_turn = true_turn + (now - was + math.pi) % (2 * math.pi) - math.pi
    was = now
    if f < 75 then lean = math.max(lean, math.deg(math.abs(math.asin(w.st.R.z)))) end
    f = f + 1
  end
  ok(lean < 8, "leant over " .. lean)
  ok(w.st.driver, "landed: " .. math.deg(w.st.lastTilt) .. ", " .. math.deg(w.st.lastYawErr))
  local c = state().combo
  local whole = math.floor(math.abs(math.deg(true_turn)) / 360 + 0.5) * 360
  ok(whole >= 360 and c and c.tricks:find(tostring(whole), 1, true),
    "it turned " .. math.deg(true_turn) .. ", counted " .. tostring(c and c.tricks))
end)

test("a hop on a ramp teaches the hop nothing", function()
  local w = H.sim()
  w.step(30)
  w.rollTo(10)
  w.hold("rs", true)
  w.step(30, 0.5)
  w.launch(9)  -- the ramp's lift, as the hop is let go at its lip
  w.step(1, 0.5)
  w.hold("rs", false)
  for _ = 1, 3 do
    w.st.v.z = w.st.v.z + 1.5  -- the ramp goes on lifting while the hop pushes
    w.step(1, 0.5)
  end
  w.step(200, 0.5)
  ok(w.st.hops > 0, "it hopped")
  ok(not w.logged("a hop asked for"), "and learnt nothing")
  ok(not w.store():find('"hop"', 1, true), "nothing kept")
end)

-- a jump with the stick to one side for so many frames, then let go
local function spinFor(w, frames)
  w.launch(10)
  local f = 0
  while w.st.air and f < 300 do w.step(1, 0, 0, f < frames and 1 or 0, 0) f = f + 1 end
end
local function halfTurn(config)
  for frames = 14, 60 do
    fake.reset()
    local w = H.sim({config = config})
    w.step(30)
    w.rollTo(15)
    spinFor(w, frames)
    if w.st.driver and w.st.s < 0 then return w end
  end
end

test("a 180 lands backwards and rides out, and a hop with another 180 brings it round", function()
  local w = halfTurn()
  ok(w, "a spin lands backwards")
  ok(math.deg(w.st.lastYawErr) > 155 and math.deg(w.st.lastTilt) < 20, "squarely: " .. math.deg(w.st.lastYawErr))
  local c = state().combo
  ok(c and c.tricks:find("180", 1, true) and c.tricks:find("FAKIE", 1, true), tostring(c and c.tricks))
  w.step(100, 0)  -- longer than a combo waits
  ok(state().combo, "the combo waits while it rolls backwards")
  eq(w.st.knockNow, 1, "and the rider stays on")
  -- the way round again
  for frames = 14, 60 do
    fake.reset()
    w = halfTurn()
    spinFor(w, frames)
    if w.st.driver and w.st.s > 0 then break end
  end
  ok(w.st.driver and w.st.s > 0, "forwards again")
  c = state().combo
  ok(c and c.tricks:find("REVERT", 1, true), tostring(c and c.tricks))
end)

test("a short spin comes back forwards, and with ride_backwards off nothing lands backwards on purpose", function()
  local w = H.sim()
  w.step(30)
  w.rollTo(15)
  spinFor(w, 15)
  ok(w.st.driver and w.st.s > 0, "a short one: forwards")
  ok(halfTurn(H.with({ride_backwards = false})) == nil, "off: never backwards")
end)

test("thrown out and brought back: a whip to one side, a tabletop with R1", function()
  local function names(roll, frames)
    fake.reset()
    local w = H.sim()
    w.step(30)
    w.rollTo(15)
    w.launch(9)
    w.hold("rb", roll)
    local f = 0
    while w.st.air and f < 300 do
      -- out, then the stick the other way to stop it, then let go
      w.step(1, 0, 0, f < frames and 1 or f < frames + 5 and -1 or 0, 0)
      f = f + 1
    end
    local c = state().combo
    ok(w.st.driver and w.st.s > 0, "landed forwards")
    return c and c.tricks or ""
  end
  local whip, table_top = names(false, 24), names(true, 26)
  ok(whip:find("WHIP", 1, true), "a whip: " .. whip)
  ok(table_top:find("TABLETOP", 1, true), "a tabletop: " .. table_top)
  local plain = names(false, 0)
  ok(not plain:find("WHIP", 1, true) and not plain:find("TABLETOP", 1, true), "a plain jump is neither: " .. plain)
end)

test("a flip with a spin in one jump is OFF-AXIS too, and a flip alone isn't", function()
  local function names(x)
    fake.reset()
    local w = H.sim()
    w.step(30)
    w.rollTo(15)
    w.launch(13)
    local f = 0
    while w.st.air and f < 300 do
      local on = f < 80
      w.step(1, 0, 0, on and x or 0, on and 1 or 0)
      f = f + 1
    end
    ok(w.st.driver, "landed")
    local c = state().combo
    return c and c.tricks or ""
  end
  local both, one = names(1), names(0)
  ok(both:find("FLIP", 1, true) and both:find("OFF-AXIS", 1, true), "both: " .. both)
  ok(one:find("FLIP", 1, true) and not one:find("OFF-AXIS", 1, true), "one: " .. one)
end)

-- a jump off a lift of VZ with the stick to one side for so many frames, then let go: the tricks it scored ("" for
-- none), and the sim
local function spun(vz, frames, before)
  fake.reset()
  local w = H.sim()
  w.step(30)
  w.rollTo(15)
  w.launch(vz)
  if before then before(w) end
  local f = 0
  while w.st.air and f < 400 do w.step(1, 0, 0, f < frames and 1 or 0, 0) f = f + 1 end
  local c = state().combo
  return c and c.tricks or "", w
end

test("a spin let go anywhere between a 180 and a 360 on a small jump lands on the one it can reach", function()
  -- (up to 0.12.1 it went for the 360 from 225 degrees on, however little air was left: from 40 frames on it came
  -- back round as a whip, landed crooked for nothing, or was a bail)
  for frames = 30, 54, 2 do
    local tricks, w = spun(6, frames)
    ok(w.st.driver, frames .. " frames: still on")
    ok(tricks:find("180", 1, true) and tricks:find("FAKIE", 1, true), frames .. " frames: " .. tricks)
  end
end)

test("a bike that lands backwards has its 180 counted, however short the jump", function()
  local tricks, w = spun(4, 44)
  ok(w.st.driver and w.st.s < 0, "backwards")
  ok(tricks:find("180", 1, true) and tricks:find("FAKIE", 1, true), tricks)
end)

test("a whip is thrown by the stick: a bike that a ramp sent crooked and the assist straightened is none", function()
  local tricks, w = spun(10, 0, function(w) w.st.w.y = 1.2 end)
  ok(w.st.driver and w.st.s > 0, "landed forwards")
  ok(not tricks:find("WHIP", 1, true), tricks)
  ok(spun(10, 16):find("WHIP", 1, true), "the same jump with the stick is one")
end)

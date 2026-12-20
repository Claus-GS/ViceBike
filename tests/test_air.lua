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
  w.press("a", 1, 0.5)
  local low = peak(w, 90)
  w.step(60, 0.5)
  w.press("a", 30, 0.5)
  local high = peak(w, 120)
  ok(low > 0.15 and low < 0.6, "a tap: " .. low)
  ok(math.abs(high - 1.1) < 0.2, "full preload: " .. high)
  ok(w.st.driver, "still on")
end)

test("the hop learns what the game makes of its push", function()
  local w = H.sim({hopGain = 0.5})
  w.step(30)
  w.rollTo(10)
  w.press("a", 30, 0.5)
  local first = peak(w, 120)
  w.step(60, 0.5)
  w.press("a", 30, 0.5)
  local second = peak(w, 120)
  w.step(60, 0.5)
  w.press("a", 30, 0.5)
  local third = peak(w, 120)
  ok(first < 0.5, "the first is low: " .. first)
  ok(math.abs(third - 1.1) < 0.25, "then about right: " .. second .. ", " .. third)
  ok(w.store():find('"hop"', 1, true), "kept for this bike")
end)

test("no hop in the air, and bicycles hop on Square", function()
  local w = H.sim()
  w.step(30)
  w.rollTo(10)
  w.launch(6)
  w.step(30, 0.5)
  local hops = w.st.hops
  w.press("a", 10, 0.5)
  eq(w.st.hops, hops, "no push in mid-air")
  fake.reset()
  w = H.sim({kind = "bicycle"})
  w.step(30)
  w.rollTo(6)
  w.press("a", 10, 0.5)
  eq(w.st.hops, 0, "Cross pedals a bicycle")
  w.press("x", 10, 0.5)
  ok(w.st.hops > 0, "Square hops it")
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

test("the flip learns how hard to push in the air, whatever the game makes of it", function()
  for _, k in ipairs({0.3, 3}) do
    fake.reset()
    local w = H.sim({turnGain = k})
    w.step(30)
    w.rollTo(12)
    for _ = 1, 2 do  -- the first jump teaches it
      w.launch(10)
      local f = 0
      while w.st.air and f < 300 do w.step(1, 0.5, 0, 0, f < 70 and 1 or 0) f = f + 1 end
      w.step(120, 0.5)
    end
    local g = state().gain.p
    ok(math.abs(g - 4.29 * k) / (4.29 * k) < 0.35, "gain " .. g .. " for " .. 4.29 * k)
  end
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

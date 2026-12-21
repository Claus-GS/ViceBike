-- What the first ride in the game showed up: the wheelie must not pop the bike off the ground, float it or flip it.
local H = dofile("tests/support/bikesim.lua")
local function state() return fake.mod_vh.exports.state() end

local function balance(w, frames, throttle)
  for _ = 1, frames do
    local s = state()
    local ly = s.needle and math.max(-1, math.min(1, -s.needle * 3 - 0.15)) or 0
    w.step(1, throttle or 0.55, 0, 0, ly)
  end
end

for _, kind in ipairs({"motorbike", "quad", "bicycle"}) do
  test("the pull that starts a wheelie doesn't end it: stick back and full throttle, " .. kind, function()
    local w = H.sim({kind = kind})
    w.step(30)
    w.rollTo(8)
    local most, top = 0, 0
    for _ = 1, 75 do
      w.st.mostPush = 0
      w.step(1, 1, 0, 0, 1)
      most, top = math.max(most, w.st.mostPush), math.max(top, w.pitch())
    end
    local s = state()
    eq(s.wheelie, "wheelie", "still in the wheelie after a second and a quarter")
    ok(s.needle and s.needle < 0.9, "the needle isn't off the end yet: " .. tostring(s.needle))
    eq(w.st.airFrames, 0, "never off the ground")
    ok(most < 0.3, "gentle pushes: " .. most)
    ok(top < 60, "the front never goes past " .. top)
    ok(w.st.driver, "still on")
  end)
end

test("a bump the game reads as air mid-wheelie, stick back, is no backflip", function()
  local w = H.sim()
  w.step(30)
  w.rollTo(8)
  for _ = 1, 50 do w.step(1, 1, 0, 0, 1) end
  balance(w, 60)
  local before = w.pitch()
  w.st.blip = 5
  local most = 0
  for _ = 1, 20 do
    w.st.mostPush = 0
    w.step(1, 0.6, 0, 0, 1)
    most = math.max(most, w.st.mostPush)
  end
  ok(w.st.driver, "still on")
  ok(math.abs(w.pitch() - before) < 15, "the bike held its angle: " .. before .. " to " .. w.pitch())
  ok(most < 0.3, "no hard push: " .. most)
  local c = state().combo
  ok(not (c and c.tricks:find("BACKFLIP", 1, true)), "no backflip scored")
end)

test("a hop with the stick still held back stays level, a ramp with the stick back flips", function()
  local w = H.sim()
  w.step(30)
  w.rollTo(10)
  fake.pad_state = fake.pad_state or {}
  fake.pad_state.rs = true
  w.step(30, 0.5, 0, 0, 1)
  fake.pad_state.rs = false
  local top = 0
  for _ = 1, 150 do
    w.step(1, 0.5, 0, 0, 1)
    top = math.max(top, math.abs(w.pitch()))
    if not w.st.air and w.st.airFrames > 0 then break end
  end
  ok(w.st.airFrames > 5, "it hopped")
  ok(w.st.driver, "landed on the wheels")
  ok(top < 50, "no flip off a hop: " .. top)
  w.step(120, 0.5)
  w.launch(10)
  local frames = 0
  while w.st.air and frames < 300 do
    w.step(1, 0.5, 0, 0, frames < 70 and 1 or 0)
    frames = frames + 1
  end
  local c = state().combo
  ok(c and c.tricks:find("BACKFLIP", 1, true), "the ramp's backflip: " .. tostring(c and c.tricks))
end)

test("no speed cap while the bike is in the air or hopping, so nothing floats", function()
  local w = H.sim()
  w.step(30)
  w.rollTo(10)
  ok(w.st.cap > 0, "first gear's cap on the ground")
  w.launch(8)
  w.step(6, 0.5)
  eq(w.st.cap, 0, "no cap in the air")
  local guard = 0
  while w.st.air and guard < 300 do w.step(1, 0.5) guard = guard + 1 end
  w.step(60, 0.5)
  ok(w.st.cap > 0, "the gear's cap is back on the ground")
end)

test("the ride recorder writes what the bike did to bikelog-<model>.csv", function()
  local w = H.sim({config = H.with({balance_assist = 0})})
  w.step(30)
  w.rollTo(8)
  for _ = 1, 50 do w.step(1, 1, 0, 0, 1) end
  balance(w, 120)
  local guard = 0
  while state().wheelie and guard < 400 do w.step(1, 0.2, 0, 0, -1) guard = guard + 1 end
  w.step(400, 0.3)
  local text = fake.files["bikelog-akuma.csv"]
  ok(text, "the file is there")
  ok(text:find("^t_ms,dt_ms,mode,"), "with its header")
  local _, rows = text:gsub("\n", "\n")
  ok(rows > 100, "and the wheelie's frames: " .. rows)
  ok(w.logged("Vice Bike: wheelie "), "and a line in the log for the wheelie")
end)

test("record = false keeps no file", function()
  local w = H.sim({config = H.with({record = false})})
  w.step(30)
  w.rollTo(8)
  for _ = 1, 50 do w.step(1, 1, 0, 0, 1) end
  balance(w, 120)
  w.step(600, 0.3)
  eq(fake.files["bikelog-akuma.csv"], nil)
end)

test("nothing is learnt about which way a push turns the bike: the pitch push never turns round", function()
  -- 0.2.0 took the game's own lean for its push's doing, turned the push round and threw the quad over
  local w = H.sim({kind = "quad", store = '{"tune":{"blazer4":{"sp":-1,"sy":-1,"sr":-1,"p":0.85,"y":0.79,"r":7.09}}}'})
  w.step(30)
  w.rollTo(8)
  local top = 0
  for _ = 1, 240 do
    w.step(1, 1, 0, 0, 1)
    top = math.max(top, w.pitch())
  end
  local s = state()
  eq(s.sign.p, 1, "the pitch push as it is")
  eq(s.gain.p, 3, "and its strength")
  eq(s.wheelie, "wheelie", "the wheelie holds")
  ok(top < 55, "and the front never shoots up: " .. top)
end)

test("the hop is on R3, leaves Cross to the game, and can be turned off", function()
  local w = H.sim()
  w.step(30)
  w.rollTo(10)
  w.press("a", 20, 0.5)
  w.step(30, 0.5)
  eq(w.st.airFrames, 0, "Cross doesn't hop")
  w.press("rs", 20, 0.5)
  w.step(30, 0.5)
  ok(w.st.airFrames > 5, "R3 does")
  fake.reset()
  local off = H.sim({config = H.with({hop = false})})
  off.step(30)
  off.rollTo(10)
  off.press("rs", 20, 0.5)
  off.step(30, 0.5)
  eq(off.st.airFrames, 0, "hop = false: no hop")
end)

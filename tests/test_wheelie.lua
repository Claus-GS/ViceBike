-- Wheelies and stoppies, and the balance meter that keeps them going.
local H = dofile("tests/support/bikesim.lua")

-- the needle as it is with no assist: these tests are about the balance itself
local RAW = H.with({balance_assist = 0})

local function state() return fake.mod_vh.exports.state() end

-- a rider who keeps the needle in the middle with the stick
local function balance(w, frames)
  for _ = 1, frames do
    local s = state()
    local b = s.needle
    if b and s.wheelie == "stoppie" then
      -- a stoppie is carried on the brake
      w.step(1, 0, math.max(0, math.min(1, 0.3 - b)), 0, math.max(-1, math.min(1, 3 * b)))
    elseif b then
      -- the throttle carries it (state().hold holds the balance point), the brake saves it, the stick trims
      w.step(1, math.max(0, math.min(1, (s.hold or 0.6) - b)), b > 0.5 and 1 or 0, 0, math.max(-1, math.min(1, -3 * b)))
    else
      w.step(1, 0.6, 0, 0, 0)
    end
    if not s.wheelie and not w.st.driver then return end
  end
end

local function upIntoWheelie(w)
  w.rollTo(8)
  local guard = 0
  while not (state().wheelie and state().needle) and guard < 120 do w.step(1, 1, 0, 0, 1) guard = guard + 1 end
  return state().wheelie == "wheelie" and state().needle ~= nil
end

test("throttle and the stick pulled back bring the front up to the balance meter", function()
  local w = H.sim({config = RAW})
  w.step(30)
  ok(upIntoWheelie(w), "a wheelie with the meter showing")
  w.step(1, 0.55, 0, 0, 0)
  ok(w.has("WHEELIE"), "the meter's label")
  ok(w.pitch() > 20 and w.pitch() < 50, "the front up near the balance point: " .. w.pitch())
end)

test("kept in the middle, a wheelie goes on, scores by the metre and keeps the combo", function()
  local w = H.sim({config = RAW})
  w.step(30)
  ok(upIntoWheelie(w))
  balance(w, 60 * 8)
  local s = state()
  eq(s.wheelie, "wheelie", "still up after eight seconds")
  ok(w.st.driver, "still on the bike")
  ok(s.distance > 40, "distance " .. tostring(s.distance))
  ok(s.combo and s.combo.tricks:find("WHEELIE", 1, true), "the combo has it")
  ok(s.combo.points > 300, "points " .. tostring(s.combo and s.combo.points))
end)

test("left alone, the needle runs off within a few seconds and it gets livelier with time", function()
  local w = H.sim({config = RAW})
  w.step(30)
  ok(upIntoWheelie(w))
  local frames = 0
  while state().wheelie and frames < 60 * 10 do w.step(1, 0.55, 0, 0, 0) frames = frames + 1 end
  ok(frames < 60 * 6, "the wheelie lasted " .. frames .. " frames with nobody balancing")
end)

test("the needle off the front end sets the front down gently: no crash, the combo banks", function()
  local w = H.sim({config = RAW})
  w.step(30)
  ok(upIntoWheelie(w))
  balance(w, 90)
  local guard = 0
  while state().wheelie and guard < 400 do w.step(1, 0.2, 0, 0, -1) guard = guard + 1 end
  eq(state().wheelie, nil, "the wheelie ended")
  w.step(120, 0.3)
  ok(w.st.driver, "still on the bike")
  ok(math.abs(w.pitch()) < 1, "both wheels down: " .. w.pitch())
  local s = state()
  ok(s.shown and s.shown.kind == "bank" and s.shown.total > 0, "the combo banked")
end)

test("the needle off the back end loops the bike out, a bail", function()
  local w = H.sim({config = RAW})
  w.step(30)
  ok(upIntoWheelie(w))
  balance(w, 30)
  local guard = 0
  while state().wheelie and guard < 300 do w.step(1, 1, 0, 0, 1) guard = guard + 1 end
  local most = 0
  for _ = 1, 150 do
    w.st.mostPush = 0
    w.step(1, 1, 0, 0, 1)
    most = math.max(most, w.st.mostPush)
    if w.st.looped then break end
  end
  ok(w.st.looped, "over the back")
  ok(most < 0.3, "it tips over, it isn't thrown: " .. most)
  eq(w.st.airFrames, 0, "and never leaves the ground")
  ok(w.has("LOOPED OUT") or (state().shown and state().shown.word == "LOOPED OUT"), "the combo is lost")
end)

test("with loop_out off the needle off the back only brings the front down", function()
  local w = H.sim({config = H.with({loop_out = false, balance_assist = 0})})
  w.step(30)
  ok(upIntoWheelie(w))
  local guard = 0
  while state().wheelie and guard < 300 do w.step(1, 1, 0, 0, 1) guard = guard + 1 end
  w.step(90, 0.3)
  ok(w.st.driver and not w.st.looped, "no loop out")
end)

test("a hard brake with the stick forward lifts the back: a stoppie with its own meter", function()
  local w = H.sim({config = RAW})
  w.step(30)
  w.rollTo(16)
  local guard = 0
  while not state().wheelie and guard < 90 do w.step(1, 0, 1, 0, -1) guard = guard + 1 end
  eq(state().wheelie, "stoppie")
  ok(w.pitch() < -5, "the back up: " .. w.pitch())
  guard = 0
  while state().wheelie and guard < 300 do
    local s = state()
    w.step(1, 0, 0.6, 0, s.needle and math.max(-1, math.min(1, s.needle * 3)) or -1)
    guard = guard + 1
  end
  ok(w.st.driver, "still on the bike")
  ok(w.speed() < 3, "it ended as the bike stopped: " .. w.speed())
end)

test("the difficulty makes the needle livelier", function()
  local function lasts(diff)
    fake.reset()
    local w = H.sim({config = H.with({balance_difficulty = diff, balance_assist = 0})})
    w.step(30)
    ok(upIntoWheelie(w))
    local frames = 0
    while state().wheelie and frames < 60 * 12 do w.step(1, 0.55, 0, 0, 0) frames = frames + 1 end
    return frames
  end
  ok(lasts(2.0) < lasts(0.4), "hard runs off sooner")
end)

test("quads and bicycles wheelie too, at their own balance point", function()
  for _, k in ipairs({"quad", "bicycle"}) do
    fake.reset()
    local w = H.sim({kind = k, config = RAW})
    w.step(30)
    ok(upIntoWheelie(w), k .. " wheelie")
    balance(w, 60 * 3)
    eq(state().wheelie, "wheelie", k .. " still up")
  end
end)

test("a game that takes the pushes weaker or stronger still holds the wheelie", function()
  for _, k in ipairs({0.4, 2.5}) do
    fake.reset()
    local w = H.sim({turnGain = k, gameLift = 4, config = RAW})
    w.step(30)
    ok(upIntoWheelie(w), "up, at " .. k)
    balance(w, 60 * 5)
    eq(state().wheelie, "wheelie", "still up at " .. k)
  end
end)

for _, kind in ipairs({"motorbike", "quad", "bicycle"}) do
  test("the wheelie assist holds a wheelie by itself on the throttle, and lets it down when you let go: " .. kind,
  function()
    local w = H.sim({kind = kind, config = H.with({balance_assist = 100})})
    w.step(30)
    w.rollTo(8)
    -- the stick held back and full throttle for three seconds: what a rider who wants a wheelie does
    local top = 0
    for _ = 1, 180 do
      w.step(1, 1, 0, 0, 1)
      top = math.max(top, w.pitch())
    end
    eq(state().wheelie, "wheelie", "still up after three seconds of stick back and full throttle")
    ok(top < 60, "never near going over: " .. top)
    -- the stick let go, some throttle: ten seconds with nobody balancing
    w.step(600, 0.6, 0, 0, 0)
    eq(state().wheelie, "wheelie", "held for ten seconds with the stick let go")
    ok(math.abs(state().needle) < 0.5, "near the middle: " .. tostring(state().needle))
    eq(w.st.airFrames, 0, "never off the ground")
    -- off the throttle: the front comes down by itself, gently
    local guard = 0
    while state().wheelie and guard < 300 do w.step(1, 0, 0, 0, 0) guard = guard + 1 end
    eq(state().wheelie, nil, "down within five seconds of letting go (" .. guard .. " frames)")
    w.step(90, 0.3)
    ok(w.st.driver, "still on")
    ok(math.abs(w.pitch()) < 2, "both wheels down")
  end)
end

test("the throttle carries the wheelie: wide open it goes over, held it holds, shut it drops, the brake saves it",
function()
  local function up()
    local w = H.sim({config = RAW})
    w.step(30)
    ok(upIntoWheelie(w))
    balance(w, 90)
    return w
  end
  -- the holding throttle, stick let go: near the balance point for two seconds
  local w = up()
  local hold = state().hold
  ok(hold >= 0.5 and hold <= 0.8, "a throttle the bike keeps its speed on: " .. tostring(hold))
  for _ = 1, 120 do w.step(1, state().hold, 0, 0, 0) end
  eq(state().wheelie, "wheelie", "the holding throttle holds it")
  -- wide open, stick let go: over the back
  local guard = 0
  while state().wheelie and guard < 240 do w.step(1, 1, 0, 0, 0) guard = guard + 1 end
  eq(state().wheelie, nil, "wide open it goes over")
  ok(w.logged("ended: loop"), "off the back end")
  ok(guard > 20, "not at once: " .. guard .. " frames")
  -- shut: the front drops
  fake.reset()
  w = up()
  guard = 0
  while state().wheelie and guard < 240 do w.step(1, 0, 0, 0, 0) guard = guard + 1 end
  ok(w.logged("ended: fall"), "throttle shut, the front comes down")
  -- a quarter of the throttle is too little, even with the stick held right back (the 0.4.0 ride: 40 km/h in the green)
  fake.reset()
  w = up()
  guard = 0
  while state().wheelie and guard < 360 do w.step(1, 0.25, 0, 0, 1) guard = guard + 1 end
  ok(w.logged("ended: fall"), "a quarter throttle and the stick back: the front comes down")
  -- going over, the brake brings it back
  fake.reset()
  w = up()
  guard = 0
  while (state().needle or 1) < 0.7 and guard < 240 do w.step(1, 1, 0, 0, 0) guard = guard + 1 end
  ok(state().wheelie and state().needle >= 0.7, "nearly over")
  w.step(24, 1, 1, 0, 0)
  ok(state().wheelie and state().needle < 0.5, "the brake brings it back: " .. tostring(state().needle))
  -- and Cross is a brake too
  guard = 0
  while (state().needle or 1) < 0.7 and guard < 240 do w.step(1, 1, 0, 0, 0) guard = guard + 1 end
  w.hold("a", true)
  w.step(24, 1, 0, 0, 0)
  w.hold("a", false)
  ok(state().wheelie and state().needle < 0.5, "and so does Cross: " .. tostring(state().needle))
end)

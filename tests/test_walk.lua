-- Walking the bike back: with the engine off, before its kick, the brake pushes the bike backwards by the rider's
-- feet, and the engine stays off.
local H = dofile("tests/support/bikesim.lua")

local function near(v, goal, by, what)
  ok(math.abs(v - goal) <= by, string.format("%s: %.2f, not %.2f", what or "near", v, goal))
end
local function state() return fake.mod_vh.exports.state() end

-- a bike the rider walks up to and gets on, its engine waiting for a kick
local function getOn(opts, noPad)
  local w = H.sim(opts)
  w.st.noPad = noPad
  fake.enter(nil)
  w.step(3)
  if not noPad then w.press("y", 3) end
  fake.enter(w.bike)
  w.step(3)
  ok(state().kick and not w.st.engine, "the engine waits for its kick")
  return w
end

test("the brake walks a bike back with its engine off, at a walking pace, and the engine stays off", function()
  local w = getOn()
  w.step(120, 0, 1)
  near(w.st.s, -1.5, 0.15, "a walk")
  ok(not w.st.engine and state().kick.done == 0, "the engine is off, no kick given")
  eq(w.st.hops, 0, "no hop")
  w.step(60)
  near(w.st.s, 0, 0.15, "let go, it stands")
  local walks = w.st.walks
  w.step(60)
  eq(w.st.walks, walks, "and nothing is pushed any more")
  ok(w.logged("with the engine off, up to 1."), "the log says how it went")
end)

test("a light press walks slower", function()
  local w = getOn()
  w.step(120, 0, 0.4)
  near(w.st.s, -0.6, 0.12)
end)

test("on the keyboard the brake key walks it back too", function()
  local w = getOn(nil, true)
  w.step(120, 0, 1)
  near(w.st.s, -1.5, 0.15)
  ok(not w.st.engine)
end)

test("a game that makes more or less of a push, and a slope, get the same walk; a push is never a shove", function()
  for _, gain in ipairs({0.4, 1, 3}) do
    for _, hill in ipairs({-2, 0, 2}) do
      local w = getOn({walkGain = gain})
      w.st.hill = hill
      w.step(200, 0, 1)
      near(w.st.s, -1.5, 0.3, "gain " .. gain .. ", hill " .. hill)
      ok(w.st.mostWalk <= 9.01, "never over 9 m/s2: " .. w.st.mostWalk)
      fake.reset()
    end
  end
end)

test("after walking back the bike is kicked over as ever, and then the brake is the game's", function()
  local w = getOn()
  w.step(60, 0, 1)
  w.step(40)
  for _ = 1, 3 do
    fake.pad_state.ly = 1
    w.step(4, 0.6)
    fake.pad_state.ly = -1
    w.step(4, 0.6)
  end
  fake.pad_state.ly = 0
  ok(w.st.engine, "started")
  w.step(120)
  local walks = w.st.walks
  w.step(60, 0, 1)
  eq(w.st.walks, walks, "no push with the engine running")
end)

test("no push on the throttle, in the air, rolling forward, lying over, or with the kickstart off", function()
  local w = getOn()
  w.step(30, 1, 1)
  eq(w.st.walks, nil, "the throttle: he is starting it")
  w.st.s = 2.5
  w.step(5, 0, 0.3)
  eq(w.st.walks, nil, "rolling forward the brake is a brake")
  fake.reset()
  w = getOn()
  w.launch(3)
  w.step(10, 0, 1)
  eq(w.st.walks, nil, "in the air")
  fake.reset()
  w = getOn()
  w.st.lean, w.st.slope = 1, true
  w.step(10, 0, 1)
  eq(w.st.walks, nil, "on its side")
  fake.reset()
  w = H.sim({config = H.with({kickstart = "false"})})
  fake.enter(nil)
  w.step(3)
  fake.enter(w.bike)
  w.step(60, 0, 1)
  eq(w.st.walks, nil, "a bike that starts by itself reverses by itself")
end)

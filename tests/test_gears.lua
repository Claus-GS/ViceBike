-- The gearbox on motorbikes and quads, through ViceShift.asi's speed cap, and the buttons kept from the game.
local H = dofile("tests/support/bikesim.lua")
local function state() return fake.mod_vh.exports.state() end
local function tops(n, vmax, spacing)
  local t = {}
  for g = 1, n do t[g] = (vmax or 61) * (g / n) ^ (spacing or 0.72) end
  return t
end
local T = tops(6)
local function bit(n) return 1 << n end

test("each gear's top is the bike's speed cap, and Circle shifts up", function()
  local w = H.sim()
  w.step(30)
  eq(state().gears, 6)
  ok(math.abs(w.st.cap - T[1]) < 0.01, "first's cap " .. w.st.cap)
  w.rollTo(T[1] * 0.99)
  w.step(60, 1)
  ok(w.speed() <= T[1] + 0.01, "held at the limiter: " .. w.speed())
  w.press("b", 2, 1)
  eq(state().gear, 2)
  w.step(5, 1)
  ok(math.abs(w.st.cap - T[2]) < 0.01, "second's cap")
end)

test("a downshift that would over-rev is refused, a good one is taken", function()
  local w = H.sim()
  w.step(30)
  for g = 2, 3 do
    w.rollTo(T[g - 1] * 0.97)
    w.press("b", 2, 1)
    eq(state().gear, g)
  end
  w.rollTo(T[2] * 1.1)
  w.press("x", 2, 1)
  eq(state().gear, 3, "refused at " .. w.speed())
  w.step(200, 0, 0.6)
  w.press("x", 2, 0)
  eq(state().gear, 2, "taken once slow enough")
end)

test("the top gear has no cap, and quads get quad_gears", function()
  local w = H.sim()
  w.step(30)
  for _ = 1, 5 do
    w.rollTo(math.min(w.speed() + 0.1, T[state().gear] * 0.97))
    w.press("b", 2, 1)
  end
  eq(state().gear, 6)
  w.step(3, 1)
  eq(w.st.cap, 0, "no limiter in top")
  fake.reset()
  w = H.sim({kind = "quad"})
  w.step(30)
  eq(state().gears, 5)
end)

test("the shift and hop buttons and the clutch are kept from the game; a bicycle keeps only its hop", function()
  local w = H.sim()
  w.step(30)
  eq(w.st.hide, bit(8) | bit(1) | bit(2) | bit(9), "R3, Circle, Square, L1")
  fake.reset()
  w = H.sim({kind = "bicycle"})
  w.step(30)
  eq(state().gears, 0, "no gears on a bicycle")
  eq(w.st.hide, bit(8), "R3 only")
  fake.reset()
  w = H.sim({config = H.with({hop = false})})
  w.step(30)
  eq(w.st.hide, bit(1) | bit(2) | bit(9), "with the hop off its button is the game's")
end)

test("off the bike the cap and the buttons go back to the game, once", function()
  local w = H.sim()
  w.step(30)
  fake.enter(nil)
  w.step(5)
  eq(w.st.cap, 0)
  eq(w.st.hide, 0)
  local n = w.st.states
  w.step(60)
  eq(w.st.states, n, "nothing more is sent on foot")
end)

test("without ViceShift.asi there are no gears, and the rest still works", function()
  local w = H.sim({plugin = false})
  w.step(60 * 32)
  eq(state().gears, 0)
  ok(w.logged("didn't answer"), "the log says why")
  ok(fake.noted("no gears"), "and a note")
  w.rollTo(8)
  local guard = 0
  while not state().wheelie and guard < 120 do w.step(1, 1, 0, 0, 1) guard = guard + 1 end
  eq(state().wheelie, "wheelie", "wheelies work")
end)

test("the clutch held revs the engine with no drive; let out with the revs up, the front comes up", function()
  local w = H.sim()
  w.step(30)
  w.rollTo(5, 0.4)
  w.hold("lb", true)
  w.step(40, 1)
  ok(state().rpm > 0.8, "revs up: " .. state().rpm)
  ok(w.speed() < 5.6, "no drive: " .. w.speed())
  w.hold("lb", false)
  local most = 0
  for _ = 1, 40 do w.step(1, 1) most = math.max(most, w.pitch()) end
  ok(most > 8, "a clutch-up wheelie: " .. most)
  ok(w.st.power > 1, "and a kick of power")
end)

test("short gears pull harder, and the power goes back to 1 off the bike", function()
  local w = H.sim()
  w.step(30)
  w.step(10, 1)
  ok(w.st.power > 1.1, "first pulls harder: " .. w.st.power)
  fake.enter(nil)
  w.step(3)
  eq(w.st.power, 1.0)
end)

test("no native fails in a run of everything", function()
  local w = H.sim()
  w.step(30)
  w.rollTo(10)
  for _ = 1, 60 do w.step(1, 1, 0, 0, 1) end
  for _ = 1, 60 do w.step(1, 0.2, 0, 0, -1) end
  w.press("rs", 20, 0.5)
  w.step(30, 0.5, 0, 1, 1)
  w.launch(8)
  for _ = 1, 120 do w.step(1, 0.5, 0, 0.5, 0.5) end
  fake.press("F11")
  w.step(10)
  for _, l in ipairs(fake.logs) do ok(not l:find("failed", 1, true), l) ok(not l:find("stopped", 1, true), l) end
end)

test("a motorbike the game doesn't call a bike is known by name, or found by the way it leans", function()
  local w = H.sim({name = "manchez", gameSaysBike = false})
  w.step(30)
  eq(state().gears, 6, "a Manchez by name")
  ok(w.logged("manchez, motorbike (by name)"), "and the log says how")
  fake.reset()
  w = H.sim({name = "newbike", gameSaysBike = false})
  w.step(30)
  w.rollTo(8)
  eq(state().gears, 0, "an unknown name is left alone at first")
  w.st.lean = 0.4
  w.step(30, 0.6)
  w.st.lean = -0.4
  w.step(30, 0.6)
  w.st.lean = 0
  w.step(10, 0.6)
  eq(state().gears, 6, "leant both ways, it is a motorbike")
  ok(w.logged("newbike leans into its turns like a motorbike"), "the log says so")
  ok(w.store():find('"newbike"', 1, true), "and it is kept")
  fake.reset()
  w = H.sim({name = "newbike", gameSaysBike = false, store = '{"bikes2":{"newbike":true}}'})
  w.step(30)
  eq(state().gears, 6, "from the first metre the next time")
end)

test("a car is never taken for a motorbike: not on a slope, not with doors, not from the list of 0.5.0", function()
  local function ride(w)
    w.step(30)
    w.rollTo(8)
    w.st.lean = 0.4
    w.step(30, 0.6)
    w.st.lean = -0.4
    w.step(30, 0.6)
    w.st.lean = 0
    w.step(10, 0.6)
  end
  -- standing at an angle without turning for it: a slope
  local w = H.sim({name = "elegy", gameSaysBike = false})
  w.st.slope = true
  ride(w)
  eq(state().gears, 0, "left alone on slopes")
  ok(not w.store():find("elegy", 1, true), "and not kept")
  -- it has doors
  fake.reset()
  w = H.sim({name = "elegy", gameSaysBike = false, doors = 2})
  ride(w)
  eq(state().gears, 0, "a thing with doors is no bike, however it leans")
  -- the list 0.3.2 to 0.5.0 kept, with a car in it
  fake.reset()
  w = H.sim({name = "elegy", gameSaysBike = false, doors = 2, store = '{"bikes":{"elegy":true},"best":7}'})
  w.step(30)
  eq(state().gears, 0, "the old list counts for nothing")
  ok(not w.store():find("elegy", 1, true), "and is gone from the store")
  ok(w.store():find('"best":7', 1, true), "the rest of the store is kept")
end)

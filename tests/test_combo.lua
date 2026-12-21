-- The trick combo: tricks add up, a wheelie links them, the combo banks on the ground and a bail loses it.
local H = dofile("tests/support/bikesim.lua")
local function state() return fake.mod_vh.exports.state() end

local function jump(w, ly, lx, vz)
  w.launch(vz or 10)
  local f = 0
  while w.st.air and f < 300 do w.step(1, 0.5, 0, f < 60 and (lx or 0) or 0, f < 70 and (ly or 0) or 0) f = f + 1 end
end

local function balance(w, frames)
  for _ = 1, frames do
    local s = state()
    w.step(1, s.needle and 0.55 or 1, 0, 0, s.needle and math.max(-1, math.min(1, -s.needle * 3 - 0.15)) or 1)
  end
end

test("a flip, a wheelie between and another jump make one combo, banked with the multiplier", function()
  local w = H.sim()
  w.step(30)
  w.rollTo(12)
  jump(w, 1)
  w.step(10, 0.5)
  -- into a wheelie before the combo runs out (a manual links it)
  balance(w, 60 * 3)
  eq(state().wheelie, "wheelie")
  w.press("rs", 20, 0.55)  -- a hop out of the wheelie
  jump(w, 0, 1, 8)
  local c = state().combo
  ok(c, "still one combo")
  ok(c.tricks:find("BACKFLIP", 1, true) and c.tricks:find("WHEELIE", 1, true), c.tricks)
  ok(c.mult >= 4, "multiplier " .. c.mult .. ": " .. c.tricks)
  local pts, mult = c.points, c.mult
  w.step(120, 0.5)
  local sh = state().shown
  ok(sh and sh.kind == "bank", "banked")
  ok(math.abs(sh.total - math.floor(pts * mult + 0.5)) <= 1, "points times multiplier")
  eq(state().best, sh.total, "the best so far")
  ok(w.store():find('"best":' .. sh.total, 1, true), "kept in store.json")
end)

test("the same trick again in a combo is worth less", function()
  local w = H.sim({config = H.with({air_assist = true})})
  w.step(30)
  w.rollTo(12)
  jump(w, 1)
  local first = state().combo.points
  w.step(5, 0.5)
  jump(w, 1)
  local second = state().combo.points - first
  ok(second < first * 0.85, "second backflip " .. second .. " after " .. first)
end)

test("on the ground the combo waits a moment, then banks; the best survives a restart", function()
  local w = H.sim()
  w.step(30)
  w.rollTo(12)
  jump(w, 1)
  w.step(40, 0.5)
  ok(state().combo, "still waiting")
  w.step(60, 0.5)
  eq(state().combo, nil, "banked")
  local best = state().best
  ok(best > 0)
  fake.restart()
  fake.models[0xB1] = {name = "akuma", kind = "vehicle"}
  eq(fake.mod_vh.exports.state().best, best, "the best is kept")
end)

test("the score off: no combo and nothing drawn", function()
  local w = H.sim({config = H.with({score = false})})
  w.step(30)
  w.rollTo(12)
  jump(w, 1)
  eq(state().combo, nil)
  ok(not w.has("BACKFLIP"))
end)

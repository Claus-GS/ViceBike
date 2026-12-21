-- The F12 menu: it opens from the keyboard and the pad, fits on the screen, and its changes are kept.
local H = dofile("tests/support/bikesim.lua")

local function onScreen()
  for _, d in ipairs(fake.draws) do
    if d.y ~= nil then
      local bottom = d.kind == "text" and d.y + d.size or (d.h and d.y + d.h) or d.y
      ok(bottom <= 1.0005, "drawn below the screen at y " .. bottom .. " (" .. tostring(d.text) .. ")")
    end
  end
end
local function label(s)
  for _, d in ipairs(fake.draws) do if d.kind == "text" and d.text == s then return true end end
  return false
end

test("F12 opens it, with everything on one page that fits the screen", function()
  local w = H.sim()
  w.step(10)
  fake.press("F12")
  w.step(2)
  for _, l in ipairs({"Vice Bike (everything)", "Balance difficulty", "Hop height (m)", "Flips and spins in the air",
    "Manual gears (motorbikes and quads)", "Clutch on L1", "Trick score", "Close (F12)"}) do
    ok(label(l), "on the page: " .. l)
  end
  onScreen()
end)

test("L3 + R3 held half a second open it and close it again", function()
  local w = H.sim()
  w.step(10)
  w.hold("ls", true) w.hold("rs", true)
  w.step(40)
  ok(label("Balance difficulty"), "open")
  w.hold("ls", false) w.hold("rs", false)
  w.step(5)
  w.hold("ls", true) w.hold("rs", true)
  w.step(40)
  w.hold("ls", false) w.hold("rs", false)
  w.step(2)
  ok(not label("Balance difficulty"), "closed")
end)

test("the menu's changes are kept in store.json and come back after a restart", function()
  local w = H.sim()
  w.step(10)
  fake.mod_vh.store.set("menu", {balance_difficulty = 2.0, loop_out = false})
  fake.restart()
  w = H.sim({store = fake.files["store.json"]})
  w.step(10)
  fake.press("F12")
  w.step(2)
  ok(w.store():find('"balance_difficulty":2', 1, true), "kept")
end)

test("a mistake in config.lua gives the defaults and says so", function()
  local w = H.sim({config = "return {hop_height = "})
  w.step(5)
  ok(fake.noted("config.lua has a mistake"), "a note")
  ok(w.logged("loaded"), "it still runs")
end)

test("bad values are kept in range or ignored", function()
  local w = H.sim({config = H.with({hop_height = 9, pad_hop = '"z"', units = '"furlongs"'})})
  w.step(5)
  ok(w.logged("pad_hop \"z\" isn't a pad button name"), "bad button")
  ok(w.logged("units can't be"), "bad choice")
end)

test("the top switch turns everything off and on again, and it's kept", function()
  local w = H.sim()
  w.step(10)
  fake.mod_vh.store.set("menu", {mod_on = false})
  fake.restart()
  w = H.sim({store = fake.files["store.json"]})
  w.step(30)
  eq(w.st.hide, 0, "nothing kept from the game")
  eq(fake.mod_vh.exports.state().gears, 0, "no gears")
  fake.press("F12")
  w.step(3)
  ok(label("Vice Bike (everything)"), "the menu still opens to turn it on")
end)

test("with Vice Shift there, F12 opens this menu only on a bike", function()
  local w = H.sim()
  fake.event("viceshift:yields", '{"bikes":true}')
  w.step(10)
  fake.enter(nil)
  w.step(5)
  fake.press("F12")
  w.step(3)
  ok(not label("Vice Bike (everything)"), "on foot: Vice Shift's menu, not this one")
  fake.enter(w.bike)
  w.step(5)
  fake.press("F12")
  w.step(3)
  ok(label("Vice Bike (everything)"), "on the bike: this one")
end)

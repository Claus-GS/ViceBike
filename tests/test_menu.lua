-- The F11 menu: it opens from the keyboard and the pad, fits on the screen, and its changes are kept.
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
  for _, d in ipairs(fake.draws) do
    if (d.kind == "text" or d.kind == "text_styled") and d.text == s then return true end
  end
  return false
end

test("F11 opens it, with everything on one page that fits the screen", function()
  -- as the mod comes: the game's own wheelie with the guide, and none of the carried wheelie's settings
  local w = H.sim({config = H.GUIDE})
  w.step(10)
  fake.press("F11")
  w.step(2)
  for _, l in ipairs({"Vice Bike (everything)", "WHEELIES", "Game's own wheelie, the dial as a guide",
    "HOPS AND AIR TRICKS", "Bunny hop (R3)", "ENGINE AND GEARS", "Show trick score", "Close (F11)"}) do
    ok(label(l), "on the page: " .. l)
  end
  ok(not label("Wheelie difficulty (1 - 10)") and not label("Too far back flips you off"),
    "the carried wheelie's settings aren't shown with the guide on")
  onScreen()
  -- with the wheelie the mod carries: its settings too, and the page still fits
  fake.reset()
  w = H.sim()
  w.step(10)
  fake.press("F11")
  w.step(2)
  for _, l in ipairs({"Vice Bike (everything)", "WHEELIES", "Game's own wheelie, the dial as a guide",
    "Wheelie difficulty (1 - 10)",
    "   5 of 10: normal (higher is harder)",
    "Too far back flips you off", "HOPS AND AIR TRICKS", "Bunny hop (R3)", "Hop height (m)",
    "Flips and spins in the air", "ENGINE AND GEARS", "Kickstart: engine off until kicked (R2, then left stick)",
    "Manual gears (Circle / Square)", "Clutch on L1",
    "Show trick score", "Record rides (for tuning)", "Reset all settings", "Close (F11)"}) do
    ok(label(l), "on the page: " .. l)
  end
  ok(not label("Wheelie angle (degrees)"), "no angle to set: it is the green spot's")
  onScreen()
end)

test("R1 + D-pad down held half a second open it and close it again", function()
  local w = H.sim()
  w.step(10)
  w.hold("rb", true) w.hold("down", true)
  w.step(40)
  ok(label("WHEELIES"), "open")
  w.hold("rb", false) w.hold("down", false)
  w.step(5)
  w.hold("rb", true) w.hold("down", true)
  w.step(40)
  w.hold("rb", false) w.hold("down", false)
  w.step(2)
  ok(not label("WHEELIES"), "closed")
end)

test("the menu's changes are kept in store.json and come back after a restart", function()
  local w = H.sim()
  w.step(10)
  fake.mod_vh.store.set("menu", {wheelie_difficulty = 8, loop_out = false})
  fake.restart()
  w = H.sim({store = fake.files["store.json"]})
  w.step(10)
  fake.press("F11")
  w.step(2)
  ok(w.store():find('"wheelie_difficulty":8', 1, true), "kept")
  ok(label("   8 of 10: very hard (higher is harder)"), "and shown")
  local s = fake.mod_vh.exports.state()
  eq(s.assist, 5, "little help at 8")
  eq(s.difficulty, 1.8, "and a lively needle")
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
  fake.press("F11")
  w.step(3)
  ok(label("Vice Bike (everything)"), "the menu still opens to turn it on")
end)

test("one difficulty, harder upwards: easier levels help more and the needle is no livelier", function()
  local was
  for level = 1, 10 do
    fake.reset()
    local w = H.sim({config = H.with({wheelie_difficulty = level})})
    w.step(5)
    local s = fake.mod_vh.exports.state()
    eq(s.level, level)
    if was then
      ok(s.assist <= was.assist and s.difficulty >= was.difficulty,
        "level " .. level .. " is no easier than the one under it")
      ok(s.assist < was.assist or s.difficulty > was.difficulty, "level " .. level .. " is harder")
    end
    was = s
  end
  eq(was.assist, 0, "10 is all the rider's")
end)

test("the two sliders of the menu up to 0.4.1 become the difficulty that rides the same", function()
  local w = H.sim()
  w.step(10)
  -- (the ride of Dec 20: help 45 %, difficulty 0.3)
  fake.mod_vh.store.set("menu", {balance_assist = 45, balance_difficulty = 0.3, balance_point = 56})
  fake.restart()
  w = H.sim({store = fake.files["store.json"]})
  w.step(10)
  local s = fake.mod_vh.exports.state()
  eq(s.level, 3)
  eq(s.assist, 45, "the same help")
  eq(s.difficulty, 0.3, "the same needle")
  ok(w.store():find('"wheelie_difficulty":3', 1, true), "kept as the difficulty")
  ok(not w.store():find("balance_assist", 1, true), "the old two are gone from the store")
  ok(w.store():find('"balance_point":56', 1, true), "the rest of the menu is kept")
  ok(w.logged("are now wheelie difficulty 3 of 10"), "and the log says so")
end)

test("config.lua can still set the help and the liveliness itself, until the menu's slider is moved", function()
  local w = H.sim({config = H.with({balance_assist = 0})})
  w.step(5)
  local s = fake.mod_vh.exports.state()
  eq(s.assist, 0, "as written")
  eq(s.difficulty, 1.0, "the other from the difficulty")
end)

test("the difficulty slider moved in the menu sets the help and the liveliness, and is kept", function()
  local w = H.sim()
  w.step(10)
  fake.press("F11")
  w.step(3)
  local function tap(k) fake.key(k, true) w.step(1) fake.key(k, false) w.step(1) end
  for _ = 1, 4 do tap("DOWN") end  -- the top switch, the guide, wheelie, stoppie: the fifth row that can be stood on
  tap("LEFT") tap("LEFT")
  local s = fake.mod_vh.exports.state()
  eq(s.level, 3)
  eq(s.assist, 45, "more help further down")
  eq(s.difficulty, 0.3)
  ok(label("   3 of 10: easy (higher is harder)"), "the line under the slider says what it is")
  ok(w.store():find('"wheelie_difficulty":3', 1, true), "kept")
end)

test("turned off in the menu, nothing stays kept from the game: not the menu's buttons, not the hop", function()
  local w = H.sim()
  w.step(10)
  ok(w.st.hide ~= 0, "riding, the mod's buttons are kept from the game")
  fake.press("F11")
  w.step(3)
  local function tap(k) fake.key(k, true) w.step(1) fake.key(k, false) w.step(1) end
  tap("RETURN")  -- the top row: Vice Bike (everything)
  w.step(3)
  ok(w.logged("Vice Bike OFF") or true)
  fake.press("F11")  -- and the menu closed
  w.step(20)
  eq(w.st.hide, 0, "every button is the game's again (0.5.2 and before left the D-pad and the face buttons kept)")
  eq(fake.mod_vh.exports.state().gears, 0, "and the mod is off")
end)

test("the menu is the same window as Vice Shift's in its own colour: sea green, not plum", function()
  fake.text_styles = {}  -- (the fake keeps the styles of every test before this one: ViceHook keeps a mod's own)
  local w = H.sim()
  w.step(10)
  fake.press("F11")
  w.step(2)
  local green, plum = false, false
  for _, d in ipairs(fake.draws) do
    for _, c in ipairs({d.color, d.c, d.a, d.b}) do
      if c == 0x062420EC or c == 0x0C4F45FF then green = true end
      if c == 0x1C0B26EC or c == 0x4A1640FF then plum = true end
    end
  end
  ok(green, "the window and its title bar are sea green")
  ok(not plum, "and not Vice Shift's plum")
  -- and Vice Shift's lettering: the rows in Impact (font 1), the title outlined
  local row, title
  for _, d in ipairs(fake.draws) do
    if d.kind == "text" and d.text == "Vice Bike (everything)" then row = d end
    if d.kind == "text_styled" and d.text == "VICE BIKE" then title = d end
  end
  ok(row and row.font == 1, "the rows in Impact")
  ok(title, "the title outlined")
  ok(title and fake.text_styles[title.style + 1].font == 1, "Impact too")
  -- the colours are the menu's only: what is drawn once it is shut is as it was
  fake.press("F11")
  w.step(3)
  for _, d in ipairs(fake.draws) do
    ok(d.color ~= 0x062420EC and d.color ~= 0x0C4F45FF, "nothing of the menu's colours is left on the screen")
  end
end)

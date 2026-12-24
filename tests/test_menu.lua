-- The F11 menu: it opens from the keyboard and the pad, fits on the screen, and its changes are kept.
local H = dofile("tests/support/bikesim.lua")

local function state() return fake.mod_vh.exports.state() end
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
-- any text on the screen with S in it
local function says(s)
  for _, d in ipairs(fake.draws) do
    if (d.kind == "text" or d.kind == "text_styled") and type(d.text) == "string" and d.text:find(s, 1, true) then
      return d.text
    end
  end
  return nil
end
local function tap(w, k) fake.key(k, true) w.step(1) fake.key(k, false) w.step(1) end
-- The rows that can be stood on, from the top, with the wheelie the mod carries and the hop on: 1 the top switch,
-- 2 balance wheelies, 3 the wheelie's start assist, 4 the stoppie's, 5 the difficulty, 6 the flip, 7 the hop, 8 its
-- height, 9 the kickstart, 10 the dial, 11 each wheelie's length, 12 Reset all settings, 13 Close.
local function open(w, row)
  fake.press("F11")
  w.step(3)
  for _ = 2, row or 1 do tap(w, "DOWN") end
end

-- what the mod no longer has, and what its rows were called before: none of it is on the page
local GONE = {"HOPS AND AIR TRICKS", "Flips and spins in the air", "Show trick score",
  "Record rides (for tuning)", "Manual gears (Circle / Square)", "Number of gears", "Wheelie angle (degrees)",
  "Game's own wheelie, the dial as a guide", "Wheelies (throttle + stick back)", "Stoppies (brake + stick forward)",
  "Wheelie difficulty (1 - 10)", "Too far back flips you off", "Hop height (m)", "ENGINE",
  "Kickstart: engine off until kicked", "Show the balance dial", "Show each wheelie's length"}

test("F11 opens it, with everything on one page that fits the screen", function()
  -- as the mod comes: the wheelie the mod carries, with its settings
  local w = H.sim()
  w.step(10)
  open(w)
  for _, l in ipairs({"Vice Wheelie (everything)", "Longest wheelie 0 m, stoppie 0 m", "WHEELIES",
    "Balance wheelies", "Wheelie start assist", "Stoppie start assist", "Difficulty",
    "   5 of 10: normal (higher is harder)", "Flip over when too far back",
    "BUNNY HOP", "Bunny hop", "Hop height", "KICKSTART", "Bikes need a kick to start",
    "DISPLAY", "Balance dial", "Wheelie length", "Reset all settings", "Close (F11)"}) do
    ok(label(l), "on the page: " .. l)
  end
  for _, l in ipairs(GONE) do ok(not label(l), "not on the page: " .. l) end
  ok(not label("   The game's own wheelie, the dial as a guide"), "nor the line that says the balance wheelie is off")
  ok(not says("Vice Bike") and not says("Vice Shift") and not says("gear"), "and not a word of another mod or gears")
  onScreen()
  -- with the guide: none of the carried wheelie's settings, a line that says what the wheelie then is, and the
  -- page still fits
  fake.reset()
  w = H.sim({config = H.GUIDE})
  w.step(10)
  open(w)
  for _, l in ipairs({"Vice Wheelie (everything)", "WHEELIES", "Balance wheelies",
    "   The game's own wheelie, the dial as a guide", "BUNNY HOP", "Bunny hop", "Hop height", "KICKSTART",
    "Bikes need a kick to start", "DISPLAY", "Balance dial", "Wheelie length", "Close (F11)"}) do
    ok(label(l), "on the page: " .. l)
  end
  ok(not label("Difficulty") and not label("Flip over when too far back") and
    not label("Wheelie start assist") and not label("Stoppie start assist"),
    "the carried wheelie's settings aren't shown with the guide on")
  onScreen()
end)

test("Balance wheelies is ticked when the mod carries the wheelie, and not with the game's own", function()
  -- (a tick is drawn as a small box in the menu's accent colour inside the row's box: counted on the page)
  local function ticks()
    local n = 0
    for _, d in ipairs(fake.draws) do
      if d.kind == "rect" and d.color == 0x1FCF96FF and d.w < 0.02 then n = n + 1 end
    end
    return n
  end
  local w = H.sim()
  w.step(10)
  open(w)
  local carried = ticks()
  fake.reset()
  w = H.sim({config = H.GUIDE})
  w.step(10)
  open(w)
  -- with the guide: balance wheelies unticked, and its three switches (both assists, the flip) not on the page
  eq(carried - ticks(), 4, "one tick fewer for the switch itself, three for the rows that went")
end)

test("the line under the top switch says what the rider needs to know", function()
  -- not on a bike
  fake.load("mod")
  fake.frame(5)
  fake.press("F11")
  fake.frame(3)
  ok(label("Get on a bike, a quad or a bicycle"), "on foot")
  -- no plugin: the hop button is the game's too
  fake.reset()
  local w = H.sim({plugin = false, config = H.with({pad_hop = '"rs"'})})
  w.step(2000)  -- (it asks for half a minute before it takes the plugin for missing)
  open(w)
  ok(label("No ViceWheelie.asi: the hop button does its usual job too"), "no plugin: " .. tostring(says("ViceWheelie")))
  -- no controller, and no lean keys
  fake.reset()
  w = H.sim({config = H.with({key_lean_back = '""'})})
  w.st.noPad = true
  w.step(90)
  open(w)
  ok(label("No controller: the game's own wheelie, the dial as a guide"), "no controller")
  -- and the longest wheelie so far
  fake.reset()
  w = H.sim({store = '{"best":{"wheelie":212,"stoppie":18}}'})
  w.step(10)
  open(w)
  ok(label("Longest wheelie 212 m, stoppie 18 m"), "the longest: " .. tostring(says("Longest")))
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
  fake.restart(true)
  w = H.sim({store = fake.files["store.json"]})
  w.step(10)
  open(w)
  ok(w.store():find('"wheelie_difficulty":8', 1, true), "kept")
  ok(label("   8 of 10: very hard (higher is harder)"), "and shown")
  local s = state()
  eq(s.assist, 5, "little help at 8")
  eq(s.difficulty, 1.8, "and a lively needle")
end)

test("a store with settings this mod doesn't have is no trouble: they are left alone", function()
  -- (a store.json brought over from the mod this one grew out of)
  local w = H.sim({store = '{"menu":{"score":true,"kickstart":true,"air_control":true,"wheelie_difficulty":7,' ..
    '"hop_height":1.4,"wheelie_guide":false,"mod_on":true},"hop":{"akuma":1.03},"bikes2":{"alvinov1":true}}'})
  w.step(30)
  local s = state()
  eq(s.level, 7, "the difficulty is taken")
  ok(math.abs(s.hopGain - 1.03) < 1e-9, "and what the hop learnt: " .. s.hopGain)
  ok(not w.logged("error") and not w.logged("stopped"), "nothing goes wrong")
  open(w)
  ok(label("   7 of 10: hard (higher is harder)"), "and the menu shows it: " .. tostring(says(" of 10")))
end)

test("a mistake in config.lua gives the defaults and says so", function()
  local w = H.sim({config = "return {hop_height = "})
  w.step(5)
  ok(fake.noted("config.lua has a mistake"), "a note")
  ok(w.logged("loaded"), "it still runs")
  eq(state().level, 5, "on the defaults")
end)

test("bad values are kept in range or ignored", function()
  local w = H.sim({config = H.with({hop_height = 9, pad_hop = '"z"'})})
  w.step(5)
  ok(w.logged("pad_hop \"z\" isn't a pad button name"), "bad button")
end)

test("the top switch turns everything off and on again, and it's kept", function()
  local w = H.sim()
  w.step(10)
  fake.mod_vh.store.set("menu", {mod_on = false})
  fake.restart(true)
  w = H.sim({store = fake.files["store.json"]})
  w.step(30)
  eq(w.st.hide, 0, "nothing kept from the game")
  w.rollTo(8)
  for _ = 1, 90 do w.step(1, 1, 0, 0, 1) end
  eq(state().wheelie, nil, "no wheelie of the mod's")
  eq(w.st.turnPushes, 0, "and nothing pushed")
  w.press("rs", 20, 0.5)
  w.step(30, 0.5)
  eq(w.st.hops, 0, "no hop")
  open(w)
  ok(label("Vice Wheelie (everything)"), "the menu still opens to turn it on")
  ok(not label("WHEELIES"), "with nothing else on it")
end)

test("one difficulty, harder upwards: easier levels help more and the needle is no livelier", function()
  local was
  for level = 1, 10 do
    fake.reset()
    local w = H.sim({config = H.with({wheelie_difficulty = level})})
    w.step(5)
    local s = state()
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

test("config.lua can still set the help and the liveliness itself, until the menu's slider is moved", function()
  local w = H.sim({config = H.with({balance_assist = 0})})
  w.step(5)
  local s = state()
  eq(s.assist, 0, "as written")
  eq(s.difficulty, 1.0, "the other from the difficulty")
end)

test("the difficulty slider moved in the menu sets the help and the liveliness, and is kept", function()
  local w = H.sim()
  w.step(10)
  open(w, 5)
  tap(w, "LEFT") tap(w, "LEFT")
  local s = state()
  eq(s.level, 3)
  eq(s.assist, 45, "more help further down")
  eq(s.difficulty, 0.3)
  ok(label("   3 of 10: easy (higher is harder)"), "the line under the slider says what it is")
  ok(w.store():find('"wheelie_difficulty":3', 1, true), "kept")
end)

test("Balance wheelies switched off in the menu: the game's own wheelie, and its settings go from the page", function()
  local w = H.sim()
  w.step(10)
  open(w, 2)
  ok(label("You hold the balance. Off: the game's own wheelie"), "the row says what it is")
  tap(w, "RETURN")
  w.step(2)
  ok(state().guide, "the guide is on")
  ok(w.store():find('"wheelie_guide":true', 1, true), "kept")
  ok(not label("Difficulty") and not label("Wheelie start assist"), "no difficulty to set, no assists")
  ok(label("   The game's own wheelie, the dial as a guide"), "and a line says what the wheelie now is")
  fake.press("F11")
  w.step(3)
  w.rollTo(8)
  for _ = 1, 90 do w.step(1, 1, 0, 0, 1) end
  eq(w.st.turnPushes, 0, "and from then on the mod pushes nothing")
  -- and on again: the cursor is still on the row
  open(w, 2)
  tap(w, "RETURN")
  w.step(2)
  ok(not state().guide, "switched on again: the mod's wheelie")
  ok(w.store():find('"wheelie_guide":false', 1, true), "kept")
  ok(label("Difficulty") and label("Wheelie start assist"), "with its settings on the page again")
end)

test("Reset all settings puts every setting back and keeps the longest wheelies", function()
  local w = H.sim({store = '{"menu":{"wheelie_difficulty":9,"hop":false,"hud":false},"best":{"wheelie":140,' ..
    '"stoppie":9}}'})
  w.step(10)
  eq(state().level, 9, "as kept")
  -- (the hop is off: its height isn't on the page, and Reset is the eleventh row)
  open(w, 11)
  ok(not label("Hop height"), "the hop is off")
  tap(w, "RETURN")
  w.step(3)
  eq(state().level, 5, "the difficulty is back at 5")
  ok(label("Hop height"), "the hop is on again")
  ok(not w.store():find('"menu"', 1, true), "the menu's part of the store is gone")
  ok(w.store():find('"wheelie":140', 1, true), "the longest wheelie is still there")
  eq(state().best.wheelie, 140)
  ok(fake.noted("every setting is back at its default"), "and it says so")
end)

test("turned off in the menu, nothing stays kept from the game: not the menu's buttons, not the hop", function()
  local w = H.sim({config = H.with({pad_hop = '"rs"'})})
  w.step(10)
  ok(w.st.hide ~= 0, "riding, the mod's buttons are kept from the game")
  open(w)
  tap(w, "RETURN")  -- the top row: Vice Wheelie (everything)
  w.step(3)
  ok(fake.noted("Vice Wheelie OFF"), "it says so")
  fake.press("F11")  -- and the menu closed
  w.step(20)
  eq(w.st.hide, 0, "every button is the game's again")
end)

test("the menu is a window in the mod's own colour: sea green", function()
  fake.text_styles = {}  -- (the fake keeps the styles of every test before this one: ViceHook keeps a mod's own)
  local w = H.sim()
  w.step(10)
  open(w)
  local green, plum = false, false
  for _, d in ipairs(fake.draws) do
    for _, c in ipairs({d.color, d.c, d.a, d.b}) do
      if c == 0x062420EC or c == 0x0C4F45FF then green = true end
      if c == 0x1C0B26EC or c == 0x4A1640FF then plum = true end
    end
  end
  ok(green, "the window and its title bar are sea green")
  ok(not plum, "and no other mod's colour")
  -- the lettering: the rows in Impact (font 1), the title outlined
  local row, title
  for _, d in ipairs(fake.draws) do
    if d.kind == "text" and d.text == "Vice Wheelie (everything)" then row = d end
    if d.kind == "text_styled" and d.text == "VICE WHEELIE" then title = d end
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

test("the foot of the menu says what the row under the cursor does", function()
  local w = H.sim()
  w.step(10)
  open(w)
  ok(label("The whole mod, on or off"), "the top switch: " .. tostring(says("whole mod")))
  local want = {"You hold the balance. Off: the game's own wheelie",
    "Full throttle + stick back lifts the front wheel", "Hard brake + stick forward lifts the back wheel",
    "Higher: less help and a livelier needle", "Off: the front only drops, the bike never flips",
    "Flick the left stick from bottom to top", "How high a full hop goes, in metres",
    "Hold the throttle: left stick up, then down", "The round dial beside the bike in a wheelie",
    "Its metres and your best, as a wheelie ends", "Every setting back to the config file's value", "Closes the menu"}
  local last, close
  for i, line in ipairs(want) do
    tap(w, "DOWN")
    ok(label(line), "row " .. (i + 1) .. ": " .. line)
    ok(#line <= 49, "short enough for the window's width: " .. line)
    for j, other in ipairs(want) do
      if j ~= i then ok(not label(other), "and only that one: " .. other) end
    end
  end
  -- the line is the page's last, straight under Close, in the menu's own pale green: a description, not a row
  for _, d in ipairs(fake.draws) do
    if d.kind == "text" and d.text == "Closes the menu" then last = d end
    if d.kind == "text" and d.text == "Close (F11)" then close = d end
  end
  ok(last and close and last.y > close.y, "under Close")
  eq(last.color, 0xC2ECDFFF, "pale green")
  for _, d in ipairs(fake.draws) do
    if d.kind == "text" then ok(d.y <= last.y, "and nothing of the page under it: " .. tostring(d.text)) end
  end
  onScreen()
  -- the mod switched off: the two rows that are left say what they do too
  fake.reset()
  w = H.sim({store = '{"menu":{"mod_on":false}}'})
  w.step(10)
  open(w)
  ok(label("The whole mod, on or off"), "off: the top switch")
  tap(w, "DOWN")
  ok(label("Closes the menu"), "and Close")
end)

test("the ride recorder is not in the menu: a store that has it switched on there records nothing", function()
  -- (the menu had "Record rides (for tuning)" until it was taken out: such a store.json is still about)
  local w = H.sim({store = '{"menu":{"record":true,"wheelie_difficulty":7}}'})
  w.step(30)
  w.rollTo(8)
  for _ = 1, 50 do w.step(1, 1, 0, 0, 1) end
  w.step(200, 0.6, 0, 0, 1)
  local guard = 0
  while state().wheelie and guard < 300 do w.step(1, 0, 0, 0, -1) guard = guard + 1 end
  w.step(400, 0.3)
  eq(fake.files["bikelog-akuma.csv"], nil, "no recording")
  eq(state().level, 7, "the rest of the store is taken")
  open(w)
  ok(not says("Record"), "and the menu has no such row")
end)

test("switched off in the menu, the mod says so once when a bike is next got on", function()
  local w = H.sim({store = '{"menu":{"mod_on":false}}'})
  w.step(200)
  ok(not fake.noted("is switched off"), "on the bike as it loads: nothing is said")
  fake.enter(nil)
  w.step(200)
  ok(not fake.noted("is switched off"), "nor on foot")
  fake.enter(w.bike)
  w.step(200)
  ok(fake.noted("Vice Wheelie is switched off: F11 opens its menu"), "on a bike again: " .. tostring(fake.last_note()))
  local notes = #fake.notes
  fake.enter(nil)
  w.step(200)
  fake.enter(w.bike)
  w.step(200)
  eq(#fake.notes, notes, "and only once in a run")
  eq(w.st.engineCalls, 0, "switched off, the mod asks nothing of the engine")
  eq(w.st.turnPushes, 0, "and pushes nothing")
end)

test("switched off in the menu while on the bike: no second note, the menu has just said so", function()
  local w = H.sim()
  w.step(10)
  open(w)
  tap(w, "RETURN")
  fake.press("F11")
  w.step(300)
  ok(fake.noted("Vice Wheelie OFF"), "it says OFF as it is switched")
  ok(not fake.noted("is switched off"), "and nothing more while he stays on the bike")
end)

test("in a car with the mod switched off nothing is said", function()
  local w = H.sim({name = "elegy", gameSaysBike = false, doors = 2, store = '{"menu":{"mod_on":false}}'})
  fake.enter(nil)
  w.step(200)
  fake.enter(w.bike)
  w.step(300)
  ok(not fake.noted("is switched off"), "a car is none of the mod's business")
end)

-- The game's own screens: over the pause menu and the map (the game's clock stands still) and over a screen faded to
-- black, nothing of the mod's is on the screen: not its menu, not the dial, the hop's bar, the kick's display or a
-- wheelie's result.
local H = dofile("tests/support/bikesim.lua")
H.onR3()

local function state() return fake.mod_vh.exports.state() end
local function label(s)
  for _, d in ipairs(fake.draws) do
    if (d.kind == "text" or d.kind == "text_styled") and d.text == s then return true end
  end
  return false
end
-- the last word the mod sent its plugin about which buttons to keep from the game
local function lastState()
  local last
  for _, e in ipairs(fake.emitted) do if e.name == "vicewheelie:state" then last = e.json end end
  return last
end
-- the game paused for so many frames: its clock stands still while the frames go on
local function paused(frames)
  local t = fake.game_time
  for _ = 1, frames do
    fake.game_time = t
    fake.frame(1)
  end
end
-- the screen faded to black, or back again (the mod asks the game a few times a second)
local function fade(w, on)
  fake.natives["CAM::IS_SCREEN_FADED_OUT"] = function() return on end
  w.step(12, w.throttle or 0)
end
-- the dice for how many kicks a bike takes
local random = math.random
local function getOn(roll)
  math.random = function() return roll or 0 end  -- luacheck: ignore 122
  local w = H.sim()
  fake.enter(nil)
  w.step(3)
  w.press("y", 3)
  fake.enter(w.bike)
  w.step(3)
  math.random = random  -- luacheck: ignore 122
  return w
end
local function upIntoWheelie(w)
  if w.speed() < 8 then w.rollTo(8) end
  local guard = 0
  while not (state().wheelie and state().needle) and guard < 150 do w.step(1, 1, 0, 0, 1) guard = guard + 1 end
  return state().wheelie == "wheelie"
end

test("the game paused: the open menu leaves the screen, gives the pad back, and stays shut afterwards", function()
  local w = H.sim()
  w.step(10)
  fake.press("F11")
  w.step(3)
  ok(label("WHEELIES"), "the menu is open")
  ok(w.st.hide & 1 ~= 0, "and its buttons are kept from the game")
  paused(30)
  eq(#fake.draws, 0, "paused: nothing of the mod's is on the screen")
  eq(lastState(), '{"hide":0}', "and the plugin is told to keep no button from the game's own menu")
  -- back in the game it is still shut: it was closed, not hidden
  w.step(30)
  ok(not label("WHEELIES") and not label("Vice Wheelie (everything)"), "running again: the menu stays shut")
  fake.press("F11")
  w.step(3)
  ok(label("WHEELIES"), "until its key opens it again")
end)

test("over the pause menu or the map the menu doesn't open: not with its key, not with the pad", function()
  local w = H.sim()
  w.step(10)
  paused(20)
  fake.press("F11")
  paused(5)
  eq(#fake.draws, 0, "its key opens nothing")
  w.hold("rb", true) w.hold("down", true)
  paused(60)
  w.hold("rb", false) w.hold("down", false)
  eq(#fake.draws, 0, "nor do R1 + D-pad down")
  w.step(30)
  ok(not label("WHEELIES"), "and it isn't open when the game runs again either")
  fake.press("F11")
  w.step(3)
  ok(label("WHEELIES"), "the key works again")
end)

test("what the menu changed before a pause shut it is kept", function()
  local w = H.sim()
  w.step(10)
  fake.press("F11")
  w.step(3)
  -- the seventh row that can be stood on is the hop's switch
  for _ = 2, 7 do fake.key("DOWN", true) w.step(1) fake.key("DOWN", false) w.step(1) end
  fake.key("RETURN", true) w.step(1) fake.key("RETURN", false) w.step(1)
  paused(30)
  ok(w.store():find('"hop":false', 1, true), "kept in store.json: " .. w.store())
  w.step(10)
  w.press("rs", 20, 0.5)
  w.step(30, 0.5)
  eq(w.st.hops, 0, "and in force")
end)

test("the game paused in a wheelie: the dial is off the screen, and back when it runs on", function()
  local w = H.sim()
  w.step(30)
  ok(upIntoWheelie(w), "a wheelie")
  w.step(2, 0.6)
  ok(#fake.draws > 0, "its dial is drawn")
  paused(30)
  eq(#fake.draws, 0, "paused: nothing")
  w.step(2, 0.6)
  ok(state().wheelie == "wheelie" and #fake.draws > 0, "running again: the wheelie and its dial go on")
end)

test("the screen faded to black: no dial, and it is back when the picture is", function()
  local w = H.sim()
  w.step(30)
  ok(upIntoWheelie(w), "a wheelie")
  w.step(2, 0.6)
  ok(#fake.draws > 0, "its dial is drawn")
  w.throttle = 0.6
  fade(w, true)
  eq(#fake.draws, 0, "faded: nothing is drawn")
  fade(w, false)
  if state().wheelie then ok(#fake.draws > 0, "the picture back: the dial too") end
end)

test("the screen faded to black: no kick's display and no hop bar", function()
  local w = getOn()
  w.throttle = 1
  w.step(30, 1)
  ok(label("KICK"), "the kick's display is up")
  fade(w, true)
  eq(#fake.draws, 0, "faded: nothing is drawn")
  ok(state().kick and not w.st.engine, "the engine still waits for its kick")
  fade(w, false)
  ok(label("KICK"), "the picture back: the display too")
  -- the hop's bar, on a bike that runs
  fake.reset()
  w = H.sim()
  w.step(30, 0.3)
  w.hold("rs", true)
  w.step(10, 0.3)
  ok(#fake.draws > 0, "the hop's bar fills")
  w.throttle = 0.3
  fade(w, true)
  eq(#fake.draws, 0, "faded: nothing is drawn")
  w.hold("rs", false)
end)

test("a wheelie's result isn't drawn over a faded screen, and doesn't come back after it", function()
  local w = H.sim()
  w.step(30)
  ok(upIntoWheelie(w), "a wheelie")
  w.step(60, 0.6)
  local guard = 0
  while state().wheelie and guard < 400 do w.step(1, 0.2, 0, 0, -1) guard = guard + 1 end
  eq(state().wheelie, nil, "put down")
  w.step(2, 0.2)
  ok(state().shown and #fake.draws > 0, "its length is shown")
  w.throttle = 0.2
  fade(w, true)
  eq(#fake.draws, 0, "faded: nothing is drawn")
  fade(w, false)
  eq(state().shown, nil, "and after the fade it is gone")
  eq(#fake.draws, 0, "nothing on the screen")
  ok(state().best.wheelie > 0, "the longest is kept all the same")
end)

test("thrown off and faded out (wasted): the line that says the wheelie was lost goes with the picture", function()
  local w = H.sim()
  w.step(30)
  ok(upIntoWheelie(w), "a wheelie")
  w.step(30, 0.6)
  -- off the bike with its result still on the screen
  local guard = 0
  while state().wheelie and guard < 400 do w.step(1, 0.2, 0, 0, -1) guard = guard + 1 end
  w.step(2, 0.2)
  ok(state().shown, "its length is shown")
  fake.enter(nil)
  w.step(3)
  ok(state().shown and #fake.draws > 0, "on foot it still is")
  fade(w, true)
  eq(#fake.draws, 0, "faded: nothing is drawn, on foot too")
  eq(state().shown, nil)
end)

test("with the mod switched off the game isn't asked about fades", function()
  local w = H.sim({store = '{"menu":{"mod_on":false}}'})
  local asked = 0
  fake.natives["CAM::IS_SCREEN_FADED_OUT"] = function() asked = asked + 1 return false end
  w.step(200, 0.5)
  eq(asked, 0, "switched off, the mod does nothing")
end)

test("a game without the fade native is no trouble: said once in the log, and everything is drawn", function()
  local w = H.sim()
  fake.natives["CAM::IS_SCREEN_FADED_OUT"] = function() error("no such native") end
  w.step(120)
  ok(upIntoWheelie(w), "a wheelie")
  w.step(2, 0.6)
  ok(#fake.draws > 0, "its dial is drawn")
  local lines = 0
  for _, l in ipairs(fake.logs) do if tostring(l):find("IS_SCREEN_FADED_OUT", 1, true) then lines = lines + 1 end end
  eq(lines, 2, "it failed, and isn't used again")
  ok(not w.logged("stopped after an error"), "the mod runs on")
end)

-- The mod stands alone: what it says on ViceHook's event bus, its plugin, and the mod it grew out of beside it.
local H = dofile("tests/support/bikesim.lua")
H.onR3()
local function state() return fake.mod_vh.exports.state() end

local function upIntoWheelie(w)
  if w.speed() < 8 then w.rollTo(8) end
  local guard = 0
  while not (state().wheelie and state().needle) and guard < 150 do w.step(1, 1, 0, 0, 1) guard = guard + 1 end
  return state().wheelie == "wheelie"
end
local function emitted(name)
  local n, last = 0, nil
  for _, e in ipairs(fake.emitted) do if e.name == name then n, last = n + 1, e.json end end
  return n, last
end

test("it sends its own events and a menu's, and hears its plugin, Vice Bike and other menus", function()
  local w = H.sim()
  w.step(30)
  ok(upIntoWheelie(w), "a wheelie")
  w.step(120, 0.6)
  w.press("rs", 20, 0.5)
  w.step(120, 0.5)
  fake.press("F11")
  w.step(30)
  fake.press("F11")
  w.step(30)
  ok(#fake.emitted > 10, "it does talk: " .. #fake.emitted)
  for _, e in ipairs(fake.emitted) do
    ok(e.name == "vicewheelie:state" or e.name == "vicewheelie:hello" or
      e.name == "vicewheelie:shown" or
      ((e.name == "menu_opened" or e.name == "menu_closed") and
        e.json == '{"by":"vice-wheelie"}'), "its own event: " .. e.name)
  end
  local heard = {}
  for _, s in ipairs(fake.eventSubs) do heard[#heard + 1] = s.name end
  table.sort(heard)
  eq(table.concat(heard, " "), "menu_closed menu_opened mod_loaded vicebike:alive " ..
    "vicewheelie:hold vicewheelie:plugin", "what it listens for")
  ok(next(fake.imports) == nil, "and it uses nothing of another mod's")
end)

test("what ships says nothing of another mod's gears or of Vice Shift", function()
  local function read(path)
    local f = assert(io.open(path, "rb"))
    local text = f:read("a")
    f:close()
    return text:lower()
  end
  for _, path in ipairs({"mod/main.lua", "mod/config.lua", "mod/manifest.ini", "mod/README.md", "NOTICE.md", "LICENSE",
    "plugin/ViceWheelie.cpp", "plugin/ViceWheelie.rc", "plugin/version.h"}) do
    local text = read(path)
    for _, word in ipairs({"vice shift", "viceshift", "vice-shift"}) do
      ok(not text:find(word, 1, true), path .. " names " .. word)
    end
  end
  for _, path in ipairs({"mod/main.lua", "mod/config.lua"}) do
    local text = read(path)
    for _, word in ipairs({"backflip", "combo", "slowmo", "air_control", "landing_assist", "record rides"}) do
      ok(not text:find(word, 1, true), path .. " still has " .. word)
    end
  end
end)

test("the buttons it keeps from the game are told to the plugin a few times a second and on every change", function()
  local w = H.sim()
  w.step(30)
  local before = emitted("vicewheelie:state")
  w.step(60)  -- a second
  local n, last = emitted("vicewheelie:state")
  ok(n - before >= 4 and n - before <= 7, "four to seven in a second: " .. (n - before))
  eq(last, '{"hide":256}', "R3, the hop: SDL button 8")
  -- the menu open: its buttons too, at once
  fake.press("F11")
  w.step(2)
  local _, open = emitted("vicewheelie:state")
  local bits = tonumber(open:match('"hide":(%d+)'))
  eq(bits, 256 | 1 | 2 | 4 | 8 | (1 << 11) | (1 << 12) | (1 << 13) | (1 << 14),
    "the D-pad and the face buttons with it")
  fake.press("F11")
  w.step(2)
  local _, shut = emitted("vicewheelie:state")
  eq(shut, '{"hide":256}', "and back when it shuts")
  -- the hop off: nothing of the mod's to keep
  fake.reset()
  w = H.sim({config = H.with({hop = false})})
  w.step(60)
  local _, none = emitted("vicewheelie:state")
  eq(none, '{"hide":0}', "the hop off: nothing kept")
end)

test("paused, the mod stops telling the plugin, so the buttons are the game's again", function()
  local w = H.sim()
  w.step(60)
  local n = emitted("vicewheelie:state")
  -- the game's own clock stands still: paused
  local t = fake.game_time
  for _ = 1, 120 do
    fake.pad_state = fake.pad_state or {}
    fake.game_time = t
    fake.frame(1)
  end
  local after = emitted("vicewheelie:state")
  ok(after - n <= 2, "no more than a last word: " .. (after - n))
end)

test("without the plugin everything still works, and the log says once what is missing", function()
  local w = H.sim({plugin = false})
  w.step(30)
  ok(upIntoWheelie(w), "the wheelie works")
  w.step(120, 0.6, 0, 0, 0)
  local guard = 0
  while state().wheelie and guard < 300 do w.step(1, 0.2, 0, 0, -1) guard = guard + 1 end
  w.step(60, 0.3)
  w.press("rs", 20, 0.5)
  w.step(60, 0.5)
  ok(w.st.hops > 0, "and the hop")
  eq(emitted("vicewheelie:state"), 0, "nothing is told to a plugin that isn't there")
  w.step(1900, 0.3)  -- half a minute of asking
  local said = 0
  for _, l in ipairs(fake.logs) do
    if tostring(l):find("ViceWheelie.asi didn't answer", 1, true) then said = said + 1 end
  end
  eq(said, 1, "said once")
  local hellos = emitted("vicewheelie:hello")
  ok(hellos >= 15 and hellos <= 17, "it asked for half a minute, then stopped: " .. hellos)
  w.step(600, 0.3)
  eq(emitted("vicewheelie:hello"), hellos, "and asks no more")
end)

test("a plugin that isn't keeping the buttons (yet), or an older one, is said: in the menu and in the log", function()
  -- the plugin gets into the pad's line a few seconds after it loads: until then it is there, and no more is said
  local w = H.sim({pluginJson = '{"version":1,"build":"1.0.0","hooked":false}'})
  w.step(30)
  ok(w.logged("ViceWheelie.asi 1.0.0 is there"), "it is there")
  ok(not w.logged("keeps the mod's buttons"), "nothing is said of buttons it doesn't keep")
  ok(not w.logged("isn't keeping"), "nor that it has stopped: it hasn't begun")
  fake.press("F11")
  w.step(3)
  ok(w.has("ViceWheelie.asi isn't keeping the hop button"), "and the menu says so")
  fake.press("F11")
  w.step(3)
  -- then it is in the line, and says so
  fake.event("vicewheelie:plugin", '{"version":1,"build":"1.0.0","hooked":true}')
  w.step(3)
  ok(w.logged("ViceWheelie.asi keeps the mod's buttons from the game"), "said when it does")
  fake.press("F11")
  w.step(3)
  ok(not w.has("ViceWheelie.asi isn't keeping the hop button"), "and the menu's line is gone")
  fake.press("F11")
  w.step(3)
  -- and out of it again (another plugin's doing): said too, but never as a stream of lines
  for _ = 1, 20 do
    fake.event("vicewheelie:plugin", '{"version":1,"build":"1.0.0","hooked":false}')
    w.step(2)
    fake.event("vicewheelie:plugin", '{"version":1,"build":"1.0.0","hooked":true}')
    w.step(2)
  end
  local said = 0
  for _, l in ipairs(fake.logs) do
    local line = tostring(l)
    if line:find("ViceWheelie.asi keeps", 1, true) or line:find("ViceWheelie.asi isn't keeping", 1, true) then
      said = said + 1
    end
  end
  ok(said >= 2 and said <= 6, "a handful of lines at most: " .. said)
  fake.reset()
  w = H.sim({pluginJson = '{"version":0,"build":"0.9.0","hooked":true}'})
  w.step(30)
  ok(w.logged("ViceWheelie.asi is older than this mod knows"), "an older plugin")
end)

-- Vice Bike, the mod this one grew out of, pushes the same bike: while it is switched on this mod leaves the bike
-- to it, and says that it should be taken out.
local function viceBike(w, frames, on, throttle, brake, lx, ly)
  for i = 1, frames do
    if i % 30 == 1 then
      fake.event("vicebike:alive", '{"version":"0.13.0","on":' .. tostring(on) .. ',"has":' .. tostring(on) .. '}')
    end
    w.step(1, throttle, brake, lx, ly)
  end
end

test("Vice Bike switched on beside it: this mod leaves the bike alone, and says once to take Vice Bike out", function()
  local w = H.sim()
  w.step(30)
  viceBike(w, 60, true)
  ok(state().waiting, "it waits")
  eq(w.st.hide, 0, "nothing kept from the game")
  w.rollTo(8)
  local pushes = w.st.turnPushes
  viceBike(w, 180, true, 1, 0, 0, 1)
  eq(state().wheelie, nil, "no wheelie of its own")
  eq(w.st.turnPushes, pushes, "not one push")
  w.hold("rs", true)
  viceBike(w, 30, true, 0.5)
  w.hold("rs", false)
  viceBike(w, 30, true, 0.5)
  eq(w.st.hops, 0, "and no hop")
  local notes = 0
  for _, n in ipairs(fake.notes) do
    if tostring(n):find("Vice Bike is installed too", 1, true) then notes = notes + 1 end
  end
  eq(notes, 1, "said once on the screen")
  ok(w.logged("take Vice Bike out"), "and in the log, with what to remove")
  fake.press("F11")
  viceBike(w, 4, true)
  ok(w.has("Vice Bike is on too: this mod waits"), "the menu says why nothing happens")
end)

test("Vice Bike taken out, or switched off: this mod rides again within a few seconds", function()
  local w = H.sim()
  w.step(30)
  viceBike(w, 120, true)
  ok(state().waiting, "it waits")
  w.step(200)  -- nothing heard of Vice Bike for three seconds and a bit
  ok(not state().waiting, "back")
  ok(upIntoWheelie(w), "and the wheelie is its own again")
  -- installed but switched off in its own menu: this mod rides, and still says to take it out
  fake.reset()
  w = H.sim()
  w.step(30)
  viceBike(w, 120, false)
  ok(not state().waiting, "Vice Bike off: no waiting")
  w.rollTo(8)
  local guard = 0
  while not (state().wheelie and state().needle) and guard < 150 do
    viceBike(w, 1, false, 1, 0, 0, 1)
    guard = guard + 1
  end
  eq(state().wheelie, "wheelie", "the wheelie works")
  ok(fake.noted("Vice Bike is installed too"), "and it has said so")
end)

test("a wheelie that is up when Vice Bike comes on is let go at once", function()
  local w = H.sim()
  w.step(30)
  ok(upIntoWheelie(w), "up")
  local pushes
  for i = 1, 90 do
    if i % 30 == 1 then fake.event("vicebike:alive", '{"version":"0.13.0","on":true,"has":true}') end
    w.step(1, 0.6, 0, 0, 0)
    if i == 3 then pushes = w.st.turnPushes end
  end
  eq(state().wheelie, nil, "this mod's wheelie is over")
  eq(w.st.turnPushes, pushes, "and it pushes no more")
end)

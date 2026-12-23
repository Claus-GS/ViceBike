-- The kickstart: a motorbike or a quad the rider gets on has its engine off until it is kicked over, the left stick
-- taken from its top to its bottom in one quick stroke.
local H = dofile("tests/support/bikesim.lua")

local function state() return fake.mod_vh.exports.state() end

-- the dice the mod rolls for how many kicks a bike takes: the tests say how they fall
local random = math.random
local function dice(v) math.random = function() return v end end  -- luacheck: ignore 122
local function fair() math.random = random end  -- luacheck: ignore 122

-- A bike the rider walks up to and gets on (a sim starts with the rider already on it): off it, Triangle on the
-- controller, and on it.
local function getOn(opts, roll)
  dice(roll or 0)
  local w = H.sim(opts)
  fake.enter(nil)
  w.step(3)
  w.press("y", 3)
  fake.enter(w.bike)
  w.step(3)
  fair()
  return w
end

-- the left stick at its top, then down to its bottom over FRAMES frames, on the throttle
local function stroke(w, frames, throttle)
  throttle = throttle or 0.6
  fake.pad_state.ly = 1
  w.step(4, throttle)
  for i = 1, frames do
    fake.pad_state.ly = 1 - 2 * i / frames
    w.step(1, throttle)
  end
  w.step(2, throttle)
end

-- the arrow on the dial: "up", "down", or nil for none; and the colour of the L3 in its middle
local function arrow(w)
  local way
  for _, d in ipairs(fake.draws) do
    if d.kind == "poly" then way = d.points[6] < d.points[2] and "up" or "down" end
  end
  local t = w.text(function(d) return d.text == "L3" end)
  local color = t and (t.color or type(t.style) == "number" and fake.text_styles[t.style + 1].color)
  return way, color
end
local WHITE, GREEN, RED = 0xFFFFFFFF, 0x6CF08AFF, 0xFF3B30FF
local function words(w)
  return w.text(function(d) return type(d.text) == "string" and d.text:find("%a%a%a") end)
end

test("a bike the mod loads on is running: only one the rider gets on needs a kick", function()
  local w = H.sim()
  w.step(30, 1)
  eq(state().kick, nil, "no kickstart on the bike he is riding")
  ok(w.speed() > 2, "and it drives: " .. w.speed())
  ok(w.st.engine, "the engine was left alone")
  eq(w.st.engineCalls, 0, "not once asked for")
end)

test("getting on, the engine is off whatever is pressed; the throttle brings up the dial", function()
  local w = getOn()
  ok(state().kick, "a kickstart is waiting")
  ok(not w.st.engine, "the engine is off")
  ok(not state().kick.shown and not w.has("L3"), "no dial until the throttle is touched")
  w.step(90, 1)
  ok(w.speed() < 0.5, "full throttle and the bike stands: " .. w.speed())
  ok(not w.st.engine, "still off")
  ok(state().kick.shown and w.has("L3"), "the dial is up")
  local way, color = arrow(w)
  ok(way == "up" and color == WHITE, "the stick with an arrow up: " .. tostring(way))
  ok(not words(w), "and no words")
  fake.pad_state.ly = 1
  w.step(3, 1)
  eq(arrow(w), "down", "with the stick at the top the arrow points down")
  fake.pad_state.ly = 0
end)

test("until it is kicked over there is no wheelie and no hop, and nothing is kept from the game", function()
  local w = getOn()
  w.step(10, 1)
  for _ = 1, 60 do w.step(1, 1, 0, 0, 1) end  -- full throttle, the stick pulled back
  eq(state().wheelie, nil, "no wheelie")
  eq(w.st.turnPushes, 0, "nothing pushed")
  w.press("rs", 20, 0.5)
  w.step(20, 0.5)
  eq(w.st.hops, 0, "no hop")
  eq(w.st.hide, 0, "and no button kept from the game")
end)

test("one quick stroke of the left stick, top to bottom, is a kick: the engine starts", function()
  local w = getOn(nil, 0)
  eq(state().kick.need, 1)
  w.step(5, 0.6)
  stroke(w, 4)
  ok(w.st.engine, "kicked over: the engine runs")
  eq(w.st.dips, 1, "and the bike dipped under the kick")
  local way, color = arrow(w)
  ok(way == nil and color == GREEN and not words(w), "the dial is green, no arrow")
  w.step(60, 1)
  ok(not w.has("L3"), "the dial is gone within a second")
  w.step(60, 1)
  eq(state().kick, nil, "and the kickstart is over")
  ok(w.speed() > 3, "it drives: " .. w.speed())
  ok(w.st.hide ~= 0, "the hop button is the mod's again")
  -- the dice the other way: three kicks
  fake.reset()
  w = getOn(nil, 0.99)
  eq(state().kick.need, 3)
  w.step(5, 0.6)
  stroke(w, 4)
  ok(not w.st.engine, "one kick isn't enough this time")
  eq(state().kick.done, 1)
  ok(arrow(w) == "up" and not words(w), "the arrow asks for another")
  stroke(w, 4)
  ok(not w.st.engine, "nor two")
  stroke(w, 4)
  ok(w.st.engine, "the third starts it")
end)

test("a slow push of the stick is no kick, and nothing counts before the throttle has the dial up", function()
  local w = getOn(nil, 0)
  stroke(w, 4, 0)
  ok(not w.st.engine and state().kick.done == 0, "no dial, no kick")
  fake.pad_state.ly = 0
  w.step(5, 0.6)
  stroke(w, 40)
  ok(not w.st.engine, "a slow stroke doesn't start it")
  eq(state().kick.done, 0)
  ok(select(2, arrow(w)) == RED and not words(w), "the dial is red: too slow")
  stroke(w, 5)
  ok(w.st.engine, "a quick one does")
end)

test("the kick goes from the top to the bottom: the stick thrown up from the bottom is no kick", function()
  local w = getOn(nil, 0)
  w.step(5, 0.6)
  fake.pad_state.ly = -1
  w.step(4, 0.6)
  fake.pad_state.ly = 1
  w.step(3, 0.6)
  ok(not w.st.engine, "up is no kick")
  eq(state().kick.done, 0)
  eq(arrow(w), "down", "the arrow now points down")
  fake.pad_state.ly = -1
  w.step(3, 0.6)
  ok(w.st.engine, "and down from there is")
end)

test("invert_stick turns the lever round with the rest of the stick", function()
  local w = getOn({config = H.with({invert_stick = true})}, 0)
  w.step(5, 0.6)
  fake.pad_state.ly = -1
  w.step(4, 0.6)
  fake.pad_state.ly = 1
  w.step(3, 0.6)
  ok(w.st.engine, "started")
end)

test("three kicks on an unlucky new bike, and it starts on the third", function()
  local w = getOn(nil, 0.99)
  eq(state().kick.need, 3)
  w.step(5, 0.6)
  for i = 1, 2 do
    stroke(w, 4)
    ok(not w.st.engine, "not on kick " .. i)
  end
  stroke(w, 4)
  ok(w.st.engine, "on the third")
end)

test("a quad is kicked over too; bicycles have no engine to kick", function()
  local w = getOn({kind = "quad"}, 0)
  ok(state().kick and not w.st.engine, "a quad waits for its kick")
  w.step(5, 0.6)
  stroke(w, 4)
  ok(w.st.engine, "and starts")
  fake.reset()
  w = getOn({kind = "bicycle"})
  eq(state().kick, nil)
  eq(w.st.engineCalls, 0, "nothing asked of a bicycle")
end)

test("kickstart = false leaves the game's own start", function()
  local w = getOn({config = H.with({kickstart = false})})
  eq(state().kick, nil)
  ok(w.st.engine, "the engine is the game's")
  eq(w.st.engineCalls, 0, "never asked for")
  w.step(60, 1)
  ok(w.speed() > 3)
end)

test("turning the mod off on a bike that wasn't started leaves no engine held: it runs", function()
  local w = getOn()
  ok(not w.st.engine)
  fake.press("F11")
  w.step(3)
  fake.key("RETURN", true) w.step(1) fake.key("RETURN", false) w.step(1)  -- the top row: Vice Wheelie (everything)
  fake.press("F11")
  w.step(10)
  ok(w.st.engine, "the mod off: the engine runs, the game as it comes")
  eq(state().kick, nil)
  local calls = w.st.engineCalls
  w.step(60, 1)
  eq(w.st.engineCalls, calls, "and it is asked for no more")
  ok(w.speed() > 3, "it drives")
end)

test("getting off a bike that wasn't started leaves its engine off, and free to start by itself", function()
  local w = getOn()
  w.step(30, 1)
  ok(not w.st.engine)
  fake.enter(nil)
  w.step(5)
  ok(not w.st.engine, "it wasn't started, and isn't as he walks away")
  ok(w.st.engineAuto, "but the game may start it")
  local calls = w.st.engineCalls
  w.step(60)
  eq(w.st.engineCalls, calls, "nothing is held")
end)

test("the menu has the kickstart's switch: turned off while the engine waits, it starts; and it is kept", function()
  local w = getOn()
  ok(not w.st.engine)
  fake.press("F11")
  w.step(3)
  ok(w.has("Kickstart: engine off until kicked"), "the row is there")
  ok(w.has("Engine off: R2, then the left stick top to bottom"), "and the line under the top says why it stands")
  -- (rows that can be stood on: 1 the top switch, 2 the guide, 3 wheelies, 4 stoppies, 5 the difficulty,
  -- 6 the loop-out, 7 the hop, 8 its height, 9 the kickstart)
  for _ = 2, 9 do fake.key("DOWN", true) w.step(1) fake.key("DOWN", false) w.step(1) end
  ok(w.has("Hold R2 and flick the left stick top to bottom"), "the foot of the menu says how")
  fake.key("RETURN", true) w.step(1) fake.key("RETURN", false) w.step(1)
  w.step(3)
  ok(w.st.engine, "switched off: the engine runs")
  eq(state().kick, nil)
  ok(w.store():find('"kickstart":false', 1, true), "kept in store.json")
  fake.press("F11")
  w.step(3)
  -- and from then on a bike he gets on starts as the game starts it
  fake.enter(nil)
  w.step(5)
  w.press("y", 3)
  fake.enter(w.bike)
  w.step(5)
  eq(state().kick, nil, "no kick asked for")
  ok(w.st.engineAuto, "the engine is the game's")
end)

test("a game that takes the call and keeps the engine running: the kickstart gives up and says so", function()
  local w = getOn({engineStuck = true})
  ok(state().kick, "it waits for a kick")
  w.step(200, 1)
  eq(state().kick, nil, "the bike drove off on the throttle: given up")
  ok(w.logged("the engine didn't stay off"), "and the log says why")
  ok(w.speed() > 4)
end)

-- a started bike, ridden a little and brought to a stop
local function started()
  local w = getOn(nil, 0)
  w.step(5, 0.6)
  stroke(w, 4)
  ok(w.st.engine, "started")
  fake.pad_state.ly = 0
  w.step(120, 0.5)
  w.step(150, 0, 1)
  return w
end
local function offAndOn(w)
  fake.enter(nil)
  w.step(60)
  w.press("y", 3)
  fake.enter(w.bike)
  w.step(3)
end

test("every time he gets on there is a kick: once on a bike he has been on, up to three on a new one", function()
  -- however he got off: the exit button tapped, held, or thrown off (the game doesn't say if a bike was left running)
  for _, how in ipairs({"tap", "hold", "thrown"}) do
    local w = started()
    if how == "tap" then w.press("y", 3) w.press("y", 3) elseif how == "hold" then w.press("y", 40) end
    dice(0.99)
    offAndOn(w)
    fair()
    ok(state().kick, how .. ": a kick again")
    ok(not w.st.engine, how .. ": the engine is off")
    eq(state().kick.need, 1, how .. ": only once, been on it before")
    ok(w.logged("been on it before"), "the log says why")
    fake.reset()
  end
end)

test("a new bike takes one to three kicks, at random", function()
  for roll, want in pairs({[0] = 1, [0.5] = 2, [0.99] = 3}) do
    getOn(nil, roll)
    eq(state().kick.need, want, "dice " .. roll)
    fake.reset()
  end
  getOn(nil, 1)
  eq(state().kick.need, 3, "never more than three")
end)

test("a bike taken from its rider wants its kick too", function()
  dice(0)
  local w = H.sim()
  fake.enter(nil)
  w.step(3)
  w.press("y", 30)
  local seat = fake.natives["VEHICLE::GET_PED_IN_VEHICLE_SEAT"]
  local other = {}
  fake.natives["VEHICLE::GET_PED_IN_VEHICLE_SEAT"] = function() return other end
  fake.enter(w.bike)
  w.step(2)
  fake.natives["VEHICLE::GET_PED_IN_VEHICLE_SEAT"] = seat
  w.step(5)
  fair()
  ok(state().kick, "a kick")
end)

test("kicked over, the engine is kept running for a second and a half, then it is the game's", function()
  local w = getOn(nil, 0)
  w.step(5, 0.6)
  stroke(w, 4)
  ok(w.st.engine, "started")
  -- the game's own start, asked for by the throttle all the while, takes the engine down once more
  w.st.engine = false
  w.step(1, 0.6)
  ok(w.st.engine, "the mod has it running again at once")
  ok(w.st.engineAuto, "with the game free to start it")
  w.step(100, 0.6)  -- past the second and a half
  eq(state().kick, nil, "the kickstart is over")
  local calls = w.st.engineCalls
  w.step(120, 0.6)
  eq(w.st.engineCalls, calls, "and the engine is asked for no more")
  w.st.engine = false
  w.step(30, 0.6)
  ok(not w.st.engine, "what the game does with it from there is the game's")
end)

test("a rider on the keyboard, the controller untouched, has the game's own start; so has one with none", function()
  -- a controller is plugged in but nobody has touched it; the keys ride the bike
  dice(0)
  local w = H.sim()
  fake.enter(nil)
  w.step(1000)  -- a quarter of a minute and more with the controller untouched
  fake.natives["PAD::IS_CONTROL_PRESSED"] = function(_, control)
    return control == fake.mod_vh.joaat("INPUT_VEH_ACCELERATE")
  end
  fake.enter(w.bike)
  w.step(5)
  eq(state().kick, nil, "no kick asked for")
  ok(w.st.engine, "the engine runs")
  eq(w.st.engineCalls, 0, "and was never asked for")
  -- no controller at all
  fake.reset()
  w = H.sim()
  w.st.noPad = true
  fake.enter(nil)
  w.step(5)
  fake.enter(w.bike)
  w.step(5)
  fair()
  eq(state().kick, nil, "none with no controller")
  ok(w.st.engine)
end)

test("a bike that is rolling as he gets on is left running", function()
  dice(0)
  local w = H.sim()
  w.rollTo(10)
  fake.enter(nil)
  w.step(3, 1)
  w.press("y", 3, 1)
  fake.enter(w.bike)
  w.step(5, 1)
  fair()
  ok(w.speed() > 3, "rolling: " .. w.speed())
  eq(state().kick, nil, "no kickstart on a bike under way")
  ok(w.st.engine)
end)

test("the kickstart says in the log what it does, and never floods it", function()
  local w = getOn(nil, 0.5)
  ok(w.logged("kickstart: akuma takes 2 kicks (a new bike)"), "how many it takes")
  w.step(5, 0.6)
  stroke(w, 4)
  ok(w.logged("kickstart: kick 1 of 2"), "each kick")
  stroke(w, 4)
  ok(w.logged("kick 2 of 2") and w.logged(": started"), "and the start")
  for _ = 1, 60 do
    offAndOn(w)
    w.step(5, 0.6)
    stroke(w, 4)
  end
  local lines = 0
  for _, l in ipairs(fake.logs) do if tostring(l):find("kickstart:", 1, true) then lines = lines + 1 end end
  ok(lines <= 80, "no more than eighty lines in a run: " .. lines)
end)

test("the first time ever, a rider who sits on the throttle is told what the dial wants; never again", function()
  local w = getOn()
  w.step(100, 1)
  ok(not fake.noted("kick it over"), "not at once")
  w.step(100, 1)
  ok(fake.noted("the engine is off. Left stick up, then flick it down to kick it over (F11: menu)"),
    "told: " .. tostring(fake.last_note()))
  local notes = #fake.notes
  w.step(400, 1)
  eq(#fake.notes, notes, "once")
  ok(w.store():find('"hints":{"kick":true}', 1, true), "and kept: " .. w.store())
  -- the game started again, with that store
  local store = w.store()
  fake.reset()
  w = getOn({store = store})
  w.step(400, 1)
  ok(state().kick and not w.st.engine, "it waits for its kick")
  ok(not fake.noted("kick it over"), "and says nothing: he has been told")
  -- a rider who kicks it over at once is never told
  fake.reset()
  w = getOn(nil, 0)
  w.step(5, 0.6)
  stroke(w, 4)
  w.step(300, 1)
  ok(not fake.noted("kick it over"), "no need")
end)

test("a bike that is gone from under him ends the kickstart, and is no mark against it", function()
  local w = getOn()
  ok(state().kick, "waiting")
  w.bike.deleted = true
  w.step(5, 1)
  eq(state().kick, nil, "over")
  ok(not w.logged("no kickstart again") and not w.logged("none on this bike"), "and not given up on")
end)

test("the menu open while the engine waits: its buttons are kept from the game, the hop's is not", function()
  local w = getOn()
  w.step(10)
  eq(w.st.hide, 0, "waiting for its kick: nothing kept")
  fake.press("F11")
  w.step(3)
  eq(w.st.hide, 1 | 2 | 4 | 8 | (1 << 11) | (1 << 12) | (1 << 13) | (1 << 14), "the D-pad and the face buttons")
  fake.press("F11")
  w.step(3)
  eq(w.st.hide, 0, "and none again when it shuts")
end)

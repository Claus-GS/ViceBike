-- The kickstart: a bike the rider gets on has its engine off until it is kicked over with the left stick.
local H = dofile("tests/support/bikesim.lua")

local function state() return fake.mod_vh.exports.state() end

-- the dice the mod rolls for how many kicks a bike takes: the tests say how they fall
local random = math.random
local function dice(v) math.random = function() return v end end  -- luacheck: ignore 122
local function fair() math.random = random end  -- luacheck: ignore 122

-- a bike the rider walks up to and gets on (a sim starts with the rider already on it)
local function getOn(opts, roll)
  dice(roll or 0)
  local w = H.sim(opts)
  fake.enter(nil)
  w.step(3)
  fake.enter(w.bike)
  w.step(3)
  fair()
  return w
end

-- the left stick up, then down to the other end over FRAMES frames, on the throttle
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

test("a bike the mod loads on is running: only one the rider gets on needs a kick", function()
  local w = H.sim()
  w.step(30, 1)
  eq(state().kick, nil, "no kickstart on the bike he is riding")
  ok(w.speed() > 2, "and it drives: " .. w.speed())
  ok(w.st.engine, "the engine was left alone")
end)

test("getting on, the engine is off whatever is pressed; the throttle brings up the dial", function()
  local w = getOn()
  ok(state().kick, "a kickstart is waiting")
  ok(not w.st.engine, "the engine is off")
  ok(not state().kick.shown and not w.has("KICK"), "no dial until the throttle is touched")
  w.step(90, 1)
  ok(w.speed() < 0.5, "full throttle and the bike stands: " .. w.speed())
  ok(not w.st.engine, "still off")
  ok(state().kick.shown and w.has("KICK"), "the dial is up")
  ok(w.has("LEFT STICK UP, THEN DOWN"), "and says what to do")
  eq(state().wheelie, nil)
  eq(w.st.hide, 0, "nothing is kept from the game meanwhile")
end)

test("one quick stroke of the left stick is a kick; a bike in good shape starts on the first or the second", function()
  local w = getOn(nil, 0)
  eq(state().kick.need, 1)
  w.step(5, 0.6)
  stroke(w, 4)
  ok(w.st.engine, "kicked over: the engine runs")
  ok(w.has("STARTED"), "the dial says so")
  w.step(80, 1)
  eq(state().kick, nil, "and the dial is gone")
  ok(w.speed() > 3, "it drives: " .. w.speed())
  -- the dice the other way: two kicks
  fake.reset()
  w = getOn(nil, 0.99)
  eq(state().kick.need, 2)
  w.step(5, 0.6)
  stroke(w, 4)
  ok(not w.st.engine, "one kick isn't enough this time")
  eq(state().kick.done, 1)
  ok(w.has("AGAIN"), "the dial asks for another")
  stroke(w, 4)
  ok(w.st.engine, "the second starts it")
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
  ok(w.has("HARDER"), "the dial says to kick harder")
  stroke(w, 5)
  ok(w.st.engine, "a quick one does")
end)

test("the stick the other way up works too: the kick is from the end it was taken to first", function()
  local w = getOn(nil, 0)
  w.step(5, 0.6)
  fake.pad_state.ly = -1
  w.step(4, 0.6)
  fake.pad_state.ly = 1
  w.step(3, 0.6)
  ok(w.st.engine, "started")
end)

test("a bike in bad shape takes more kicks, one that was just running only one", function()
  local w = getOn({health = 200}, 0.99)
  eq(state().kick.need, 4, "a wreck, and the dice against it")
  w.step(5, 0.6)
  for i = 1, 3 do
    stroke(w, 4)
    ok(not w.st.engine, "not on kick " .. i)
  end
  stroke(w, 4)
  ok(w.st.engine, "on the fourth")
  w.step(80, 0.3)
  w.step(120, 0, 1)
  -- switched off (the exit button held) and on again: warm, one kick whatever the dice
  dice(0.99)
  w.press("y", 40)
  fake.enter(nil)
  w.step(5)
  fake.enter(w.bike)
  w.step(3)
  fair()
  ok(state().kick, "it needs kicking again")
  eq(state().kick.need, 1, "but only once: it was running a moment ago")
end)

test("bicycles have no engine to kick, and kickstart = false leaves the game's own start", function()
  getOn({kind = "bicycle"})
  eq(state().kick, nil)
  fake.reset()
  local w = getOn({config = H.with({kickstart = false})})
  eq(state().kick, nil)
  ok(w.st.engine, "the engine is the game's")
  w.step(60, 1)
  ok(w.speed() > 3)
end)

test("getting off a bike that wasn't started, or turning the mod off on it, leaves no engine held", function()
  local w = getOn()
  ok(not w.st.engine)
  fake.press("F11")
  w.step(3)
  fake.key("RETURN", true) w.step(1) fake.key("RETURN", false) w.step(1)  -- the top row: Vice Bike (everything)
  fake.press("F11")
  w.step(10)
  ok(w.st.engine, "the mod off: the engine runs, the game as it comes")
  eq(state().kick, nil)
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
  w.step(80, 0.5)
  w.step(150, 0, 1)
  return w
end
local function offAndOn(w)
  fake.enter(nil)
  w.step(60)
  fake.enter(w.bike)
  w.step(3)
end

test("a bike left running needs no kick: got off with the exit button tapped, or thrown off", function()
  -- the exit button twice: the game leaves the engine running
  local w = started()
  w.press("y", 3)
  w.press("y", 3)
  offAndOn(w)
  eq(state().kick, nil, "left running: no kickstart")
  ok(w.st.engine, "and the engine was left alone")
  ok(w.logged("was left running"), "the log says why")
  ok(w.logged("pressed 2 times"), "and what was pressed")
  w.step(60, 1)
  ok(w.speed() > 3, "it drives off")
  -- one tap: running too (0.6.1 took it for switched off, and asked for a kick on a bike still running)
  fake.reset()
  w = started()
  w.press("y", 6)
  offAndOn(w)
  eq(state().kick, nil, "one tap leaves it running")
  -- thrown off: no press at all
  fake.reset()
  w = started()
  offAndOn(w)
  eq(state().kick, nil, "thrown off, the engine still runs")
  -- the button held: switched off, and it wants a kick again
  fake.reset()
  w = started()
  w.press("y", 40)
  offAndOn(w)
  ok(state().kick, "switched off: a kick again")
  ok(not w.st.engine, "the engine is off")
  ok(w.logged("switched off"), "the log says so")
  -- and the same bike left running the next time is running
  w.step(5, 0.6)
  stroke(w, 4)
  ok(w.st.engine)
  w.step(150, 0, 1)
  w.press("y", 3)
  w.press("y", 3)
  offAndOn(w)
  eq(state().kick, nil)
end)

test("a bike left running stays so while another is ridden", function()
  local w = started()
  w.press("y", 3)
  w.press("y", 3)
  fake.enter(nil)
  w.step(80)
  -- another bike in between: kicked over, ridden, switched off with the button held
  local other = fake.vehicle(w.bike.model, {x = 9, y = 9, z = 0.6}, 0)
  local seat = fake.natives["VEHICLE::GET_PED_IN_VEHICLE_SEAT"]
  fake.natives["VEHICLE::GET_PED_IN_VEHICLE_SEAT"] = function(v, n)
    if v == other and n == -1 then return fake.player end
    return seat(v, n)
  end
  dice(0)
  fake.enter(other)
  w.step(5, 0.6)
  fair()
  ok(state().kick, "the other bike wants its kick")
  stroke(w, 4)
  ok(state().kick == nil or state().kick.started, "and gets it")
  w.step(80)
  w.press("y", 40)
  fake.enter(nil)
  w.step(80)
  fake.natives["VEHICLE::GET_PED_IN_VEHICLE_SEAT"] = seat
  fake.enter(w.bike)
  w.step(3)
  eq(state().kick, nil, "the first bike is still running")
  ok(w.logged("was left running"))
  ok(w.st.engine)
end)

test("a bike taken from its rider is running", function()
  dice(0)
  local w = H.sim()
  fake.enter(nil)
  w.step(3)
  local seat = fake.natives["VEHICLE::GET_PED_IN_VEHICLE_SEAT"]
  local other = {}
  fake.natives["VEHICLE::GET_PED_IN_VEHICLE_SEAT"] = function() return other end
  fake.enter(w.bike)
  w.step(2)
  fake.natives["VEHICLE::GET_PED_IN_VEHICLE_SEAT"] = seat
  w.step(5)
  fair()
  eq(state().kick, nil, "no kickstart on a bike that had a rider")
  ok(w.st.engine)
  ok(w.logged("taken from its rider"))
end)

test("this game's healths run from 0 to 1: a bike at 1.0 is in good shape, one at 0.2 a wreck", function()
  getOn({health = 1.0}, 0.99)
  eq(state().kick.need, 2)
  fake.reset()
  getOn({health = 0.2}, 0.99)
  eq(state().kick.need, 4)
end)

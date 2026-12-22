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
  return w.text(function(d) return type(d.text) == "string" and d.text:find("%a%a") end)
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
  eq(arrow(w), "down", "with the stick up the arrow points down")
  fake.pad_state.ly = 0
  eq(state().wheelie, nil)
  eq(w.st.hide, 0, "nothing is kept from the game meanwhile")
end)

test("one quick stroke of the left stick is a kick; a bike in good shape starts on the first or the second", function()
  local w = getOn(nil, 0)
  eq(state().kick.need, 1)
  w.step(5, 0.6)
  stroke(w, 4)
  ok(w.st.engine, "kicked over: the engine runs")
  local way, color = arrow(w)
  ok(way == nil and color == GREEN and not words(w), "the dial is green, no arrow")
  w.step(80, 1)
  eq(state().kick, nil, "and the dial is gone")
  ok(w.speed() > 3, "it drives: " .. w.speed())
  -- the dice the other way: two kicks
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

test("the stick the other way up works too: the kick is from the end it was taken to first", function()
  local w = getOn(nil, 0)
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

test("every time he gets on there is a kick: once on a bike he has been on, up to three on a new one", function()
  -- however he got off: the exit button tapped, held, or thrown off ("it doesn't know if the bike is on or off")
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
  getOn({health = 0.1}, 0.99)
  eq(state().kick.need, 3, "never more than three, wreck or not")
end)

test("a bike taken from its rider wants its kick too", function()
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
  ok(state().kick, "a kick")
end)

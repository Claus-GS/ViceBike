-- The guide: the game's own wheelie, with the dial showing the bike's real angle and where it is at its best.
local H = dofile("tests/support/bikesim.lua")

local function state() return fake.mod_vh.exports.state() end

-- the game's own wheelie in the stand-in: the bike's nose taken up to ANGLE degrees at the speed and kept there
-- for so many frames, as the game keeps it on the throttle with the stick back (the stand-in's own pitching
-- isn't the game's: only what the mod does with the angle is under test)
local function gameWheelie(w, speed, angle, frames)
  if w.speed() < speed then w.rollTo(speed) end
  for i = 1, frames do
    w.st.s = speed
    w.st.pitch = math.min(angle, i * 3) * math.pi / 180
    w.st.w.p = 0
    w.step(1, 0.5, 0, 0, 1)
  end
end

test("with the guide the wheelie is the game's own: the mod pushes nothing, the needle is the bike's real angle",
function()
  local w = H.sim({config = H.GUIDE})
  w.step(30)
  gameWheelie(w, 12, 38, 150)
  eq(state().wheelie, "wheelie", "the game's wheelie is seen")
  ok(state().guide, "the guide is on")
  eq(w.st.turnPushes, 0, "not one turning push")
  -- the dial runs from 6 degrees to 62: the needle is where the nose is
  local want = (w.pitch() - 34) / 28
  ok(math.abs(state().needle - want) < 0.03, "the needle is the angle: " .. state().needle .. " for " .. w.pitch())
  ok(w.has(" m"), "and the dial shows")
  -- let go and the front comes down by itself: the wheelie ends as the game ends it, and nothing sets it down
  local guard = 0
  while state().wheelie and guard < 300 do w.step(1, 0, 0, 0, 0) guard = guard + 1 end
  eq(state().wheelie, nil, "down")
  ok(w.logged("ended: down"), "ended by the front coming down, not by the needle")
  ok(not w.logged("ended: loop") and not w.logged("ended: fall"))
  w.step(60, 0.3)
  eq(w.st.turnPushes, 0, "still not a push")
  ok(w.st.driver, "and nobody was thrown off")
end)

test("the green spot is the best angle at the speed the bike is going: lower the faster it goes", function()
  local function idealAt(speed)
    fake.reset()
    local w = H.sim({config = H.with({gears_on = false}, H.GUIDE)})
    w.step(30)
    gameWheelie(w, speed, 35, 200)
    eq(state().wheelie, "wheelie", "a wheelie at " .. speed)
    return state().ideal, state().spot
  end
  local slow, slowSpot = idealAt(7)
  local mid = idealAt(15)
  local fast, fastSpot = idealAt(26)
  ok(math.abs(slow - 44) < 0.5, "44 degrees when slow: " .. slow)
  ok(math.abs(mid - 37) < 0.5, "37 at 15 m/s: " .. mid)
  ok(fast < 27 and fast > 24, "about 26 at 26 m/s: " .. fast)
  ok(slowSpot > fastSpot + 0.4, "the spot moves along the dial with it: " .. slowSpot .. " to " .. fastSpot)
end)

test("the spot goes with the speed during a wheelie, and a wheelie in the green scores more", function()
  local w = H.sim({config = H.with({gears_on = false}, H.GUIDE)})
  w.step(30)
  gameWheelie(w, 10, 41, 150)
  local was = state().ideal
  gameWheelie(w, 24, 28, 200)
  ok(state().wheelie, "still up")
  ok(state().ideal < was - 8, "faster, the spot has come down: " .. was .. " to " .. state().ideal)
  ok(state().combo and state().combo.tricks:find("WHEELIE"), "and the wheelie counts")
end)

test("a nose up for a moment over a bump shows no dial", function()
  local w = H.sim({config = H.GUIDE})
  w.step(30)
  w.rollTo(10)
  w.st.w.p = 1.2
  local shown = false
  for _ = 1, 40 do
    w.step(1, 0.3, 0, 0, 0)
    if state().needle then shown = true end
  end
  ok(not shown, "no dial for a bump")
  eq(w.st.turnPushes, 0)
end)

test("a stoppie with the guide is the game's own too", function()
  local w = H.sim({config = H.GUIDE})
  w.step(30)
  w.rollTo(18)
  for i = 1, 40 do
    w.st.pitch = -math.min(15, i * 2) * math.pi / 180
    w.st.w.p = 0
    w.step(1, 0, 1, 0, -1)
  end
  eq(state().wheelie, "stoppie")
  eq(w.st.turnPushes, 0, "nothing pushed")
  local want = (-w.pitch() - 17) / 14
  ok(math.abs(state().needle - math.max(-1, math.min(1, want))) < 0.05, "the needle is the back's real height")
end)

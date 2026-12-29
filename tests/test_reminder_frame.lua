-- Pure Lua test: the donation popup is a Blazon box and the goal bar follows the raised share.
-- Style: Given / When / Then scenarios. Needs blazon (BLAZON_PATH or a sibling checkout).
local root = arg and arg[0] and arg[0]:match("(.+)[/\\]") or "."
local repo = root .. "/.."

local failed = 0
local function assert_eq(a, b, msg)
  if a ~= b then
    failed = failed + 1
    io.stderr:write(string.format("FAIL: %s (%s ~= %s)\n", msg or "assert_eq", tostring(a), tostring(b)))
  end
end

dofile(root .. "/_load.lua").new(arg[0]).load_blazon()

-- The frame fakes lack some client API: every capitalised method that is missing is a no-op.
local lenient = { __index = function(_, key)
  if type(key) == "string" and key:match("^%u") then return function() end end
end }
local create = CreateFrame
CreateFrame = function(...)
  local frame = setmetatable(create(...), lenient)
  for _, make in ipairs({ "CreateFontString", "CreateTexture" }) do
    local original = frame[make]
    frame[make] = function(self, ...) return setmetatable(original(self, ...), lenient) end
  end
  return frame
end
CreateFont = function() return setmetatable({}, lenient) end

Fundraiser = { UI = {}, Domain = { Reminder = { Progress = function(raised, goal)
  if goal <= 0 then return nil end
  return math.min(1, raised / goal)
end }, Titles = { KeyFor = function() return "NONE" end } }, Adapters = { Roster = { GetGuildName = function() return "Guild" end } } }
function Fundraiser:T(key) return key end
function Fundraiser.FormatCopper(c) return tostring(c) .. "c" end
dofile(repo .. "/fundraiser/UI/Reminder.lua")

local Reminder = Fundraiser.UI.Reminder

-- Scenario: the popup is a named Blazon box with a dark fill and a gold edge
do
  local f = Reminder:EnsureFrame()
  assert_eq(f.name, "FundraiserReminderFrame", "frame keeps its name")
  assert_eq(f.bz ~= nil, true, "the popup is a Blazon box")
  assert_eq(f.bz.classes:find("bg-black", 1, true) ~= nil, true, "dark plate")
  assert_eq(f.bz.classes:find("border-[#ffd100]", 1, true) ~= nil, true, "gold edge")
end

-- Scenario: the goal bar fills by the raised share and hides without a goal
do
  Reminder:ShowForEvent({ name = "Raid", goalCopper = 1000 }, { donatedCopper = 0, raisedCopper = 500 })
  local f = Reminder.frame
  assert_eq(f.barFill.width, 170, "half raised fills half of the 340 px bar")
  assert_eq(f.barTrack.shown ~= false, true, "bar is shown with a goal")
  Reminder:ShowForEvent({ name = "Raid", goalCopper = 0 }, { donatedCopper = 0, raisedCopper = 0 })
  assert_eq(f.barTrack.shown, false, "bar is hidden without a goal")
  assert_eq(f.barFill.shown, false, "fill is hidden without a goal")
end

if failed > 0 then
  io.stderr:write(string.format("%d test(s) failed\n", failed))
  os.exit(1)
end
print("reminder frame tests passed")

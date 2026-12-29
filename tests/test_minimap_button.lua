-- Pure Lua tests for the minimap button maths, the saved angle (Store) and the flat theme palette.
-- Style: Given / When / Then scenarios.
local root = arg and arg[0] and arg[0]:match("(.+)[/\\]") or "."
local repo = root .. "/.."

local blazon = dofile(root .. "/_load.lua").new(arg[0])
blazon.load_blazon()
dofile(repo .. "/fundraiser/UI/Lib/Theme.lua")
dofile(repo .. "/fundraiser/UI/MinimapButton.lua")
dofile(repo .. "/fundraiser/Adapters/Store.lua")

local MB = Fundraiser.UI.MinimapButton
local Store = Fundraiser.Adapters.Store
local Theme = Fundraiser.UI.Lib.Theme
local failed = 0

local function assert_eq(a, b, msg)
  if a ~= b then
    failed = failed + 1
    io.stderr:write(string.format("FAIL: %s (%s ~= %s)\n", msg or "assert_eq", tostring(a), tostring(b)))
  end
end

local function round(n)
  return math.floor(n + 0.5)
end

-- Scenario: angle to offset on a round minimap
do
  local x, y = MB.OffsetFromAngle(0, 80)
  assert_eq(round(x), 80, "angle 0 is to the right")
  assert_eq(round(y), 0, "angle 0 has no vertical offset")
  assert_eq(round(MB.OffsetFromAngle(45, 80, false)), 57, "round minimap: diagonal stays on the circle")
end

-- Scenario: square minimap puts the button on the edge
do
  local sx, sy = MB.OffsetFromAngle(45, 80, true)
  assert_eq(round(sx), 80, "square minimap: diagonal reaches the corner (x)")
  assert_eq(round(sy), 80, "square minimap: diagonal reaches the corner (y)")
end

-- Scenario: offset to angle
do
  assert_eq(round(MB.AngleFromOffset(0, 10)), 90, "straight up is 90 degrees")
  assert_eq(round(MB.AngleFromOffset(-10, -10)), 225, "bottom left is 225 degrees")
  assert_eq(MB.DEFAULT_ANGLE, 225, "default angle is bottom left")
end

-- Scenario: radius follows the minimap width
do
  assert_eq(MB.RadiusFor(140), 80, "default minimap width gives the classic radius")
  assert_eq(MB.RadiusFor(200), 110, "a larger minimap moves the button outwards")
  assert_eq(MB.RadiusFor(nil), 80, "unknown width falls back to the default radius")
end

-- Scenario: the tooltip version comes from the TOC unless the packager placeholder is still there
do
  assert_eq(MB.VersionText("1.2.3", "1.0.0"), "1.2.3", "version: TOC wins")
  assert_eq(MB.VersionText("@project-version@", "1.0.2"), "1.0.2", "version: placeholder falls back to Config")
  assert_eq(MB.VersionText(nil, "1.0.2"), "1.0.2", "version: no TOC value falls back to Config")
  assert_eq(MB.VersionText("", ""), nil, "version: nothing known")
end

-- Scenario: the dragged angle is saved in FundraiserDB and a missing value stays nil
do
  FundraiserDB = nil
  assert_eq(Store:GetMinimapAngle(), nil, "no saved angle before the first drag")
  Store:SetMinimapAngle(135)
  assert_eq(Store:GetMinimapAngle(), 135, "saved angle is returned")
  assert_eq(FundraiserDB.minimapAngle, 135, "angle lives in FundraiserDB")
end

-- Scenario: the theme extends Blazon with the Fundraiser palette and keeps the text colours
do
  assert_eq(Theme.PANEL:find("bg-fundraiser-panel", 1, true) ~= nil, true, "panel look uses the Fundraiser panel colour")
  assert_eq(Theme.CARD:find("bg-fundraiser-card", 1, true) ~= nil, true, "card look uses the Fundraiser card colour")
  assert_eq(Theme.GOLD[1], 1, "gold is the Blizzard title gold (red)")
end

if failed > 0 then
  io.stderr:write(string.format("%d test(s) failed\n", failed))
  os.exit(1)
end
print("minimap button tests passed")

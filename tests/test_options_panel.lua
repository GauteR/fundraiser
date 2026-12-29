-- Pure Lua test: the Options page builds on Blazon (scroll area, boxes, buttons, install list).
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
local made = {}
CreateFrame = function(kind, name, ...)
  local frame = setmetatable(create(kind, name, ...), lenient)
  for _, make in ipairs({ "CreateFontString", "CreateTexture" }) do
    local original = frame[make]
    frame[make] = function(self, ...) return setmetatable(original(self, ...), lenient) end
  end
  if name then made[name] = frame end
  return frame
end

Settings = {
  RegisterCanvasLayoutCategory = function(panel, name) return { ID = 7, panel = panel, name = name } end,
  RegisterAddOnCategory = function() end,
}
Fundraiser = {
  Config = { FORCE_SYNC = true, BACKUP_ONLY_OPTION = true, VERSION = "9.9.9" },
  UI = {},
  Adapters = {},
}
function Fundraiser:T(key) return key end
dofile(repo .. "/fundraiser/UI/Lib/Theme.lua")
dofile(repo .. "/fundraiser/UI/Lib/Button.lua")
dofile(repo .. "/fundraiser/UI/Lib/List.lua")
dofile(repo .. "/fundraiser/UI/Options.lua")

local Options = Fundraiser.Options

-- Scenario: Initialize registers the category and builds the page on Blazon
do
  Options:Initialize()
  local panel = Options.panel
  assert_eq(Options.registered, true, "the category is registered")
  assert_eq(panel ~= nil, true, "the panel exists")
  assert_eq(panel.mainScroll.bz ~= nil, true, "the page scrolls in a Blazon scroll area")
  assert_eq(panel.content, panel.mainScroll.content, "page content is the scroll content")
  assert_eq(panel.mainScroll.content:GetHeight() > 400, true, "the scroll height covers the page")
  assert_eq(panel.installList ~= nil, true, "the install table is a list")
  assert_eq(panel.installList.content ~= nil, true, "the install list has scroll content")
end

-- Scenario: the buttons are Blazon buttons with the Blizzard-style API the page uses
do
  for _, name in ipairs({ "FundraiserOptionsApplyButton", "FundraiserOptionsOpenButton", "FundraiserOptionsResetAll",
    "FundraiserOptionsClearPresence", "FundraiserOptionsClearLedger", "FundraiserOptionsClearEvent",
    "FundraiserOptionsBroadcastReset", "FundraiserOptionsForceSync" }) do
    local button = made[name]
    assert_eq(button ~= nil, true, name .. " exists")
    assert_eq(button and button.bz ~= nil, true, name .. " is a Blazon button")
  end
  assert_eq(made.FundraiserOptionsApplyButton:GetText(), "OPTIONS_APPLY", "Apply shows its text")
end

-- Scenario: refreshing with nobody online shows the empty hint and no rows
do
  Options.panel:OnRefresh()
  assert_eq(Options.panel.installList:GetScrollRange(), 0, "nothing to scroll")
  assert_eq(Options.panel.installEmpty:IsShown(), true, "the empty hint is shown")
end

if failed > 0 then
  io.stderr:write(string.format("%d test(s) failed\n", failed))
  os.exit(1)
end
print("options panel tests passed")

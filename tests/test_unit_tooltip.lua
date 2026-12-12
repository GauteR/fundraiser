-- Pure Lua tests: donor title in the guild line of the unit tooltip, and who may see it.
-- Style: Given / When / Then scenarios.
local root = arg and arg[0] and arg[0]:match("(.+)[/\\]") or "."
local repo = root .. "/.."

dofile(repo .. "/fundraiser/Config.lua")
dofile(repo .. "/fundraiser/Domain/Rank.lua")
dofile(repo .. "/fundraiser/Domain/Roles.lua")
dofile(repo .. "/fundraiser/Domain/Ledger.lua")
dofile(repo .. "/fundraiser/Domain/Reminder.lua")
dofile(repo .. "/fundraiser/Domain/Titles.lua")
dofile(repo .. "/fundraiser/Application/UseCases.lua")

local Titles = Fundraiser.Domain.Titles
local UC = Fundraiser.Application.UseCases
local failed = 0
local function assert_eq(a, b, msg)
  if a ~= b then
    failed = failed + 1
    io.stderr:write(string.format("FAIL: %s (%s ~= %s)\n", msg, tostring(a), tostring(b)))
  end
end

-- Scenario: the guild line is "Guild - Rank - Title" with the title in gold
do
  assert_eq(Titles.GuildLine("Guild", "Officer", "Coin Goblin"), "Guild - Officer - |cffffd100Coin Goblin|r", "plain")
  assert_eq(
    Titles.GuildLine("Guild", "Officer", "Coin Goblin", "40ff40"),
    "|cff40ff40Guild - Officer|r - |cffffd100Coin Goblin|r",
    "guild and rank keep the original colour"
  )
  assert_eq(Titles.GuildLine("Guild", nil, "Coin Goblin"), "Guild - |cffffd100Coin Goblin|r", "no rank")
  assert_eq(Titles.GuildLine("Guild", "Officer", nil), "Guild - Officer", "no title")
  assert_eq(Titles.GuildLine("Guild - Officer", nil, "Coin Goblin"), "Guild - Officer - |cffffd100Coin Goblin|r", "text already holds guild and rank")
end

-- Scenario: who may see which title
local GOAL = 1000000
Fundraiser.Config.DEFAULT_MIN_ADMIN_RANK = 1 -- rank 0 and 1 are officers
local event = { id = "e1", goalCopper = GOAL }
local rows = {
  { eventId = "e1", name = "Rich", copper = 600000 },
  { eventId = "e1", name = "Poor", copper = 5000 },
}
local function deps(rank, hasEvent)
  return {
    getEvent = function()
      if hasEvent == false then return nil end
      return event
    end,
    getContributions = function() return rows end,
    getPlayerName = function() return "Viewer" end,
    getPlayerRankIndex = function() return rank end,
  }
end

do -- Given an officer, Then every member's title shows
  assert_eq(UC.TooltipTitleKey(deps(0), "Rich", false), "LORD_OF_THE_VAULT", "officer sees a 60% donor")
  assert_eq(UC.TooltipTitleKey(deps(0), "Poor", false), "POCKET_CHANGE", "officer sees a small donor")
  assert_eq(UC.TooltipTitleKey(deps(0), "Nobody", false), "WINDOW_SHOPPER", "officer sees a non-donor")
end
do -- Given a plain member, Then others' titles stay hidden
  assert_eq(UC.TooltipTitleKey(deps(5), "Rich", false), nil, "member does not see others")
end
do -- Given a plain member, Then their own title shows
  assert_eq(UC.TooltipTitleKey(deps(5), "Poor", true), "POCKET_CHANGE", "member sees own title")
end
do -- Given no event, Then nothing shows
  assert_eq(UC.TooltipTitleKey(deps(0, false), "Rich", false), nil, "no event: no title")
  assert_eq(UC.TooltipTitleKey(deps(0, false), "Rich", true), nil, "no event: no own title")
end

-- Scenario: a secret unit (world-cursor tooltip) is skipped before any unit API is called
do
  Fundraiser.Domain = Fundraiser.Domain or {}
  Fundraiser.Adapters = Fundraiser.Adapters or {}
  Fundraiser.IsEnabled = function() return true end
  Fundraiser.Config.TOOLTIP_TITLE = true
  GameTooltip = { GetUnit = function() return "Name", "secret-token" end }
  issecretvalue = function(v) return v == "secret-token" end
  local unitApiCalled = false
  UnitIsPlayer = function() unitApiCalled = true return true end
  dofile(repo .. "/fundraiser/Adapters/UnitTooltip.lua")
  local reason = Fundraiser.Adapters.UnitTooltip:Apply(GameTooltip)
  assert_eq(reason, "secret unit", "secret unit is skipped")
  assert_eq(unitApiCalled, false, "UnitIsPlayer is not called with a secret")
end

if failed > 0 then
  io.stderr:write(string.format("%d test(s) failed\n", failed))
  os.exit(1)
end
print("test_unit_tooltip: ok")

-- Pure Lua tests for the tiered popup frequency (the more a donor has given, the rarer the popup).
-- Style: Given / When / Then scenarios.
local root = arg and arg[0] and arg[0]:match("(.+)[/\\]") or "."
local repo = root .. "/.."

dofile(repo .. "/fundraiser/Config.lua")
dofile(repo .. "/fundraiser/Domain/Rank.lua")
dofile(repo .. "/fundraiser/Domain/Roles.lua")
dofile(repo .. "/fundraiser/Domain/Ledger.lua")
dofile(repo .. "/fundraiser/Domain/Reminder.lua")
dofile(repo .. "/fundraiser/Application/UseCases.lua")

local Reminder = Fundraiser.Domain.Reminder
local UC = Fundraiser.Application.UseCases
local failed = 0

local function assert_eq(a, b, msg)
  if a ~= b then
    failed = failed + 1
    io.stderr:write(string.format("FAIL: %s (%s ~= %s)\n", msg or "assert_eq", tostring(a), tostring(b)))
  end
end

local DAY = 86400
local GOAL = 1000000 -- 100 gold in copper

-- Scenario: the interval multiplier follows the donor's share of the goal (boundaries first)
do
  local E = Reminder.EffectiveInterval
  assert_eq(E(DAY, 0, GOAL), DAY, "nothing given: x1")
  assert_eq(E(DAY, GOAL * 0.0099, GOAL), DAY, "just below 1%: x1")
  assert_eq(E(DAY, GOAL * 0.01, GOAL), 3 * DAY, "exactly 1%: x3")
  assert_eq(E(DAY, GOAL * 0.0499, GOAL), 3 * DAY, "just below 5%: x3")
  assert_eq(E(DAY, GOAL * 0.05, GOAL), 10 * DAY, "exactly 5%: x10")
  assert_eq(E(DAY, GOAL * 0.0999, GOAL), 10 * DAY, "just below 10%: x10")
  assert_eq(E(DAY, GOAL * 0.1, GOAL), nil, "exactly 10%: no popup")
  assert_eq(E(DAY, GOAL * 5, GOAL), nil, "far above the goal: no popup")
end

-- Scenario: no goal means x1, whatever was given
do
  assert_eq(Reminder.EffectiveInterval(DAY, 999999999, 0), DAY, "goal 0: x1")
  assert_eq(Reminder.EffectiveInterval(DAY, 999999999, nil), DAY, "no goal: x1")
  assert_eq(Reminder.EffectiveInterval(DAY, nil, GOAL), DAY, "no donor total: x1")
end

-- Scenario: the donor total counts only this donor's rows for this event
do
  local rows = {
    { eventId = "e1", name = "Jane Doe", copper = 100 },
    { eventId = "e1", name = "jane doe-Realm", copper = 50 },
    { eventId = "e1", name = "Other Person", copper = 999 },
    { eventId = "e2", name = "Jane Doe", copper = 7000 },
  }
  assert_eq(Reminder.DonorTotal(rows, "Jane Doe", "e1"), 150, "sums this donor and event")
  assert_eq(Reminder.DonorTotal(rows, "Nobody Here", "e1"), 0, "unknown donor")
  assert_eq(Reminder.DonorTotal(nil, "Jane Doe", "e1"), 0, "no rows")
end

-- Scenario: the popup info has the donor's total and the guild total for the event
do
  local rows = {
    { eventId = "e1", name = "Jane Doe", copper = 100 },
    { eventId = "e1", name = "Other Person", copper = 900 },
    { eventId = "e2", name = "Jane Doe", copper = 7000 },
  }
  local info = Reminder.Info(rows, "Jane Doe", "e1")
  assert_eq(info.donatedCopper, 100, "info: donor total")
  assert_eq(info.raisedCopper, 1000, "info: guild total")
  assert_eq(Reminder.Info(nil, "Jane Doe", "e1").raisedCopper, 0, "info: no rows")
end 
 
-- Scenario: the base interval is the fixed Config constant
do
  assert_eq(Reminder.BaseInterval(), Fundraiser.Config.REMINDER_BASE_INTERVAL, "base interval from Config")
  assert_eq(Reminder.BaseInterval(), DAY, "base interval is 24h")
end

-- Scenario: ShouldRemind uses the effective interval from the last time the popup was shown
do
  local event = { id = "e1", goalCopper = GOAL }
  local state = { lastDismissedAt = 1000, dismissedEventId = "e1" }
  assert_eq(Reminder.ShouldRemind(1000 + DAY, event, state, 0), true, "x1: due after one interval")
  assert_eq(Reminder.ShouldRemind(1000 + DAY - 1, event, state, 0), false, "x1: not yet")
  assert_eq(Reminder.ShouldRemind(1000 + 2 * DAY, event, state, GOAL * 0.02), false, "x3: not due after two intervals")
  assert_eq(Reminder.ShouldRemind(1000 + 3 * DAY, event, state, GOAL * 0.02), true, "x3: due after three")
  assert_eq(Reminder.ShouldRemind(1000 + 100 * DAY, event, state, GOAL * 0.2), false, "10% and above: never")
  assert_eq(Reminder.ShouldRemind(5, event, {}, 0), true, "first time: shown")
  assert_eq(Reminder.ShouldRemind(5, event, {}, GOAL * 0.2), false, "first time but already at 10%: not shown")
  assert_eq(Reminder.ShouldRemind(5, event, state, nil), false, "nil donor total behaves as before")
end

-- Scenario: the use case passes the donor total from the ledger
do
  local event = { id = "e1", goalCopper = GOAL }
  local function deps(rows, backup)
    return {
      getEvent = function()
        return event
      end,
      getReminderState = function()
        return {}
      end,
      getPlayerName = function()
        return "Jane Doe"
      end,
      getContributions = function()
        return rows
      end,
      -- Same guild as the event (the guild gate has its own tests).
      isInGuild = function()
        return true
      end,
      getGuildName = function()
        return "Guild"
      end,
      isBackupOnly = function()
        return backup
      end,
    }
  end
  assert_eq((UC.ShouldShowReminder(deps({}, false), 100)), true, "no donations: shown")
  assert_eq((UC.ShouldShowReminder(deps({ { eventId = "e1", name = "Jane Doe", copper = GOAL } }, false), 100)), false, "donated the goal: not shown")
  assert_eq((UC.ShouldShowReminder(deps({}, true), 100)), false, "backup-only: not shown")
end

-- Scenario: progress towards the goal for the popup bar
do
  assert_eq(Reminder.Progress(0, GOAL), 0, "nothing raised")
  assert_eq(Reminder.Progress(GOAL / 4, GOAL), 0.25, "quarter")
  assert_eq(Reminder.Progress(GOAL * 2, GOAL), 1, "over goal is clamped")
  assert_eq(Reminder.Progress(100, 0), nil, "no goal: no bar")
  assert_eq(Reminder.Progress(nil, GOAL), 0, "nil raised")
end

if failed > 0 then
  io.stderr:write(string.format("%d test(s) failed\n", failed))
  os.exit(1)
end
print("popup frequency tests passed")

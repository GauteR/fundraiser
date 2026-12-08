-- Pure Lua tests for the officer import of the guild money log.
-- Style: Given / When / Then scenarios.
local root = arg and arg[0] and arg[0]:match("(.+)[/\\]") or "."
local repo = root .. "/.."

dofile(repo .. "/fundraiser/Config.lua")
Fundraiser.Config.DEFAULT_MIN_ADMIN_RANK = 1 -- shipped default is 99 (everyone); these tests assume officers-only
dofile(repo .. "/fundraiser/Domain/Event.lua")
dofile(repo .. "/fundraiser/Domain/Rank.lua")
dofile(repo .. "/fundraiser/Domain/Roles.lua")
dofile(repo .. "/fundraiser/Domain/Ledger.lua")
dofile(repo .. "/fundraiser/Domain/GuildBankLog.lua")
dofile(repo .. "/fundraiser/Application/UseCases.lua")

local Log = Fundraiser.Domain.GuildBankLog
local UC = Fundraiser.Application.UseCases
local failed = 0

local function assert_eq(a, b, msg)
  if a ~= b then
    failed = failed + 1
    io.stderr:write(string.format("FAIL: %s (%s ~= %s)\n", msg or "assert_eq", tostring(a), tostring(b)))
  end
end

local HOUR, DAY = 3600, 86400
local NOW = 400 * DAY + 5 * HOUR + 123

-- Scenario: the log's relative age becomes a time in the past, bucketed to the hour
do
  assert_eq(Log.AgeSeconds(0, 0, 0, 0), 0, "age zero")
  assert_eq(Log.AgeSeconds(0, 0, 0, 3), 3 * HOUR, "hours")
  assert_eq(Log.AgeSeconds(0, 0, 2, 1), 2 * DAY + HOUR, "days and hours")
  assert_eq(Log.AgeSeconds(0, 1, 0, 0), 30 * DAY, "a month is 30 days")
  assert_eq(Log.AgeSeconds(1, 0, 0, 0), 365 * DAY, "a year is 365 days")
  assert_eq(Log.AgeSeconds(nil, nil, nil, 2), 2 * HOUR, "missing parts are zero")
  assert_eq(Log.TimeOf(NOW, 0, 0, 0, 3), (NOW - 3 * HOUR) - ((NOW - 3 * HOUR) % HOUR), "time is floored to the hour")
end

-- Scenario: only deposits with a donor and an amount are kept
do
  local lines = {
    { type = "deposit", name = "Jane Doe", copper = 500, hours = 1 },
    { type = "withdraw", name = "Jane Doe", copper = 700, hours = 1 },
    { type = "repair", name = "Jane Doe", copper = 800, hours = 1 },
    { type = "deposit", name = "", copper = 100, hours = 1 },
    { type = "deposit", name = "Zero Gold", copper = 0, hours = 1 },
    { type = "deposit", name = "Neg Gold", copper = -5, hours = 1 },
    { type = "deposit", copper = 100, hours = 1 },
  }
  local out = Log.ToDeposits(lines, NOW)
  assert_eq(#out, 1, "one valid deposit")
  assert_eq(out[1].name, "Jane Doe", "donor")
  assert_eq(out[1].copper, 500, "amount")
  assert_eq(out[1].at, Log.TimeOf(NOW, 0, 0, 0, 1), "time")
  assert_eq(#Log.ToDeposits(nil, NOW), 0, "no lines")
end

local event = { id = "e1", name = "Fund", publishedAt = NOW - 10 * DAY }
local officer = { name = "Some Officer", rankIndex = 1 }

local function newDeps(ev, existing)
  local store = existing or {}
  local sent = {}
  return {
    getEvent = function()
      return ev
    end,
    getContributions = function()
      return store
    end,
    setContributions = function(list)
      store = list
    end,
    broadcastLedgerEntry = function(entry)
      sent[#sent + 1] = entry
    end,
  }, function()
    return store
  end, sent
end

-- Scenario: an officer imports deposits; rows are guildbank rows with the deterministic id
do
  local deps, rows, sent = newDeps(event)
  local lines = {
    { type = "deposit", name = "Jane Doe", copper = 500, hours = 2 },
    { type = "deposit", name = "Bob Roe", copper = 9000, days = 1 },
    { type = "withdraw", name = "Bob Roe", copper = 1, hours = 1 },
  }
  local result = UC.ImportBankLog(deps, lines, officer, NOW)
  assert_eq(result.added, 2, "two added")
  assert_eq(result.known, 0, "none known")
  assert_eq(#rows(), 2, "stored")
  assert_eq(#sent, 2, "broadcast")
  local jane = Fundraiser.Domain.Ledger.GuildBankId("Jane Doe", 500, Log.TimeOf(NOW, 0, 0, 0, 2))
  local found
  for _, r in ipairs(rows()) do
    if r.id == jane then
      found = r
    end
  end
  assert_eq(found ~= nil and found.kind, "guildbank", "kind")
  assert_eq(found ~= nil and found.eventId, "e1", "event")
end

-- Scenario: importing twice, or after the donor reported it, adds nothing
do
  local deps, rows = newDeps(event)
  local lines = { { type = "deposit", name = "Jane Doe", copper = 500, hours = 2 } }
  UC.ImportBankLog(deps, lines, officer, NOW)
  local again = UC.ImportBankLog(deps, lines, officer, NOW)
  assert_eq(again.added, 0, "second import adds nothing")
  assert_eq(again.known, 1, "counted as known")
  assert_eq(#rows(), 1, "still one row")

  -- The donor reported the same deposit a few minutes into the same hour.
  local at = Log.TimeOf(NOW, 0, 0, 0, 2) + 600
  local deps2, rows2 = newDeps(event)
  UC.RecordBankDonation(deps2, { copper = 500, at = at }, { name = "Jane Doe" })
  local res = UC.ImportBankLog(deps2, lines, officer, NOW)
  assert_eq(res.known, 1, "donor row and import merge")
  assert_eq(#rows2(), 1, "one row")
end

-- Scenario: deposits from before the event are skipped
do
  local deps, rows = newDeps(event)
  local lines = {
    { type = "deposit", name = "Early Bird", copper = 100, days = 30 },
    { type = "deposit", name = "On Time", copper = 100, days = 1 },
  }
  local result = UC.ImportBankLog(deps, lines, officer, NOW)
  assert_eq(result.added, 1, "one added")
  assert_eq(result.skipped, 1, "one skipped as too old")
  assert_eq(#rows(), 1, "stored")
end

-- Scenario: permission and preconditions
do
  local deps = newDeps(event)
  local lines = { { type = "deposit", name = "Jane Doe", copper = 500, hours = 2 } }
  local res, err = UC.ImportBankLog(deps, lines, { name = "Plain Member", rankIndex = 9 }, NOW)
  assert_eq(res, nil, "member refused")
  assert_eq(err, "not_allowed", "not_allowed reason")
  local none = newDeps(nil)
  res, err = UC.ImportBankLog(none, lines, officer, NOW)
  assert_eq(res, nil, "no event refused")
  assert_eq(err, "no_event", "no_event reason")
  res, err = UC.ImportBankLog(deps, {}, officer, NOW)
  assert_eq(res.added, 0, "empty log: nothing added")
end

-- Scenario: a hand-entered manual row for a deposit in the log counts as known, not added twice
do
  local at = NOW - 3 * HOUR
  local existing = {
    { id = "manual:Jane Doe:500:1:1", kind = "manual", name = "Jane Doe", detail = "", copper = 500, eventId = "e1", at = at + 600 },
    { id = "manual:Old Gone:900:1:2", kind = "manual", name = "Old Gone", detail = "", copper = 900, eventId = "e1", at = at },
  }
  local deps = newDeps(event, existing)
  local lines = {
    { type = "deposit", name = "Jane Doe", copper = 500, hours = 3 },
    { type = "deposit", name = "Elu Nat", copper = 5000, hours = 3 },
  }
  local r = UC.ImportBankLog(deps, lines, officer, NOW)
  assert_eq(r.known, 1, "manual copy of the deposit is known")
  assert_eq(r.added, 1, "only the deposit without a row is added")
  assert_eq(#deps.getContributions(), 3, "no duplicate of the manual row")
  -- Same donor and amount but a different time far from the manual row is a different deposit.
  local far = newDeps(event, { { id = "manual:Jane Doe:500:1:9", kind = "manual", name = "Jane Doe", detail = "", copper = 500, eventId = "e1", at = at - 5 * DAY } })
  local r2 = UC.ImportBankLog(far, { { type = "deposit", name = "Jane Doe", copper = 500, hours = 3 } }, officer, NOW)
  assert_eq(r2.added, 1, "far-away manual row does not hide a real deposit")
  -- A manual row typed in a day or two after the deposit still stands for it.
  local late = newDeps(event, { { id = "manual:Jane Doe:500:1:7", kind = "manual", name = "Jane Doe", detail = "", copper = 500, eventId = "e1", at = at + 2 * DAY } })
  local r3 = UC.ImportBankLog(late, { { type = "deposit", name = "Jane Doe", copper = 500, hours = 3 } }, officer, NOW)
  assert_eq(r3.known, 1, "manual row entered two days later is known")
  assert_eq(r3.added, 0, "no duplicate of the late manual row")
end

if failed > 0 then
  io.stderr:write(string.format("%d test(s) failed\n", failed))
  os.exit(1)
end
print("guildbank import tests passed")

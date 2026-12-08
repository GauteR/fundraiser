-- Pure Lua tests for the ledger / money log / bank balance reconcile report.
-- Style: Given / When / Then scenarios.
local root = arg and arg[0] and arg[0]:match("(.+)[/\\]") or "."
local repo = root .. "/.."

dofile(repo .. "/fundraiser/Config.lua")
dofile(repo .. "/fundraiser/Domain/Roles.lua")
dofile(repo .. "/fundraiser/Domain/Ledger.lua")
dofile(repo .. "/fundraiser/Domain/GuildBankLog.lua")
dofile(repo .. "/fundraiser/Domain/Reconcile.lua")

local failed = 0

local function assert_eq(a, b, msg)
  if a ~= b then
    failed = failed + 1
    io.stderr:write(string.format("FAIL: %s (%s ~= %s)\n", msg or "assert_eq", tostring(a), tostring(b)))
  end
end

local R = Fundraiser.Domain.Reconcile
local HOUR, DAY = 3600, 86400
local NOW = 400 * DAY + 5 * HOUR
local GOLD = 10000

local function row(id, kind, copper, ageDays, eventId)
  return { id = id, kind = kind, name = "Donor", detail = "", copper = copper, eventId = eventId or "e1", at = NOW - ageDays * DAY }
end

-- Scenario: rows older than the log are not checked against it, rows inside the window are
do
  local lines = {
    { type = "deposit", name = "A", copper = 5 * GOLD, days = 2 },
    { type = "deposit", name = "B", copper = 3 * GOLD, days = 4 },
    { type = "repair", name = "A", copper = 1 * GOLD, days = 3 },
  }
  local rows = {
    row("g1", "guildbank", 5 * GOLD, 2),
    row("g2", "guildbank", 3 * GOLD, 4),
    row("m1", "manual", 10 * GOLD, 9), -- rolled off the log
    row("x", "guildbank", 7 * GOLD, 1, "other-event"),
    { id = "t", kind = "manual", name = "T", detail = Fundraiser.Domain.Ledger.TOMBSTONE_DETAIL, copper = 0, eventId = "e1", at = NOW },
  }
  local r = R.Build(lines, NOW, rows, "e1", 17 * GOLD)
  assert_eq(r.lineCount, 3, "log lines")
  assert_eq(r.depositCount, 2, "deposits")
  assert_eq(r.depositCopper, 8 * GOLD, "deposit total")
  assert_eq(r.otherCopper, 1 * GOLD, "other lines total")
  assert_eq(r.rowCount, 3, "only live rows of the event")
  assert_eq(r.totalCopper, 18 * GOLD, "ledger total")
  assert_eq(r.guildbankCopper, 8 * GOLD, "bank rows")
  assert_eq(r.manualCopper, 10 * GOLD, "manual rows")
  assert_eq(r.olderCopper, 10 * GOLD, "rows older than the log")
  assert_eq(r.windowCopper, 8 * GOLD, "rows inside the log")
  assert_eq(r.windowDiffCopper, 0, "window agrees with the log")
  assert_eq(r.expectedBankCopper, 17 * GOLD, "expected bank = older + deposits - other")
  assert_eq(r.bankVsExpectedCopper, 0, "bank equals expected")
  assert_eq(r.bankVsLedgerCopper, -1 * GOLD, "bank is below the ledger by the repair")
end

-- Scenario: unmatched rows and deposits are listed (manual rows may be typed in days later)
do
  local lines = {
    { type = "deposit", name = "Donor", copper = 5 * GOLD, days = 5 },
    { type = "deposit", name = "Donor", copper = 3 * GOLD, days = 4 },
  }
  local rows = {
    row("g1", "guildbank", 5 * GOLD, 5),
    row("m1", "manual", 3 * GOLD, 2), -- entered two days after the deposit
    row("m2", "manual", 7 * GOLD, 3), -- no log line at all
  }
  local r = R.Build(lines, NOW, rows, "e1", nil)
  assert_eq(#r.unmatchedRows, 1, "one ledger row without a log line")
  assert_eq(r.unmatchedRows[1].id, "m2", "it is the 7g row")
  assert_eq(r.unmatchedRowCopper, 7 * GOLD, "its amount")
  assert_eq(#r.unmatchedDeposits, 0, "every log deposit has a row")
  local r2 = R.Build({ { type = "deposit", name = "Other", copper = GOLD, days = 1 } }, NOW, {}, "e1", nil)
  assert_eq(#r2.unmatchedDeposits, 1, "log deposit without a row")
  assert_eq(r2.unmatchedDepositCopper, GOLD, "its amount")
end

-- Scenario: rows older than the log are not reported as missing from it
do
  local lines = { { type = "deposit", name = "Donor", copper = GOLD, days = 2 } }
  local rows = { row("g1", "guildbank", GOLD, 2), row("old", "manual", 4 * GOLD, 20) }
  local r = R.Build(lines, NOW, rows, "e1", nil)
  assert_eq(#r.unmatchedRows, 0, "old row is not listed")
  assert_eq(r.olderCopper, 4 * GOLD, "old row is still counted as older than the log")
  local s = R.Build({ { type = "depositSummary", copper = 2 * GOLD, days = 1 } }, NOW, {}, "e1", nil)
  assert_eq(s.depositCopper, 2 * GOLD, "depositSummary adds to the bank")
  assert_eq(s.otherCopper, 0, "depositSummary is not an outflow")
end

-- Scenario: unknown bank balance and empty log
do
  local r = R.Build({}, NOW, { row("g1", "guildbank", GOLD, 1) }, "e1", nil)
  assert_eq(r.bankCopper, nil, "no balance")
  assert_eq(r.bankVsLedgerCopper, nil, "no comparison without a balance")
  assert_eq(r.oldestAt, nil, "no oldest line")
  assert_eq(r.windowCopper, GOLD, "without a log every row counts as inside")
end

-- Scenario: amounts are formatted as plain ASCII
do
  assert_eq(R.Format(519341), "51g 93s 41c", "format")
  assert_eq(R.Format(-60443), "-6g 4s 43c", "negative")
  assert_eq(R.Format(0), "0g 0s 0c", "zero")
end

if failed > 0 then
  io.stderr:write(string.format("%d test(s) failed\n", failed))
  os.exit(1)
end
print("test_reconcile: ok")

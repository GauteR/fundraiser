-- Pure Lua tests for the duplicate guild bank rows (import at different times) and their cleanup.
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

local Ledger = Fundraiser.Domain.Ledger
local UC = Fundraiser.Application.UseCases
local failed = 0

local function assert_eq(a, b, msg)
  if a ~= b then
    failed = failed + 1
    io.stderr:write(string.format("FAIL: %s (%s ~= %s)\n", msg or "assert_eq", tostring(a), tostring(b)))
  end
end

local MIN, HOUR, DAY = 60, 3600, 86400
local DAY0 = 400 * DAY
local event = { id = "e1", name = "Fund", publishedAt = DAY0 - 10 * DAY }
local officer = { name = "Some Officer", rankIndex = 1 }

local function newDeps(existing)
  local store = existing or {}
  local sent = {}
  return {
    getEvent = function()
      return event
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

-- The client reports the age truncated to whole hours.
local function lineAt(deposited, importedAt, name, copper)
  return {
    type = "deposit",
    name = name,
    copper = copper,
    hours = math.floor((importedAt - deposited) / HOUR),
  }
end

local function live(rows)
  return Ledger.FilterByEvent(rows, "e1")
end

-- Scenario: importing the same log at different minutes never adds a second row
do
  local deposited = DAY0 + 43 * MIN
  local deps, rows = newDeps()
  for _, importedAt in ipairs({
    deposited + 27 * MIN,
    deposited + 90 * MIN,
    deposited + 2 * HOUR + 7 * MIN,
    deposited + 3 * HOUR + 59 * MIN,
    deposited + 26 * HOUR + 5 * MIN,
  }) do
    local res = UC.ImportBankLog(deps, { lineAt(deposited, importedAt, "Neema Miststalker", 849) }, officer, importedAt)
    assert_eq(#live(rows()), 1, "one row after import at +" .. (importedAt - deposited) .. "s")
    assert_eq(res.added + res.known, 1, "line counted once")
  end
end

-- Scenario: the donor's own row and the import are one row, whichever comes first
do
  local deposited = DAY0 + 43 * MIN
  local line = function(importedAt)
    return { lineAt(deposited, importedAt, "Emerelle Nandalee", 20000) }
  end
  local deps, rows = newDeps()
  UC.RecordBankDonation(deps, { copper = 20000, at = deposited }, { name = "Emerelle Nandalee" })
  UC.ImportBankLog(deps, line(deposited + 27 * MIN), officer, deposited + 27 * MIN)
  UC.ImportBankLog(deps, line(deposited + 2 * HOUR + 50 * MIN), officer, deposited + 2 * HOUR + 50 * MIN)
  assert_eq(#live(rows()), 1, "donor first, then two imports")

  local deps2, rows2 = newDeps()
  UC.ImportBankLog(deps2, line(deposited + 27 * MIN), officer, deposited + 27 * MIN)
  local _, changed = UC.RecordBankDonation(deps2, { copper = 20000, at = deposited }, { name = "Emerelle Nandalee" })
  assert_eq(changed, false, "donor report after import changes nothing")
  assert_eq(#live(rows2()), 1, "import first, then donor")
end

-- Scenario: two real identical deposits stay two rows, also after re-imports
do
  local a, b = DAY0 + 5 * MIN, DAY0 + 40 * MIN
  local deps, rows = newDeps()
  local at1 = DAY0 + 1 * HOUR + 10 * MIN
  local lines = { lineAt(a, at1, "Lyda Hawkeye", 100000), lineAt(b, at1, "Lyda Hawkeye", 100000) }
  UC.ImportBankLog(deps, lines, officer, at1)
  assert_eq(#live(rows()), 2, "two deposits, two rows")
  local at2 = DAY0 + 3 * HOUR + 55 * MIN
  lines = { lineAt(a, at2, "Lyda Hawkeye", 100000), lineAt(b, at2, "Lyda Hawkeye", 100000) }
  UC.ImportBankLog(deps, lines, officer, at2)
  assert_eq(#live(rows()), 2, "re-import adds nothing")
  local ids = {}
  for _, r in ipairs(rows()) do
    assert_eq(ids[r.id], nil, "ids are unique")
    ids[r.id] = true
  end
end

local function row(id, kind, name, copper, at)
  return { id = id, kind = kind, name = name, copper = copper, at = at, eventId = "e1", detail = "" }
end
local function corrupted()
  local d = DAY0
  return {
    row("g1", "guildbank", "Neema Miststalker", 849, d + 43 * MIN),
    row("g2", "guildbank", "Neema Miststalker", 849, d + 1 * HOUR),
    row("g3", "guildbank", "Elunatic Heartwise", 7000, d + 19 * HOUR),
    row("g4", "guildbank", "Elunatic Heartwise", 7000, d + 20 * HOUR),
    row("g5", "guildbank", "Emerelle Nandalee", 20000, d + 23 * HOUR + 52 * MIN),
    row("g6", "guildbank", "Emerelle Nandalee", 20000, d + 24 * HOUR),
    row("g7", "guildbank", "Emerelle Nandalee", 20000, d + 49 * HOUR),
    row("m1", "manual", "Neema Miststalker", 849, d + 43 * MIN),
    row("m2", "manual", "Neema Miststalker", 849, d + 1 * HOUR),
  }
end

-- Scenario: DedupeGuildBank collapses what the old import left behind
do
  local before = corrupted()
  local r = Ledger.DedupeGuildBank(before, DAY0 + 5 * DAY)
  assert_eq(r.removed, 3, "three duplicates removed")
  assert_eq(#r.entries, #before, "tombstones stay in the list")
  assert_eq(#live(r.entries), 6, "live rows: 4 guildbank + 2 manual")
  assert_eq(Ledger.TotalCopper(r.entries), 849 + 7000 + 20000 + 20000 + 849 + 849, "total drops the duplicates")
  assert_eq(before[2].copper, 849, "input is not modified")
  local kept = {}
  for _, x in ipairs(r.entries) do
    if x.copper > 0 and x.kind == "guildbank" then
      kept[x.id] = x
    end
  end
  assert_eq(kept.g1 ~= nil and kept.g1.at, DAY0 + 43 * MIN, "keeps the earliest id and its time")
  assert_eq(kept.g3 ~= nil, true, "keeps the earliest of the Elunatic pair")
  assert_eq(kept.g7 ~= nil, true, "keeps a real later deposit")
  assert_eq(Ledger.DedupeGuildBank(r.entries, DAY0 + 6 * DAY).removed, 0, "idempotent")

  local merged = Ledger.Merge(r.entries, corrupted())
  assert_eq(#live(merged), 6, "merge does not resurrect removed rows")
end

-- Scenario: UC.CleanupGuildBankDuplicates (permissions, dry run, apply, broadcast)
do
  local deps, rows, sent = newDeps(corrupted())
  local res, err = UC.CleanupGuildBankDuplicates(deps, { name = "Plain Member", rankIndex = 9 }, { now = DAY0 + 5 * DAY })
  assert_eq(res, nil, "member refused")
  assert_eq(err, "not_allowed", "reason")
  res = UC.CleanupGuildBankDuplicates(deps, officer, { now = DAY0 + 5 * DAY, dryRun = true })
  assert_eq(res.removed, 3, "dry run counts")
  assert_eq(res.applied, false, "dry run applies nothing")
  assert_eq(#live(rows()), 9, "dry run leaves the ledger")
  res = UC.CleanupGuildBankDuplicates(deps, officer, { now = DAY0 + 5 * DAY })
  assert_eq(res.applied, true, "applied")
  assert_eq(#live(rows()), 6, "ledger cleaned")
  assert_eq(#sent, 3, "tombstones broadcast to peers")
end

-- Scenario: the money log is the truth for its own window; older rows use the heuristic
local NOWC = DAY0 + 10 * DAY + 30 * MIN
do
  local now = NOWC
  local at = now - 5 * HOUR - 10 * MIN
  local hour = at - (at % HOUR)
  local old = DAY0 + 4 * DAY
  local ledgerRows = {
    row("a", "guildbank", "Jane Doe", 500, hour),
    row("b", "guildbank", "Jane Doe", 500, hour + HOUR),
    row("c", "guildbank", "Bob Roe", 900, old),
    row("d", "guildbank", "Bob Roe", 900, old + 20 * MIN),
    row("e", "manual", "Jane Doe", 500, at),
  }
  local deps, rows = newDeps(ledgerRows)
  local lines = {
    { type = "deposit", name = "Jane Doe", copper = 500, hours = 5 },
    { type = "deposit", name = "Zed Old", copper = 100, hours = 30 },
  }
  local res = UC.CleanupGuildBankDuplicates(deps, officer, { now = now, lines = lines })
  assert_eq(res.removed, 2, "phantom in window + older duplicate")
  local ids = {}
  for _, r in ipairs(live(rows())) do
    ids[r.id] = true
  end
  assert_eq(ids.a, true, "claimed row kept")
  assert_eq(ids.b, nil, "unclaimed row in window removed")
  assert_eq(ids.c, true, "older row kept")
  assert_eq(ids.d, nil, "older duplicate removed")
  assert_eq(ids.e, true, "manual row untouched")
end

-- Scenario: rows at the edge of the (capped) log are never removed because of the log
do
  local now = NOWC
  local oldestTrue = now - 10 * HOUR - 5 * MIN
  local before = oldestTrue - 90 * MIN -- a real deposit the capped log no longer shows
  local ledgerRows = { row("edge", "guildbank", "Jane Doe", 500, before) }
  local deps, rows = newDeps(ledgerRows)
  local lines = { { type = "deposit", name = "Other Donor", copper = 700, hours = 10 } }
  local res = UC.CleanupGuildBankDuplicates(deps, officer, { now = now, lines = lines })
  assert_eq(res.removed, 0, "nothing removed at the edge of the log")
  assert_eq(#live(rows()), 1, "real deposit kept")
end

-- Scenario: two real identical deposits that the log confirms survive the cleanup
do
  local now = NOWC
  local d1, d2 = now - 3 * HOUR - 40 * MIN, now - 3 * HOUR - 10 * MIN
  local deps, rows = newDeps()
  local lines = {
    lineAt(d1, now, "Lyda Hawkeye", 100000),
    lineAt(d2, now, "Lyda Hawkeye", 100000),
    { type = "deposit", name = "Zed Old", copper = 100, hours = 30 },
  }
  UC.ImportBankLog(deps, lines, officer, now)
  assert_eq(#live(rows()), 3, "import created both rows")
  local res = UC.CleanupGuildBankDuplicates(deps, officer, { now = now, lines = lines })
  assert_eq(res.removed, 0, "cleanup removes nothing")
  assert_eq(#live(rows()), 3, "both deposits still there")
end

-- Scenario: a donor's second deposit of the same amount is its own row (not swallowed)
do
  local t1, t2 = DAY0 + 20 * HOUR + 3 * MIN, DAY0 + 20 * HOUR + 43 * MIN
  local deps, rows = newDeps()
  UC.RecordBankDonation(deps, { copper = 10000, at = t1 }, { name = "Emerelle Nandalee" })
  UC.RecordBankDonation(deps, { copper = 10000, at = t2 }, { name = "Emerelle Nandalee" })
  assert_eq(#live(rows()), 2, "two deposits 40 min apart are two rows")
  local _, changed = UC.RecordBankDonation(deps, { copper = 10000, at = t2 }, { name = "Emerelle Nandalee" })
  assert_eq(changed, false, "the same deposit reported twice is still one row")
  assert_eq(#live(rows()), 2, "still two rows")

  -- Import first (hour-rounded row), then the donor reports twice.
  local deps2, rows2 = newDeps()
  local now = DAY0 + 22 * HOUR
  local lines = { lineAt(t1, now, "Emerelle Nandalee", 10000), lineAt(t2, now, "Emerelle Nandalee", 10000) }
  UC.ImportBankLog(deps2, lines, officer, now)
  assert_eq(#live(rows2()), 2, "import made two rows")
  UC.RecordBankDonation(deps2, { copper = 10000, at = t1 }, { name = "Emerelle Nandalee" })
  UC.RecordBankDonation(deps2, { copper = 10000, at = t2 }, { name = "Emerelle Nandalee" })
  assert_eq(#live(rows2()), 2, "self-reports merge into the two imported rows")
end

-- Scenario: rows of another event are not matched or removed
do
  local other = row("old", "guildbank", "Jane Doe", 500, DAY0 + 1 * HOUR)
  other.eventId = "e0"
  local deps, rows = newDeps({ other })
  local at = DAY0 + 1 * HOUR + 20 * MIN
  local _, changed = UC.RecordBankDonation(deps, { copper = 500, at = at }, { name = "Jane Doe" })
  assert_eq(changed, true, "a new deposit is not swallowed by an old campaign's row")
  assert_eq(#rows(), 2, "both rows")
  local now = DAY0 + 3 * HOUR
  local lines = { { type = "deposit", name = "Jane Doe", copper = 500, hours = 2 }, { type = "deposit", name = "Zed", copper = 1, hours = 40 } }
  local deps2, rows2 = newDeps({ other })
  UC.CleanupGuildBankDuplicates(deps2, officer, { now = now + 40 * HOUR, lines = lines })
  assert_eq(rows2()[1].copper, 500, "old campaign's row is not removed")
end

-- Scenario: only officers can send a removal (copper 0) over the mesh
do
  local deps, rows = newDeps({ row("g1", "guildbank", "Jane Doe", 500, DAY0 + HOUR) })
  local removal = row("g1", "guildbank", "Jane Doe", 0, DAY0 + 5 * HOUR)
  removal.detail = Ledger.TOMBSTONE_DETAIL
  UC.MergeRemoteLedger(deps, { removal }, "Plain Member", 9)
  assert_eq(rows()[1].copper, 500, "member cannot remove a donation")
  UC.MergeRemoteLedger(deps, { removal }, "Some Officer", 1)
  assert_eq(rows()[1].copper, 0, "officer removal is accepted")
  assert_eq(#live(rows()), 0, "and hidden")
end

-- Scenario: a plain zero-copper row is not a tombstone; the more precise keeper time is broadcast
do
  local plain = row("z", "guildbank", "Jane Doe", 0, DAY0)
  assert_eq(Ledger.IsTombstone(plain), false, "no marker, no tombstone")
  assert_eq(#live({ plain }), 1, "still visible")
  local rows = { row("f", "guildbank", "Jane Doe", 500, DAY0 + HOUR), row("p", "guildbank", "Jane Doe", 500, DAY0 + HOUR + 12 * MIN) }
  local deps, _, sent = newDeps(rows)
  UC.CleanupGuildBankDuplicates(deps, officer, { now = DAY0 + 2 * DAY })
  local ids = {}
  for _, r in ipairs(sent) do
    ids[r.id] = r
  end
  assert_eq(ids.p ~= nil and ids.p.copper, 0, "tombstone broadcast")
  assert_eq(ids.f ~= nil and ids.f.at, DAY0 + HOUR + 12 * MIN, "keeper with the precise time broadcast")
  -- Two exact self-reported deposits are never merged.
  local two = { row("x", "guildbank", "Jane Doe", 500, DAY0 + HOUR + 5 * MIN), row("y", "guildbank", "Jane Doe", 500, DAY0 + HOUR + 45 * MIN) }
  assert_eq(Ledger.DedupeGuildBank(two, DAY0 + DAY).removed, 0, "two precise rows stay")
end

if failed > 0 then
  io.stderr:write(string.format("%d test(s) failed\n", failed))
  os.exit(1)
end
print("guildbank dedupe tests passed")

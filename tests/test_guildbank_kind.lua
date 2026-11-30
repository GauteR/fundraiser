-- Pure Lua tests for the guildbank ledger kind, its deterministic id and the permission matrix.
-- Style: Given / When / Then scenarios.
local root = arg and arg[0] and arg[0]:match("(.+)[/\\]") or "."
local repo = root .. "/.."

Fundraiser = { Config = { DEFAULT_MIN_ADMIN_RANK = 1 } }
dofile(repo .. "/fundraiser/Domain/Rank.lua")
dofile(repo .. "/fundraiser/Domain/Roles.lua")
dofile(repo .. "/fundraiser/Domain/Ledger.lua")

local Ledger = Fundraiser.Domain.Ledger
local Roles = Fundraiser.Domain.Roles
local failed = 0

local function assert_eq(a, b, msg)
  if a ~= b then
    failed = failed + 1
    io.stderr:write(string.format("FAIL: %s (%s ~= %s)\n", msg or "assert_eq", tostring(a), tostring(b)))
  end
end

local HOUR = 3600
local event = { id = "e1", name = "Fund" }

-- Scenario: guildbank is a valid ledger kind, unknown kinds are still rejected
do
  local row = Ledger.CreateEntry({ kind = "guildbank", name = "Jane Doe", copper = 500, eventId = "e1", at = 10 })
  assert_eq(row ~= nil and row.kind, "guildbank", "guildbank kind accepted")
  local bad, err = Ledger.CreateEntry({ kind = "bank", name = "Jane Doe", copper = 500, eventId = "e1", at = 10 })
  assert_eq(bad, nil, "unknown kind rejected")
  assert_eq(err, "bad_kind", "bad_kind reason")
end

-- Scenario: the id is deterministic per donor, amount and hour
do
  local at = 100 * HOUR + 120
  local id = Ledger.GuildBankId("Jane Doe", 500, at)
  assert_eq(id, "guildbank:jane doe:500:100", "id shape: normalised donor, copper, hour bucket")
  assert_eq(Ledger.GuildBankId("jane  doe-Realm", 500, at + 1000), id, "same donor/amount/hour gives the same id")
  assert_eq(Ledger.GuildBankId("Jane Doe", 500, at + HOUR) ~= id, true, "next hour differs")
  assert_eq(Ledger.GuildBankId("Jane Doe", 501, at) ~= id, true, "other amount differs")
  assert_eq(Ledger.GuildBankId("", 500, at), nil, "empty donor has no id")
end

-- Scenario: a donor row and an officer row for the same deposit merge into one
do
  local at = 100 * HOUR + 30
  local id = Ledger.GuildBankId("Jane Doe", 500, at)
  local donor = Ledger.CreateEntry({ id = id, kind = "guildbank", name = "Jane Doe", copper = 500, eventId = "e1", at = at })
  local officer = Ledger.CreateEntry({ id = id, kind = "guildbank", name = "Jane Doe", copper = 500, eventId = "e1", at = 100 * HOUR })
  local merged = Ledger.Merge({ donor }, { officer })
  assert_eq(#merged, 1, "one row after merge")
  assert_eq(Ledger.TotalCopper(merged), 500, "deposit counted once")
end

-- Scenario: permission matrix for self-reported rows
do
  local row = { kind = "guildbank", name = "Jane Doe", copper = 500 }
  assert_eq(Roles.CanSelfReport(event, "Jane Doe", "Jane Doe"), true, "donor may report own deposit")
  assert_eq(Roles.CanSelfReport(event, "Jane Doe-Realm", "jane doe"), true, "names compare normalised")
  assert_eq(Roles.CanSelfReport(event, "Jane Doe", "Other Person"), false, "not for someone else")
  assert_eq(Roles.CanSelfReport(nil, "Jane Doe", "Jane Doe"), false, "needs an event")
  assert_eq(Roles.CanAcceptLedgerFrom(event, "Jane Doe", 9, row), true, "sender equals donor: accepted")
  assert_eq(Roles.CanAcceptLedgerFrom(event, "Other Person", 9, row), false, "member sending someone else's row: rejected")
  assert_eq(Roles.CanAcceptLedgerFrom(event, "Other Person", 1, row), true, "officer: accepted")
  assert_eq(Roles.CanAcceptLedgerFrom(event, "Jane Doe", 9, { kind = "manual", name = "Jane Doe" }), false, "member manual row: rejected")
  assert_eq(Roles.CanAcceptLedgerFrom(event, "Jane Doe", 9, nil), false, "member without a row: rejected")
  assert_eq(Roles.CanAcceptLedgerFrom(event, "Peer", 1, nil), true, "officer without a row: accepted")
  assert_eq(Roles.CanAcceptLedgerFrom(nil, "Jane Doe", 1, row), false, "no event: rejected")
end

if failed > 0 then
  io.stderr:write(string.format("%d test(s) failed\n", failed))
  os.exit(1)
end
print("guildbank kind tests passed")

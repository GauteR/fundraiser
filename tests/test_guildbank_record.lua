-- Pure Lua tests for recording the donor's own guild bank deposit.
-- Style: Given / When / Then scenarios.
local root = arg and arg[0] and arg[0]:match("(.+)[/\\]") or "."
local repo = root .. "/.."

dofile(repo .. "/fundraiser/Config.lua")
dofile(repo .. "/fundraiser/Domain/Event.lua")
dofile(repo .. "/fundraiser/Domain/Rank.lua")
dofile(repo .. "/fundraiser/Domain/Roles.lua")
dofile(repo .. "/fundraiser/Domain/Ledger.lua")
dofile(repo .. "/fundraiser/Application/UseCases.lua")
dofile(repo .. "/fundraiser/Adapters/GuildBank.lua")

local UC = Fundraiser.Application.UseCases
local GuildBank = Fundraiser.Adapters.GuildBank
local failed = 0

local function assert_eq(a, b, msg)
  if a ~= b then
    failed = failed + 1
    io.stderr:write(string.format("FAIL: %s (%s ~= %s)\n", msg or "assert_eq", tostring(a), tostring(b)))
  end
end

local HOUR = 3600
local event = { id = "e1", name = "Fund", publishedAt = 1000 }

local function newDeps(ev)
  local store, sent = {}, {}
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

-- Scenario: a donor's own deposit becomes a guildbank row and is broadcast
do
  local deps, rows, sent = newDeps(event)
  local at = 50 * HOUR + 10
  local row, changed = UC.RecordBankDonation(deps, { copper = 12345, at = at }, { name = "Jane Doe" })
  assert_eq(row ~= nil and row.kind, "guildbank", "row kind")
  assert_eq(row.name, "Jane Doe", "donor is the acting player")
  assert_eq(row.copper, 12345, "amount")
  assert_eq(row.eventId, "e1", "stamped with the active event")
  assert_eq(row.id, "guildbank:jane doe:12345:50", "deterministic id")
  assert_eq(changed, true, "changed")
  assert_eq(#rows(), 1, "stored")
  assert_eq(#sent, 1, "broadcast")
end

-- Scenario: the same deposit seen twice is stored once
do
  local deps, rows, sent = newDeps(event)
  local at = 50 * HOUR + 10
  UC.RecordBankDonation(deps, { copper = 500, at = at }, { name = "Jane Doe" })
  local _, changed = UC.RecordBankDonation(deps, { copper = 500, at = at }, { name = "Jane Doe" })
  assert_eq(changed, false, "second report changes nothing")
  assert_eq(#rows(), 1, "still one row")
  assert_eq(#sent, 1, "not rebroadcast")
end

-- Scenario: rejected input
do
  local deps = newDeps(event)
  local at = 50 * HOUR
  assert_eq(select(2, UC.RecordBankDonation(deps, { copper = 0, at = at }, { name = "Jane Doe" })), "bad_copper", "zero amount")
  assert_eq(select(2, UC.RecordBankDonation(deps, { copper = -5, at = at }, { name = "Jane Doe" })), "bad_copper", "negative amount")
  assert_eq(select(2, UC.RecordBankDonation(deps, { copper = 5, at = at }, { name = "" })), "no_player", "no player name")
  assert_eq(select(2, UC.RecordBankDonation(deps, { copper = 5, at = at }, nil)), "no_player", "no actor")
  assert_eq(select(2, UC.RecordBankDonation(deps, { copper = 5, at = 999 }, { name = "Jane Doe" })), "before_event", "before the event was published")
  local none = newDeps(nil)
  assert_eq(select(2, UC.RecordBankDonation(none, { copper = 5, at = at }, { name = "Jane Doe" })), "no_event", "no active event")
end

-- Scenario: an event without a publish time accepts any deposit time
do
  local deps = newDeps({ id = "e2", name = "Old" })
  local row = UC.RecordBankDonation(deps, { copper = 5, at = 10 }, { name = "Jane Doe" })
  assert_eq(row ~= nil, true, "no publishedAt: accepted")
end

-- Scenario: the adapter turns a hooked deposit amount into a recordable amount
do
  assert_eq(GuildBank.ParseAmount(2500), 2500, "number")
  assert_eq(GuildBank.ParseAmount("2500"), 2500, "numeric string")
  assert_eq(GuildBank.ParseAmount(0), nil, "zero")
  assert_eq(GuildBank.ParseAmount(-1), nil, "negative")
  assert_eq(GuildBank.ParseAmount(nil), nil, "nil")
  assert_eq(GuildBank.ParseAmount("abc"), nil, "garbage")
  assert_eq(GuildBank.ParseAmount(12.7), 12, "fractions floor")
end

if failed > 0 then
  io.stderr:write(string.format("%d test(s) failed\n", failed))
  os.exit(1)
end
print("guildbank record tests passed")

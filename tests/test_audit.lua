-- Pure Lua tests for the local audit log (domain + Store hooks).
-- Style: Given / When / Then scenarios.
local root = arg and arg[0] and arg[0]:match("(.+)[/\\]") or "."
local repo = root .. "/.."

dofile(repo .. "/fundraiser/Config.lua")
dofile(repo .. "/fundraiser/Domain/Audit.lua")
dofile(repo .. "/fundraiser/Domain/Settings.lua")
dofile(repo .. "/fundraiser/Domain/Ledger.lua")
dofile(repo .. "/fundraiser/Domain/GuildDb.lua")
dofile(repo .. "/fundraiser/Adapters/Store.lua")
dofile(repo .. "/fundraiser/Adapters/Audit.lua")

local failed = 0

local function assert_eq(a, b, msg)
  if a ~= b then
    failed = failed + 1
    io.stderr:write(string.format("FAIL: %s (%s ~= %s)\n", msg or "assert_eq", tostring(a), tostring(b)))
  end
end

local A = Fundraiser.Domain.Audit
local Store = Fundraiser.Adapters.Store

-- Scenario: entries are validated and the list is capped, dropping the oldest
do
  assert_eq(select(2, A.CreateEntry("NOPE", "", "x", 1)), "bad_action", "unknown action refused")
  local list = {}
  for i = 1, 5 do
    A.Append(list, A.CreateEntry("RESET", "n" .. i, "Officer", i), 3)
  end
  assert_eq(#list, 3, "cap: kept 3")
  assert_eq(list[1].detail, "n3", "cap: oldest dropped")
  local newest = A.NewestFirst(list)
  assert_eq(newest[1].detail, "n5", "newest first")
  assert_eq(list[1].detail, "n3", "newest first: input untouched")
end

-- Scenario: when the log is full, sync noise is dropped before edits and deletes
do
  local list = {}
  A.Append(list, A.CreateEntry("LEDGER_DELETE", "keep", "O", 1), 3)
  A.Append(list, A.CreateEntry("SNAPSHOT_SENT", "noise", "O", 2), 3)
  A.Append(list, A.CreateEntry("RESET", "keep2", "O", 3), 3)
  A.Append(list, A.CreateEntry("SYNC_RECEIVED", "noise2", "O", 4), 3)
  assert_eq(#list, 3, "cap respected")
  assert_eq(list[1].action, "LEDGER_DELETE", "the delete is kept")
  assert_eq(list[2].action, "RESET", "the reset is kept")
  assert_eq(list[3].action, "SYNC_RECEIVED", "the newest line is kept")
  -- With no noise at all the oldest line goes, as before.
  local plain = {}
  for i = 1, 4 do
    A.Append(plain, A.CreateEntry("RESET", "n" .. i, "O", i), 3)
  end
  assert_eq(plain[1].detail, "n2", "no noise: oldest dropped")
end

-- Scenario: ledger row descriptions for the audit
do
  local row = { name = "Donor", kind = "manual", copper = 50000, detail = "note" }
  assert_eq(A.DescribeRow(row), "Donor 5g 0s 0c (manual) note", "describe a row")
  local after = { name = "Donor", kind = "manual", copper = 20000, detail = "note" }
  assert_eq(A.DescribeChange(row, after), "Donor (manual): amount 5g 0s 0c -> 2g 0s 0c", "amount change")
  after.name, after.detail = "Other", "x"
  assert_eq(A.DescribeChange(row, after), "Donor (manual): name Donor -> Other; amount 5g 0s 0c -> 2g 0s 0c; note 'note' -> 'x'", "all changes")
  assert_eq(A.DescribeChange(row, row), "Donor (manual): no change", "no change")
  assert_eq(A.CreateEntry("LEDGER_DELETE", "x", "Officer", 1) ~= nil, true, "delete is a known action")
  assert_eq(A.CreateEntry("LEDGER_EDIT", "x", "Officer", 1) ~= nil, true, "edit is a known action")
end

-- Scenario: Store hooks log resets, settings and events, and the audit survives a reset
do
  _G.FundraiserDB = nil
  Fundraiser.Adapters.Roster = { GetPlayerName = function() return "Officer-Realm" end }
  Store:Load()
  Store:SetEvent({ id = "ev1", revision = 1, publisher = "Officer-Realm" })
  Store:SetEvent({ id = "ev1", revision = 1, publisher = "Officer-Realm" })
  assert_eq(#Store:GetAudit(), 1, "event: logged once, unchanged event not logged again")
  assert_eq(Store:GetAudit()[1].action, "EVENT_SET", "event: action")
  assert_eq(Store:GetAudit()[1].actor, "Officer-Realm", "event: actor from roster")

  Store:SetSettings({ defaultMinAdminRank = 3, backupOnly = true })
  local last = Store:GetAudit()[#Store:GetAudit()]
  assert_eq(last.action, "SETTINGS", "settings: logged")
  Store:SetSettings({ defaultMinAdminRank = 3, backupOnly = true })
  assert_eq(Store:GetAudit()[#Store:GetAudit()], last, "settings: no change, no entry")

  local before = #Store:GetAudit()
  Store:ApplyResetScope("all")
  assert_eq(#Store:GetAudit(), before + 1, "reset all: audit kept and the reset itself logged")
  assert_eq(Store:GetAudit()[#Store:GetAudit()].action, "RESET", "reset: action")

  Store:ClearAudit()
  assert_eq(#Store:GetAudit(), 0, "clear: empty")
end

-- Scenario: Config.AUDIT off logs nothing
do
  Fundraiser.Config.AUDIT = false
  local n = #Store:GetAudit()
  Fundraiser.Adapters.Audit.Log("RESET", "x")
  assert_eq(#Store:GetAudit(), n, "audit off: nothing logged")
  Fundraiser.Config.AUDIT = true
end

if failed > 0 then
  io.stderr:write(string.format("%d test(s) failed\n", failed))
  os.exit(1)
end
print("test_audit: ok")

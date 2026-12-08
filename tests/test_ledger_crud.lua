-- Pure Lua tests for editing and deleting ledger rows.
-- Style: Given / When / Then scenarios.
local root = arg and arg[0] and arg[0]:match("(.+)[/\\]") or "."
local repo = root .. "/.."

dofile(repo .. "/fundraiser/Config.lua")
dofile(repo .. "/fundraiser/Domain/Rank.lua")
dofile(repo .. "/fundraiser/Domain/Event.lua")
dofile(repo .. "/fundraiser/Domain/Roles.lua")
dofile(repo .. "/fundraiser/Domain/Ledger.lua")
dofile(repo .. "/fundraiser/Domain/Audit.lua")
dofile(repo .. "/fundraiser/Application/UseCases.lua")

local failed = 0

local function assert_eq(a, b, msg)
  if a ~= b then
    failed = failed + 1
    io.stderr:write(string.format("FAIL: %s (%s ~= %s)\n", msg or "assert_eq", tostring(a), tostring(b)))
  end
end

local UC = Fundraiser.Application.UseCases
local Ledger = Fundraiser.Domain.Ledger
local event = { id = "ev1", name = "Raid funds", revision = 1 }

local function makeRow(id, kind, name, copper, at)
  return { id = id, kind = kind, name = name, detail = "", copper = copper, eventId = "ev1", at = at }
end

local function makeDeps(rows)
  local state = { rows = rows, sent = {}, audit = {} }
  state.deps = {
    getEvent = function()
      return event
    end,
    getContributions = function()
      return state.rows
    end,
    setContributions = function(list)
      state.rows = list
    end,
    broadcastLedgerEntry = function(entry)
      state.sent[#state.sent + 1] = entry
    end,
    audit = function(action, detail)
      state.audit[#state.audit + 1] = { action = action, detail = detail }
    end,
  }
  return state
end

local officer = { name = "Officer-Realm", rankIndex = 0, now = 1000 }

-- Scenario: an edit wins the merge against the original, also in the same second
do
  local rows = { makeRow("manual:a:1", "manual", "Alice", 100, 1000) }
  local r = Ledger.EditEntry(rows, "manual:a:1", { copper = 250, detail = "fixed" }, 1000)
  assert_eq(r.entry.copper, 250, "edit: copper changed")
  assert_eq(r.entry.detail, "fixed", "edit: note changed")
  assert_eq(r.entry.name, "Alice", "edit: omitted name kept")
  assert_eq(r.entry.at, 1001, "edit: at bumped past the original when made in the same second")
  assert_eq(rows[1].copper, 100, "edit: input list untouched")
  local merged = Ledger.Merge(rows, { r.entry })
  assert_eq(#merged, 1, "merge: same id stays one row")
  assert_eq(merged[1].copper, 250, "merge: edited row wins")
  -- A second edit in the same second still wins over the first edit.
  local r2 = Ledger.EditEntry(r.entries, "manual:a:1", { copper = 300 }, 1000)
  assert_eq(r2.entry.at, 1002, "edit twice: at keeps increasing")
  assert_eq(Ledger.Merge(r.entries, { r2.entry })[1].copper, 300, "edit twice: latest wins")
end

-- Scenario: edit validation
do
  local rows = {
    makeRow("manual:a:1", "manual", "Alice", 100, 1000),
    makeRow("old:1", "mail", "Bob", 50, 900),
  }
  rows[3] = { id = "gone", kind = "manual", name = "X", detail = Ledger.TOMBSTONE_DETAIL, copper = 0, eventId = "ev1", at = 800 }
  assert_eq(select(2, Ledger.EditEntry(rows, "nope", {}, 2000)), "not_found", "edit: unknown id")
  assert_eq(select(2, Ledger.EditEntry(rows, "gone", { copper = 5 }, 2000)), "not_found", "edit: tombstone")
  assert_eq(select(2, Ledger.EditEntry(rows, "old:1", { copper = 5 }, 2000)), "not_editable", "edit: legacy kind")
  rows[4] = makeRow("guildbank:x:1:1", "guildbank", "Gb", 70, 700)
  assert_eq(select(2, Ledger.EditEntry(rows, "guildbank:x:1:1", { copper = 5 }, 2000)), "not_editable", "edit: bank rows keep their deposit time")
  assert_eq(select(2, Ledger.EditEntry(rows, "manual:a:1", { copper = 0 }, 2000)), "bad_copper", "edit: zero amount")
  assert_eq(select(2, Ledger.EditEntry(rows, "manual:a:1", { name = "  " }, 2000)), "bad_name", "edit: empty name")
  assert_eq(select(2, Ledger.EditEntry(rows, "manual:a:1", { detail = Ledger.TOMBSTONE_DETAIL }, 2000)), "bad_detail", "edit: marker note")
end

-- Scenario: delete makes a tombstone that hides the row and wins the merge
do
  local rows = { makeRow("manual:a:1", "manual", "Alice", 100, 1000) }
  local r = Ledger.RemoveEntry(rows, "manual:a:1", 1000)
  assert_eq(Ledger.IsTombstone(r.entry), true, "delete: tombstone")
  assert_eq(r.entry.at, 1001, "delete: newer than the row")
  assert_eq(#Ledger.FilterByEvent(r.entries, "ev1"), 0, "delete: hidden from the view")
  local merged = Ledger.Merge(rows, { r.entry })
  assert_eq(Ledger.IsTombstone(merged[1]), true, "delete: tombstone wins the merge")
  assert_eq(select(2, Ledger.RemoveEntry(r.entries, "manual:a:1", 2000)), "not_found", "delete: twice")
end

-- Scenario: use cases check permission, event and store + broadcast
do
  local s = makeDeps({ makeRow("manual:a:1", "manual", "Alice", 100, 1000) })
  local row, err = UC.EditLedgerEntry(s.deps, officer, "manual:a:1", { copper = 500 })
  assert_eq(err, nil, "uc edit: no error")
  assert_eq(s.rows[1].copper, 500, "uc edit: stored")
  assert_eq(#s.sent, 1, "uc edit: broadcast once")
  assert_eq(s.sent[1].id, row.id, "uc edit: broadcast row")

  assert_eq(#s.audit, 1, "uc edit: audited once")
  assert_eq(s.audit[1].action, "LEDGER_EDIT", "uc edit: audit action")
  assert_eq(s.audit[1].detail, "Alice (manual): amount 0g 1s 0c -> 0g 5s 0c", "uc edit: before and after in the audit")

  local removed = UC.DeleteLedgerEntry(s.deps, officer, "manual:a:1")
  assert_eq(#s.audit, 2, "uc delete: audited")
  assert_eq(s.audit[2].action, "LEDGER_DELETE", "uc delete: audit action")
  assert_eq(s.audit[2].detail, "Alice 0g 5s 0c (manual)", "uc delete: the removed row in the audit")
  assert_eq(Ledger.IsTombstone(removed), true, "uc delete: tombstone returned")
  assert_eq(Ledger.IsTombstone(s.rows[1]), true, "uc delete: stored")
  assert_eq(#s.sent, 2, "uc delete: broadcast")

  local noRank = makeDeps({ makeRow("manual:a:1", "manual", "Alice", 100, 1000) })
  local saved = Fundraiser.Config.DEFAULT_MIN_ADMIN_RANK
  Fundraiser.Config.DEFAULT_MIN_ADMIN_RANK = 1
  local _, e1 = UC.EditLedgerEntry(noRank.deps, { name = "Member", rankIndex = 5, now = 2000 }, "manual:a:1", { copper = 9 })
  local _, e2 = UC.DeleteLedgerEntry(noRank.deps, { name = "Member", rankIndex = 5, now = 2000 }, "manual:a:1")
  Fundraiser.Config.DEFAULT_MIN_ADMIN_RANK = saved
  assert_eq(e1, "not_allowed", "uc edit: member refused")
  assert_eq(e2, "not_allowed", "uc delete: member refused")
  assert_eq(noRank.rows[1].copper, 100, "uc: refused call changes nothing")
  assert_eq(#noRank.audit, 0, "uc: refused call is not audited")
  assert_eq(#noRank.sent, 0, "uc: refused call broadcasts nothing")

  local other = makeDeps({ { id = "x", kind = "manual", name = "Z", detail = "", copper = 5, eventId = "old-event", at = 10 } })
  local _, e3 = UC.DeleteLedgerEntry(other.deps, officer, "x")
  assert_eq(e3, "not_active_event", "uc delete: row of another event refused")
  assert_eq(other.rows[1].copper, 5, "uc delete: other event row untouched")
end

-- Scenario: a remote edit that changes only the name is stored (count and sum stay the same)
do
  local s = makeDeps({ makeRow("manual:a:1", "manual", "Alice", 100, 1000) })
  s.deps.getResetEpoch = function()
    return 0
  end
  local edited = Ledger.EditEntry(s.rows, "manual:a:1", { name = "Bob" }, 2000).entry
  local _, changed = UC.MergeRemoteLedger(s.deps, { edited }, "Officer-Realm", 0)
  assert_eq(changed, true, "remote name-only edit counts as a change")
  assert_eq(s.rows[1].name, "Bob", "remote name-only edit is stored")
  local _, again = UC.MergeRemoteLedger(s.deps, { edited }, "Officer-Realm", 0)
  assert_eq(again, false, "the same row again is no change")
end

if failed > 0 then
  io.stderr:write(string.format("%d test(s) failed\n", failed))
  os.exit(1)
end
print("test_ledger_crud: ok")

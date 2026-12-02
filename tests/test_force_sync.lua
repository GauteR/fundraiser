-- Pure Lua tests for officer force-sync and the remote-event staleness guard.
-- Style: Given / When / Then scenarios.
local root = arg and arg[0] and arg[0]:match("(.+)[/\\]") or "."
local repo = root .. "/.."

dofile(repo .. "/fundraiser/Config.lua")
dofile(repo .. "/fundraiser/Domain/Rank.lua")
dofile(repo .. "/fundraiser/Domain/Event.lua")
dofile(repo .. "/fundraiser/Domain/Roles.lua")
dofile(repo .. "/fundraiser/Application/UseCases.lua")

local failed = 0

local function assert_eq(a, b, msg)
  if a ~= b then
    failed = failed + 1
    io.stderr:write(string.format("FAIL: %s (%s ~= %s)\n", msg or "assert_eq", tostring(a), tostring(b)))
  end
end

local UC = Fundraiser.Application.UseCases
local Event = Fundraiser.Domain.Event
local minRank = Fundraiser.Domain.Roles.GetMinAdminRank()

local function makeEvent(name, publishedAt)
  return Event.Create({ name = name, goalCopper = 10000, intervalSeconds = 3600, minAdminRank = minRank, revision = 1, publishedAt = publishedAt, publisher = "Officer" })
end

local function makeDeps(event, opts)
  opts = opts or {}
  local calls = {}
  local deps = {
    isOptionEnabled = function()
      return opts.enabled ~= false
    end,
    getEvent = function()
      return event
    end,
    state = {},
    broadcastEvent = function()
      calls[#calls + 1] = "event"
      return opts.sendOk ~= false
    end,
    broadcastDigest = function()
      calls[#calls + 1] = "digest"
    end,
    broadcastLedgerSnapshot = function()
      calls[#calls + 1] = "snapshot"
    end,
  }
  return deps, calls
end

-- Scenario: officer syncs the active campaign
do
  local deps, calls = makeDeps(makeEvent("Raid Fund", 100))
  local event, err = UC.ForceSyncCampaign(deps, { rankIndex = minRank, now = 1000 })
  assert_eq(err, nil, "officer sync: no error")
  assert_eq(event ~= nil, true, "officer sync: returns event")
  assert_eq(table.concat(calls, ","), "event,digest,snapshot", "event is sent before ledger")
end

-- Scenario: rejected cases send nothing
do
  local deps, calls = makeDeps(makeEvent("Raid Fund", 100))
  local _, err = UC.ForceSyncCampaign(deps, { rankIndex = minRank + 1, now = 1000 })
  assert_eq(err, "not_admin", "non-officer is refused")
  deps, calls = makeDeps(nil)
  _, err = UC.ForceSyncCampaign(deps, { rankIndex = minRank, now = 1000 })
  assert_eq(err, "no_event", "no event is refused")
  deps, calls = makeDeps(makeEvent("Raid Fund", 100), { enabled = false })
  _, err = UC.ForceSyncCampaign(deps, { rankIndex = minRank, now = 1000 })
  assert_eq(err, "disabled", "flag off is refused")
  assert_eq(#calls, 0, "refused syncs send nothing")
end

-- Scenario: cooldown and failed send
do
  local deps, calls = makeDeps(makeEvent("Raid Fund", 100))
  UC.ForceSyncCampaign(deps, { rankIndex = minRank, now = 1000 })
  local _, err = UC.ForceSyncCampaign(deps, { rankIndex = minRank, now = 1000 + UC.FORCE_SYNC_COOLDOWN - 1 })
  assert_eq(err, "cooldown", "second click inside cooldown is refused")
  assert_eq(#calls, 3, "cooldown sends nothing extra")
  local ok = UC.ForceSyncCampaign(deps, { rankIndex = minRank, now = 1000 + UC.FORCE_SYNC_COOLDOWN })
  assert_eq(ok ~= nil, true, "sync allowed after cooldown")

  deps, calls = makeDeps(makeEvent("Raid Fund", 100), { sendOk = false })
  _, err = UC.ForceSyncCampaign(deps, { rankIndex = minRank, now = 1000 })
  assert_eq(err, "send_failed", "failed event send is reported")
  assert_eq(#calls, 1, "no digest/snapshot after failed event send")
  assert_eq(deps.state.lastForceSyncAt, nil, "failed send does not start cooldown")
end

-- Scenario: remote event with a different id
do
  local function acceptDeps(current)
    local archived = 0
    return {
      getEvent = function()
        return current
      end,
      getArchives = function()
        return {}
      end,
      archiveEvent = function()
        archived = archived + 1
      end,
      setEvent = function(e)
        current = e
      end,
    }, function()
      return archived, current
    end
  end
  local newer = makeEvent("Newer", 2000)
  local older = makeEvent("Older", 1000)

  local deps, state = acceptDeps(newer)
  local accepted, err = UC.AcceptRemoteEvent(deps, older, minRank)
  assert_eq(accepted, nil, "older campaign does not replace newer")
  assert_eq(err, "stale", "older campaign is stale")
  local archived, current = state()
  assert_eq(archived, 0, "stale campaign does not archive current")
  assert_eq(current.id, newer.id, "current campaign is kept")

  deps, state = acceptDeps(older)
  accepted, err = UC.AcceptRemoteEvent(deps, newer, minRank)
  assert_eq(err, nil, "newer campaign is accepted")
  archived, current = state()
  assert_eq(archived, 1, "newer campaign archives the old one")
  assert_eq(current.id, newer.id, "newer campaign becomes current")
end

if failed > 0 then
  io.stderr:write(failed .. " failure(s)\n")
  os.exit(1)
end
print("test_force_sync: ok")

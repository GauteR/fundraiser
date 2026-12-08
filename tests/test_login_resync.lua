-- Pure Lua tests for the login resync schedule and the snapshot throttle.
-- Style: Given / When / Then scenarios.
local root = arg and arg[0] and arg[0]:match("(.+)[/\\]") or "."
local repo = root .. "/.."

dofile(repo .. "/fundraiser/Config.lua")
dofile(repo .. "/fundraiser/Adapters/ThinGuildSync.lua")

local failed = 0

local function assert_eq(a, b, msg)
  if a ~= b then
    failed = failed + 1
    io.stderr:write(string.format("FAIL: %s (%s ~= %s)\n", msg or "assert_eq", tostring(a), tostring(b)))
  end
end

local Sync = Fundraiser.Adapters.ThinGuildSync

-- Scenario: retries run even when a campaign is known (LOGIN_RESYNC on)
do
  assert_eq(Fundraiser.Config.LOGIN_RESYNC, true, "flag defaults on")
  assert_eq(Sync.ShouldRetry({ LOGIN_RESYNC = true }, true), true, "on: retry with event")
  assert_eq(Sync.ShouldRetry({ LOGIN_RESYNC = true }, false), true, "on: retry without event")
end

-- Scenario: flag off keeps the old behaviour (retry only while there is no campaign)
do
  assert_eq(Sync.ShouldRetry({ LOGIN_RESYNC = false }, true), false, "off: no retry with event")
  assert_eq(Sync.ShouldRetry({ LOGIN_RESYNC = false }, false), true, "off: retry without event")
  assert_eq(Sync.ShouldRetry({}, true), false, "missing flag: old behaviour")
end

-- Scenario: retries are scheduled after the first handshake
do
  local d = Sync.RetryDelays()
  assert_eq(#d, 2, "two retries")
  assert_eq(d[1], 15, "first retry")
  assert_eq(d[2], 45, "second retry")
end

-- Scenario: a burst of peer HELLOs cannot make us flood snapshots, but a later retry still works
do
  assert_eq(Sync.SnapshotAllowed(nil, 100), true, "first snapshot allowed")
  assert_eq(Sync.SnapshotAllowed(100, 105), false, "5 s later: throttled")
  assert_eq(Sync.SnapshotAllowed(100, 110), true, "10 s later: allowed")
  assert_eq(Sync.SNAPSHOT_MIN_INTERVAL < Sync.RetryDelays()[1], true, "throttle shorter than the first retry")
end

if failed > 0 then
  io.stderr:write(string.format("%d test(s) failed\n", failed))
  os.exit(1)
end
print("test_login_resync: ok")

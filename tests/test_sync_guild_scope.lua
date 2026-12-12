-- Pure Lua tests: the sync never sends or accepts another guild's campaign on the guild channel.
-- Style: Given / When / Then scenarios.
local root = arg and arg[0] and arg[0]:match("(.+)[/\\]") or "."
local repo = root .. "/.."

dofile(repo .. "/fundraiser/Config.lua")
dofile(repo .. "/fundraiser/Application/UseCases.lua")
dofile(repo .. "/fundraiser/Adapters/ThinGuildSync.lua")

local failed = 0
local function assert_eq(a, b, msg)
  if a ~= b then
    failed = failed + 1
    io.stderr:write(string.format("FAIL: %s (%s ~= %s)\n", msg, tostring(a), tostring(b)))
  end
end

local Sync = Fundraiser.Adapters.ThinGuildSync

-- Fakes for the WoW API and the adapters the sync reads.
local live = { inGuild = true, guild = "Main" }
local db = { event = { id = "e1" }, eventGuild = "Main" }
Fundraiser.IsEnabled = function() return true end
Fundraiser.Adapters.Roster = {
  IsInGuild = function() return live.inGuild end,
  GetGuildName = function() return live.guild end,
}
Fundraiser.Adapters.Store = {
  GetEvent = function() return db.event end,
  GetEventGuild = function() return db.eventGuild end,
  SetEventGuild = function(_, n) db.eventGuild = n end,
}
IsInGuild = function() return live.inGuild end
local sent = {}
SendAddonMessage = function(prefix, payload, channel) sent[#sent + 1] = { prefix, payload, channel } end

local function send() sent = {}; return Sync:Send("x"), #sent end

do -- Given the character is in the event's guild, Then the payload goes out on GUILD
  local ok, n = send()
  assert_eq(ok, true, "same guild: sent")
  assert_eq(sent[1][3], "GUILD", "only the guild channel is used")
end
do -- Given an alt in another guild, Then nothing is sent
  live.guild = "Other"
  local ok, n = send()
  assert_eq(ok, false, "other guild: not sent")
  assert_eq(n, 0, "other guild: no message left the client")
end
do -- Given the guild name has not loaded, Then nothing is sent (the login retries cover it)
  live.guild = nil
  local ok = send()
  assert_eq(ok, false, "unknown guild: not sent")
end
do -- Given a guildless alt, Then nothing is sent
  live.inGuild, live.guild = false, nil
  local ok = send()
  assert_eq(ok, false, "guildless: not sent")
end
do -- Given no stored event, Then the handshake may be sent (there is nothing to leak)
  live.inGuild, live.guild = true, "Other"
  db.event = nil
  local ok = send()
  assert_eq(ok, true, "no event: handshake allowed")
  db.event = { id = "e1" }
end
do -- Given the guild flag is off, Then the old behaviour applies
  Fundraiser.Config.SYNC_REQUIRE_GUILD_MATCH = false
  assert_eq((send()), true, "flag off: sent")
  Fundraiser.Config.SYNC_REQUIRE_GUILD_MATCH = true
end

-- Receiving: other channels and other guilds are dropped before decoding.
do
  local decoded = false
  Fundraiser.Adapters.Codec = { Decode = function() decoded = true; return nil end }
  live.inGuild, live.guild = true, "Main"
  Sync:OnAddonMessage("Fundraiser", "m", "WHISPER", "Eve")
  assert_eq(decoded, false, "whisper is ignored")
  Sync:OnAddonMessage("Fundraiser", "m", "PARTY", "Eve")
  assert_eq(decoded, false, "party is ignored")
  live.guild = "Other"
  Sync:OnAddonMessage("Fundraiser", "m", "GUILD", "Eve")
  assert_eq(decoded, false, "other guild's channel is ignored")
  live.guild = "Main"
  Sync:OnAddonMessage("Fundraiser", "m", "GUILD", "Bob")
  assert_eq(decoded, true, "own guild's channel is decoded")
end

if failed > 0 then
  io.stderr:write(string.format("%d test(s) failed\n", failed))
  os.exit(1)
end
print("test_sync_guild_scope: ok")

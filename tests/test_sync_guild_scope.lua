-- Pure Lua tests: the sync only talks on the guild channel, and only once the guild is known.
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
Fundraiser.IsEnabled = function() return true end
Fundraiser.Adapters.Roster = {
  IsInGuild = function() return live.inGuild end,
  GetGuildName = function() return live.guild end,
}
IsInGuild = function() return live.inGuild end
local sent = {}
SendAddonMessage = function(prefix, payload, channel) sent[#sent + 1] = { prefix, payload, channel } end

local function send() sent = {}; return Sync:Send("x"), #sent end

do -- Given the character is in a loaded guild, Then the payload goes out on GUILD only
  local ok = send()
  assert_eq(ok, true, "guilded: sent")
  assert_eq(sent[1][3], "GUILD", "only the guild channel is used")
end
do -- Given the guild name has not loaded, Then nothing is sent (login retries cover it)
  live.guild = nil
  local ok, n = send()
  assert_eq(ok, false, "unknown guild: not sent")
  assert_eq(n, 0, "unknown guild: no message left the client")
end
do -- Given a guildless character, Then nothing is sent
  live.inGuild, live.guild = false, nil
  assert_eq((send()), false, "guildless: not sent")
end
do -- Given the per-guild flag is off, Then the old behaviour applies
  live.inGuild, live.guild = true, nil
  Fundraiser.Config.PER_GUILD_DB = false
  assert_eq((send()), true, "flag off: sent")
  Fundraiser.Config.PER_GUILD_DB = true
end

-- Receiving: other channels are dropped before decoding, and so is everything before the guild is known.
do
  local decoded = false
  Fundraiser.Adapters.Codec = { Decode = function() decoded = true; return nil end }
  live.inGuild, live.guild = true, "Main"
  Sync:OnAddonMessage("Fundraiser", "m", "WHISPER", "Eve")
  assert_eq(decoded, false, "whisper is ignored")
  Sync:OnAddonMessage("Fundraiser", "m", "PARTY", "Eve")
  assert_eq(decoded, false, "party is ignored")
  live.guild = nil
  Sync:OnAddonMessage("Fundraiser", "m", "GUILD", "Eve")
  assert_eq(decoded, false, "nothing is decoded before the guild is known")
  live.guild = "Main"
  Sync:OnAddonMessage("Fundraiser", "m", "GUILD", "Bob")
  assert_eq(decoded, true, "own guild's channel is decoded")
end

if failed > 0 then
  io.stderr:write(string.format("%d test(s) failed\n", failed))
  os.exit(1)
end
print("test_sync_guild_scope: ok")

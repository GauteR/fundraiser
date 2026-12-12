-- Pure Lua tests: FundraiserDB keeps one campaign per guild; alts never see another guild's data.
-- Style: Given / When / Then scenarios.
local root = arg and arg[0] and arg[0]:match("(.+)[/\\]") or "."
local repo = root .. "/.."

dofile(repo .. "/fundraiser/Config.lua")
dofile(repo .. "/fundraiser/Domain/GuildDb.lua")
dofile(repo .. "/fundraiser/Adapters/Store.lua")

local failed = 0
local function assert_eq(a, b, msg)
  if a ~= b then
    failed = failed + 1
    io.stderr:write(string.format("FAIL: %s (%s ~= %s)\n", msg, tostring(a), tostring(b)))
  end
end

local GuildDb = Fundraiser.Domain.GuildDb
local Store = Fundraiser.Adapters.Store

-- Stub Roster: the character currently logged in.
local me = { guild = "Main Guild", realm = "Realm" }
Fundraiser.Adapters.Roster = {
  GetGuildKey = function()
    if not me.guild then return nil end
    return GuildDb.Key(me.guild, me.realm), me.realm
  end,
}
local function login(guild, realm)
  me.guild, me.realm = guild, realm or "Realm"
  Store:InvalidateScope()
end
local function fresh(db)
  _G.FundraiserDB = db
  Store.root, Store.db = nil, nil
  Store:InvalidateScope()
end

do -- Given the main saved a campaign, When a guildless alt logs in, Then it sees nothing and writes nothing
  fresh(nil)
  login("Main Guild")
  Store:SetEvent({ id = "e1", revision = 1 })
  Store:SetContributions({ { id = "r1", copper = 100 } })
  login(nil)
  assert_eq(Store:GetEvent(), nil, "guildless alt: no event")
  assert_eq(#Store:GetContributions(), 0, "guildless alt: no ledger rows")
  Store:SetEvent({ id = "alt-event" })
  login("Main Guild")
  assert_eq(Store:GetEvent().id, "e1", "main: the guildless alt's write was discarded")
end

do -- Given two guilds on one account, Then each keeps its own event and ledger
  fresh(nil)
  login("Guild A")
  Store:SetEvent({ id = "A", revision = 1 })
  Store:SetContributions({ { id = "a1", copper = 5 } })
  login("Guild B")
  assert_eq(Store:GetEvent(), nil, "guild B starts empty")
  Store:SetEvent({ id = "B", revision = 1 })
  login("Guild A")
  assert_eq(Store:GetEvent().id, "A", "guild A keeps its event")
  assert_eq(Store:GetContributions()[1].id, "a1", "guild A keeps its ledger")
  login("Guild B")
  assert_eq(#Store:GetContributions(), 0, "guild B has no rows of guild A")
end

do -- Given the same guild name on another realm, Then it is a different campaign
  fresh(nil)
  login("Same", "Realm1")
  Store:SetEvent({ id = "r1" })
  login("Same", "Realm2")
  assert_eq(Store:GetEvent(), nil, "other realm: separate campaign")
end

do -- Given a guild name that is not loaded yet, Then a scratch scope is used and replaced once known
  fresh(nil)
  login("Main Guild")
  Store:SetEvent({ id = "e1" })
  login(nil)
  Store:SetResetEpoch(9)
  login("Main Guild")
  assert_eq(Store:GetResetEpoch(), 0, "epoch of the scratch scope is not carried over")
  assert_eq(Store:GetEvent().id, "e1", "event is there once the guild is known")
end

do -- Given settings and audit, Then they stay account-wide for every guild
  fresh(nil)
  login("Guild A")
  Store:SetMinimapAngle(42)
  login("Guild B")
  assert_eq(Store:GetMinimapAngle(), 42, "minimap angle is account-wide")
end

do -- Given a legacy single campaign with a recorded guild, Then it moves to that guild even if an alt loads first
  fresh({ event = { id = "old" }, contributions = { { id = "x" } }, resetEpoch = 3, eventGuild = "Main Guild" })
  login("Other Guild")
  assert_eq(Store:GetEvent(), nil, "alt in another guild does not adopt the legacy campaign")
  login("Main Guild")
  assert_eq(Store:GetEvent().id, "old", "main guild owns the legacy campaign")
  assert_eq(Store:GetResetEpoch(), 3, "epoch migrated")
  assert_eq(_G.FundraiserDB.event, nil, "legacy fields removed from the root")
end

do -- Given a legacy campaign without a recorded guild, Then the first guild that loads owns it
  fresh({ event = { id = "old" }, contributions = {} })
  login("First Guild")
  assert_eq(Store:GetEvent().id, "old", "first guild adopts it")
  login("Second Guild")
  assert_eq(Store:GetEvent(), nil, "second guild does not")
end

do -- Given Reset all in one guild, Then the other guild's campaign survives
  fresh(nil)
  login("Guild A")
  Store:SetEvent({ id = "A" })
  login("Guild B")
  Store:SetEvent({ id = "B" })
  Store:ResetAll()
  assert_eq(Store:GetEvent(), nil, "this guild was reset")
  login("Guild A")
  assert_eq(Store:GetEvent().id, "A", "other guild untouched")
end

do -- Given the flag is off, Then the old single shared campaign is used
  fresh(nil)
  Fundraiser.Config.PER_GUILD_DB = false
  login(nil)
  Store:SetEvent({ id = "shared" })
  login("Whatever")
  assert_eq(Store:GetEvent().id, "shared", "flag off: one campaign for everyone")
  Fundraiser.Config.PER_GUILD_DB = true
end

if failed > 0 then
  io.stderr:write(string.format("%d test(s) failed\n", failed))
  os.exit(1)
end
print("test_guild_db: ok")

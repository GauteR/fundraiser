-- Pure Lua tests: the popup and the guild sync wait for a known guild (the store itself is per guild).
local root = arg and arg[0] and arg[0]:match("(.+)[/\\]") or "."
local repo = root .. "/.."

dofile(repo .. "/fundraiser/Config.lua")
dofile(repo .. "/fundraiser/Domain/Rank.lua")
dofile(repo .. "/fundraiser/Domain/Roles.lua")
dofile(repo .. "/fundraiser/Domain/Ledger.lua")
dofile(repo .. "/fundraiser/Domain/Reminder.lua")
dofile(repo .. "/fundraiser/Application/UseCases.lua")

local UC = Fundraiser.Application.UseCases
local failed = 0
local function assert_eq(a, b, msg)
  if a ~= b then
    failed = failed + 1
    io.stderr:write(string.format("FAIL: %s (%s ~= %s)\n", msg, tostring(a), tostring(b)))
  end
end

local event = { id = "e1", goalCopper = 1000000 }
local function deps(o)
  return {
    getEvent = function() return event end,
    getReminderState = function() return {} end,
    getPlayerName = function() return "Alt" end,
    getContributions = function() return {} end,
    isInGuild = function() return o.inGuild end,
    getGuildName = function() return o.guild end,
    perGuildDb = o.perGuildDb and function() return o.perGuildDb() end or nil,
  }
end
local NOW = 1000000

do -- Given a guildless character, Then the popup is suppressed
  assert_eq((UC.ShouldShowReminder(deps({ inGuild = false }), NOW)), false, "guildless: no popup")
end
do -- Given a guilded character, Then the popup shows
  assert_eq((UC.ShouldShowReminder(deps({ inGuild = true, guild = "Main" }), NOW)), true, "guilded: popup")
end
do -- Given the guild name has not loaded yet, Then no popup (the caller retries)
  assert_eq((UC.ShouldShowReminder(deps({ inGuild = true }), NOW)), false, "guild name not loaded: no popup")
end
do -- Given the per-guild flag is off, Then the old behaviour applies
  local o = { inGuild = false, perGuildDb = function() return false end }
  assert_eq((UC.ShouldShowReminder(deps(o), NOW)), true, "flag off: popup")
end

-- GuildScope is shared by the popup and the guild sync.
do
  local scope = function(o) return UC.GuildScope(deps(o)) end
  assert_eq(scope({ inGuild = true, guild = "Main" }), "ok", "scope: guilded")
  assert_eq(scope({ inGuild = false }), "no_guild", "scope: guildless")
  assert_eq(scope({ inGuild = true }), "unknown", "scope: guild name not loaded")
end

if failed > 0 then os.exit(1) end
print("test_reminder_guild: ok")

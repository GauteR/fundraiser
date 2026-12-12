-- Pure Lua tests: the popup only shows in the guild the event belongs to (SavedVariables are account-wide).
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
  local d = {
    getEvent = function() return event end,
    getReminderState = function() return {} end,
    getPlayerName = function() return "Alt" end,
    getContributions = function() return {} end,
    isInGuild = function() return o.inGuild end,
    getGuildName = function() return o.guild end,
    getEventGuild = function() return o.stored end,
    setEventGuild = function(n) o.stored = n end,
  }
  return d
end
local NOW = 1000000

do -- Given a guildless alt, When the popup is due, Then it is suppressed
  local o = { inGuild = false }
  assert_eq((UC.ShouldShowReminder(deps(o), NOW)), false, "guildless alt: no popup")
end
do -- Given an alt in another guild, Then suppressed
  local o = { inGuild = true, guild = "Other", stored = "Main" }
  assert_eq((UC.ShouldShowReminder(deps(o), NOW)), false, "other guild: no popup")
end
do -- Given the same guild, Then shown
  local o = { inGuild = true, guild = "Main", stored = "Main" }
  assert_eq((UC.ShouldShowReminder(deps(o), NOW)), true, "same guild: popup")
end
do -- Given a legacy event without a stored guild, Then shown and the guild is backfilled
  local o = { inGuild = true, guild = "Main" }
  assert_eq((UC.ShouldShowReminder(deps(o), NOW)), true, "legacy event: popup")
  assert_eq(o.stored, "Main", "legacy event: guild backfilled")
end
do -- Given guild data not loaded yet, Then no popup (caller retries)
  local o = { inGuild = true }
  assert_eq((UC.ShouldShowReminder(deps(o), NOW)), false, "guild name not loaded: no popup")
end
do -- Given the flag turned off, Then any character shows it
  local o = { inGuild = false }
  local d = deps(o)
  d.requireGuildMatch = function() return false end
  assert_eq((UC.ShouldShowReminder(d, NOW)), true, "flag off: popup")
end

-- GuildScope is shared by the popup and the guild sync.
do
  local scope = function(o) return UC.GuildScope(deps(o)) end
  assert_eq(scope({ inGuild = true, guild = "Main", stored = "Main" }), "ok", "scope: same guild")
  assert_eq(scope({ inGuild = false }), "no_guild", "scope: guildless")
  assert_eq(scope({ inGuild = true }), "unknown", "scope: guild name not loaded")
  assert_eq(scope({ inGuild = true, guild = "Other", stored = "Main" }), "mismatch", "scope: other guild")
  local saved = event
  event = nil
  assert_eq(scope({ inGuild = false }), "ok", "scope: no stored event, nothing to protect")
  event = saved
end

if failed > 0 then os.exit(1) end
print("test_reminder_guild: ok")

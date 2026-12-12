-- Domain: per-guild layout of FundraiserDB. SavedVariables are account-wide, so every campaign
-- (event, ledger, presence, reminder state, archives, reset epoch) lives under root.guilds[key],
-- key = "<guild>-<realm>". Settings, audit and the minimap position stay account-wide on the root.
Fundraiser = Fundraiser or {}
Fundraiser.Domain = Fundraiser.Domain or {}

local GuildDb = {}
Fundraiser.Domain.GuildDb = GuildDb

-- Key of the single shared scope (feature flag off): the campaign fields live on the root itself.
GuildDb.SHARED = "_shared"

-- Fields of one guild's campaign scope.
GuildDb.SCOPE_FIELDS = { "event", "contributions", "presence", "reminder", "archives", "resetEpoch" }

function GuildDb.Key(guildName, realm)
  if type(guildName) ~= "string" or guildName == "" then
    return nil
  end
  return guildName .. "-" .. tostring(realm or "")
end

-- Fill the defaults of a campaign scope in place.
function GuildDb.Ensure(scope)
  scope.contributions = scope.contributions or {}
  scope.presence = scope.presence or {}
  scope.reminder = scope.reminder or {}
  scope.archives = scope.archives or {}
  scope.resetEpoch = tonumber(scope.resetEpoch) or 0
  return scope
end

-- The scope table for `key`, created when missing.
function GuildDb.Scope(root, key)
  root.guilds = root.guilds or {}
  root.guilds[key] = GuildDb.Ensure(root.guilds[key] or {})
  return root.guilds[key]
end

local function hasLegacy(root)
  if root.event ~= nil then
    return true
  end
  if root.contributions and next(root.contributions) ~= nil then
    return true
  end
  if root.archives and next(root.archives) ~= nil then
    return true
  end
  if root.presence and next(root.presence) ~= nil then
    return true
  end
  return (tonumber(root.resetEpoch) or 0) > 0
end

local function clearLegacy(root)
  for _, field in ipairs(GuildDb.SCOPE_FIELDS) do
    root[field] = nil
  end
  root.eventGuild = nil
end

-- Move the pre-per-guild single campaign (fields on the root) into a guild scope. The owner is
-- the guild recorded with the event (`eventGuild`) when known, otherwise the first guild that
-- loads: `currentKey`. Never overwrites an existing scope. Returns the owner key, or nil when
-- nothing was moved.
function GuildDb.MigrateLegacy(root, currentKey, realm)
  if not hasLegacy(root) then
    clearLegacy(root)
    return nil
  end
  local owner = GuildDb.Key(root.eventGuild, realm) or currentKey
  if not owner then
    return nil
  end
  if root.guilds and root.guilds[owner] then
    return nil
  end
  local scope = GuildDb.Scope(root, owner)
  for _, field in ipairs(GuildDb.SCOPE_FIELDS) do
    if root[field] ~= nil then
      scope[field] = root[field]
    end
  end
  GuildDb.Ensure(scope)
  clearLegacy(root)
  return owner
end

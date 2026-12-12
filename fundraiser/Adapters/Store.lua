-- Local cache (SavedVariables FundraiserDB) with cold-start tolerant defaults.
-- settings: Options overlays for min admin rank (applied onto Config).
-- archives: capped history of replaced events (publish / remote EVENT with new id).
-- resetEpoch: monotonic counter bumped on ledger/all wipe; stamped on HELLO/LEDGER/DIGEST/RESET.
Fundraiser = Fundraiser or {}
Fundraiser.Adapters = Fundraiser.Adapters or {}

local Store = {}
Fundraiser.Adapters.Store = Store

local MAX_ARCHIVES = 25

local function emptyDb()
  return {
    guilds = {},
    settings = {},
    audit = {},
  }
end

-- Local audit trail (see Domain/Audit.lua); nil-safe so bare tests without the adapter still work.
local function audit(action, detail)
  local A = Fundraiser.Adapters.Audit
  if A and A.Log then
    A.Log(action, detail)
  end
end

-- Fall back to Config.lua when FundraiserDB.settings is empty (first load / after ResetAll).
local function defaultSettingsFromConfig()
  local cfg = Fundraiser.Config or {}
  return {
    defaultMinAdminRank = tonumber(cfg.DEFAULT_MIN_ADMIN_RANK) or 0,
    backupOnly = cfg.BACKUP_ONLY_DEFAULT == true,
  }
end

local function copyTable(t)
  if type(t) ~= "table" then
    return t
  end
  local out = {}
  for k, v in pairs(t) do
    if type(v) == "table" then
      out[k] = copyTable(v)
    else
      out[k] = v
    end
  end
  return out
end

function Store:ApplySettingsToConfig()
  local Settings = Fundraiser.Domain and Fundraiser.Domain.Settings
  local settings = self:GetSettings()
  if Settings and Settings.ApplyToConfig and Fundraiser.Config then
    Settings.ApplyToConfig(settings, Fundraiser.Config)
  end
end

local function savedVariableName()
  return (Fundraiser.Config and Fundraiser.Config.SAVED_VARIABLE) or "FundraiserDB"
end

-- Account-wide root of FundraiserDB (settings, audit, minimap position, guilds). Reloaded when the
-- global was replaced (new session, tests).
function Store:Root()
  local g = _G[savedVariableName()]
  if self.root == nil or self.root ~= g then
    return self:Load()
  end
  return self.root
end

function Store:Load()
  local name = savedVariableName()
  local db = _G[name]
  if type(db) ~= "table" then
    db = emptyDb()
    _G[name] = db
  end
  db.guilds = db.guilds or {}
  db.settings = db.settings or {}
  db.audit = db.audit or {}
  -- Legacy keys from the removed Target page and item lots.
  db.target, db.sharedIgnore, db.lots = nil, nil, nil
  self.root = db
  self.db, self.dbKey, self.dbScratch = nil, nil, nil
  self:ApplySettingsToConfig()
  return db
end

local function perGuild()
  return not Fundraiser.Config or Fundraiser.Config.PER_GUILD_DB ~= false
end

-- Key of the scope the current character works in: "<guild>-<realm>", GuildDb.SHARED when the
-- per-guild layout is off (or the Roster adapter is absent, as in bare tests), nil when guildless
-- or the guild name has not loaded yet.
local function currentKey()
  local GuildDb = Fundraiser.Domain.GuildDb
  local Roster = Fundraiser.Adapters.Roster
  if not perGuild() or not (Roster and Roster.GetGuildKey) then
    return GuildDb.SHARED
  end
  return Roster:GetGuildKey()
end

-- Forget the resolved scope (guild joined, left or loaded); the next access resolves it again.
function Store:InvalidateScope()
  self.db, self.dbKey, self.dbScratch = nil, nil, nil
end

-- The campaign table of the current guild: event, ledger, presence, reminder state, archives and
-- reset epoch. A guildless character (or one whose guild has not loaded) gets an unsaved scratch
-- table, so it never reads or writes another guild's campaign.
function Store:Campaign()
  local root = self:Root()
  -- A table set from outside (tests) or resolved for the same key stays.
  if self.db and not self.dbScratch and (self.dbKey == nil or self.dbKey == currentKey()) then
    return self.db
  end
  local GuildDb = Fundraiser.Domain.GuildDb
  local key = currentKey()
  if key == nil then
    if not (self.db and self.dbScratch) then
      self.db, self.dbKey, self.dbScratch = GuildDb.Ensure({}), nil, true
    end
    return self.db
  end
  local scope
  if key == GuildDb.SHARED then
    scope = GuildDb.Ensure(root)
  else
    local _, realm = Fundraiser.Adapters.Roster:GetGuildKey()
    local owner = GuildDb.MigrateLegacy(root, key, realm)
    if owner then
      audit("DB_MIGRATED", "single campaign moved to guild " .. tostring(owner))
    end
    scope = GuildDb.Scope(root, key)
  end
  self.db, self.dbKey, self.dbScratch = scope, key, nil
  return scope
end

function Store:GetAudit()
  local root = self:Root()
  root.audit = root.audit or {}
  return root.audit
end

function Store:AppendAudit(entry)
  local cfg = Fundraiser.Config or {}
  local Audit = Fundraiser.Domain.Audit
  Audit.Append(self:GetAudit(), entry, cfg.AUDIT_MAX or Audit.DEFAULT_MAX)
  return entry
end

function Store:ClearAudit()
  local root = self:Root()
  root.audit = {}
  return root.audit
end

function Store:GetSettings()
  local root = self:Root()
  local stored = root.settings or {}
  local defaults = defaultSettingsFromConfig()
  return {
    defaultMinAdminRank = tonumber(stored.defaultMinAdminRank) or defaults.defaultMinAdminRank,
    backupOnly = (type(stored.backupOnly) == "boolean") and stored.backupOnly or defaults.backupOnly,
  }
end

function Store:SetSettings(raw)
  local Settings = Fundraiser.Domain and Fundraiser.Domain.Settings
  if not Settings or not Settings.Normalize then
    return nil, "no_settings"
  end
  raw = raw or {}
  -- A caller that omits backupOnly keeps the current choice.
  if raw.backupOnly == nil then
    raw.backupOnly = self:GetSettings().backupOnly
  end
  -- Non-admins keep the stored rank (only their personal choices are saved).
  -- Without the Core admin check (bare tests) nothing is restricted.
  local isAdmin = true
  if Fundraiser.CanOpenAdminUi then
    isAdmin = Fundraiser:CanOpenAdminUi() == true
  end
  if not Settings.CanEditDefaults(Fundraiser.Config, isAdmin) then
    local current = self:GetSettings()
    raw.defaultMinAdminRank = current.defaultMinAdminRank
  end
  local normalized, err = Settings.Normalize(raw)
  if not normalized then
    return nil, err
  end
  local before = self:GetSettings()
  local root = self:Root()
  root.settings = normalized
  self:ApplySettingsToConfig()
  local changes = {}
  for _, key in ipairs({ "defaultMinAdminRank", "backupOnly" }) do
    if before[key] ~= normalized[key] then
      changes[#changes + 1] = string.format("%s: %s -> %s", key, tostring(before[key]), tostring(normalized[key]))
    end
  end
  if #changes > 0 then
    audit("SETTINGS", table.concat(changes, "; "))
  end
  return normalized
end

-- Minimap button position (degrees); nil until the player drags it.
function Store:GetMinimapAngle()
  local root = self:Root()
  local angle = tonumber(root.minimapAngle)
  return angle
end

function Store:SetMinimapAngle(angle)
  local root = self:Root()
  root.minimapAngle = tonumber(angle)
end

function Store:GetEvent()
  return self:Campaign().event
end

function Store:SetEvent(event)
  local db = self:Campaign()
  local before = db.event
  db.event = event
  if event and (not before or before.id ~= event.id or before.revision ~= event.revision) then
    audit("EVENT_SET", string.format("id=%s rev=%s publisher=%s", tostring(event.id), tostring(event.revision), tostring(event.publisher)))
  end
end

function Store:GetContributions()
  local db = self:Campaign()
  return db.contributions
end

-- Listeners run after every SetContributions (guild bank, guild sync, manual rows).
local contributionListeners = {}

function Store:OnContributionsChanged(fn)
  contributionListeners[#contributionListeners + 1] = fn
end

function Store:SetContributions(list)
  local db = self:Campaign()
  db.contributions = list or {}
  for _, fn in ipairs(contributionListeners) do
    fn()
  end
end

function Store:GetPresence()
  local db = self:Campaign()
  return db.presence
end

function Store:SetPresenceEntry(key, entry)
  local db = self:Campaign()
  db.presence[key] = entry
end

function Store:GetReminderState()
  local db = self:Campaign()
  return db.reminder
end

function Store:SetReminderState(state)
  local db = self:Campaign()
  db.reminder = state or {}
end

function Store:GetArchives()
  local db = self:Campaign()
  return db.archives or {}
end

function Store:GetResetEpoch()
  local db = self:Campaign()
  return tonumber(db.resetEpoch) or 0
end

function Store:SetResetEpoch(epoch)
  local db = self:Campaign()
  db.resetEpoch = math.max(0, math.floor(tonumber(epoch) or 0))
  return db.resetEpoch
end

function Store:BumpResetEpoch()
  return self:SetResetEpoch(self:GetResetEpoch() + 1)
end

-- Keep previous event + its ledger rows for later reference (capped).
function Store:ArchiveEvent(event, contributions, archivedAt)
  if not event then
    return nil
  end
  local db = self:Campaign()
  db.archives = db.archives or {}
  local rows = contributions or {}
  local Ledger = Fundraiser.Domain and Fundraiser.Domain.Ledger
  if Ledger and Ledger.FilterByEvent and event.id then
    rows = Ledger.FilterByEvent(rows, event.id)
  end
  local entry = {
    event = copyTable(event),
    contributions = copyTable(rows),
    archivedAt = tonumber(archivedAt) or 0,
  }
  db.archives[#db.archives + 1] = entry
  audit("EVENT_ENDED", string.format("id=%s rows=%d", tostring(event.id), #rows))
  while #db.archives > MAX_ARCHIVES do
    table.remove(db.archives, 1)
  end
  return entry
end

function Store:RestoreConfigFileDefaults()
  local cfg = Fundraiser.Config
  local file = Fundraiser.ConfigFileDefaults
  if not cfg or not file then
    return
  end
  if file.DEFAULT_MIN_ADMIN_RANK ~= nil then
    cfg.DEFAULT_MIN_ADMIN_RANK = file.DEFAULT_MIN_ADMIN_RANK
  end
end

-- Wipe the settings and this guild's campaign to empty defaults (other guilds are kept) and restore Config file defaults for Options overlays.
function Store:ResetAll()
  local name = savedVariableName()
  local old = self.root
  local db = emptyDb()
  -- The audit trail survives a reset (it records the reset itself); other guilds' campaigns too.
  if old then
    db.audit = old.audit or db.audit
    db.guilds = old.guilds or db.guilds
  end
  local key = currentKey()
  if key and key ~= Fundraiser.Domain.GuildDb.SHARED then
    db.guilds[key] = nil
  end
  _G[name] = db
  self.root = db
  self.db, self.dbKey, self.dbScratch = nil, nil, nil
  self:RestoreConfigFileDefaults()
  self:ApplySettingsToConfig()
  return db
end

function Store:ClearPresence()
  local db = self:Campaign()
  db.presence = {}
  return db.presence
end

function Store:ClearLedger()
  local db = self:Campaign()
  db.contributions = {}
  return db.contributions
end

function Store:ClearEvent()
  local db = self:Campaign()
  db.event = nil
  db.reminder = {}
  return true
end

-- scope: all | event | ledger | presence | campaign (event + ledger)
-- forcedEpoch: set ledger epoch when wiping ledger/all/campaign (remote RESET).
function Store:ApplyResetScope(scope, forcedEpoch)
  scope = tostring(scope or "all")
  local bumpEpoch = scope == "all" or scope == "ledger" or scope == "campaign"
  if scope == "all" then
    self:ResetAll()
  elseif scope == "campaign" then
    self:ClearEvent()
    self:ClearLedger()
  elseif scope == "event" then
    self:ClearEvent()
  elseif scope == "ledger" then
    self:ClearLedger()
  elseif scope == "presence" then
    self:ClearPresence()
  else
    return nil, "bad_scope"
  end
  if bumpEpoch then
    if forcedEpoch ~= nil then
      self:SetResetEpoch(math.max(self:GetResetEpoch(), tonumber(forcedEpoch) or 0))
    else
      self:BumpResetEpoch()
    end
  end
  audit("RESET", string.format("scope=%s%s epoch=%d", scope, forcedEpoch ~= nil and " (remote)" or "", self:GetResetEpoch()))
  return true, self:GetResetEpoch()
end

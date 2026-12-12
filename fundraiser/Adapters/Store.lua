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
    event = nil,
    contributions = {},
    presence = {},
    reminder = {},
    settings = {},
    archives = {},
    audit = {},
    resetEpoch = 0,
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

function Store:Load()
  local name = (Fundraiser.Config and Fundraiser.Config.SAVED_VARIABLE) or "FundraiserDB"
  local db = _G[name]
  if type(db) ~= "table" then
    db = emptyDb()
    _G[name] = db
  end
  db.contributions = db.contributions or {}
  db.presence = db.presence or {}
  db.reminder = db.reminder or {}
  db.settings = db.settings or {}
  -- Legacy keys from the removed Target page and item lots.
  db.target, db.sharedIgnore, db.lots = nil, nil, nil
  db.archives = db.archives or {}
  db.audit = db.audit or {}
  db.resetEpoch = tonumber(db.resetEpoch) or 0
  self.db = db
  self:ApplySettingsToConfig()
  return db
end

function Store:GetAudit()
  self.db = self.db or self:Load()
  self.db.audit = self.db.audit or {}
  return self.db.audit
end

function Store:AppendAudit(entry)
  local cfg = Fundraiser.Config or {}
  local Audit = Fundraiser.Domain.Audit
  Audit.Append(self:GetAudit(), entry, cfg.AUDIT_MAX or Audit.DEFAULT_MAX)
  return entry
end

function Store:ClearAudit()
  self.db = self.db or self:Load()
  self.db.audit = {}
  return self.db.audit
end

function Store:GetSettings()
  self.db = self.db or self:Load()
  local stored = self.db.settings or {}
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
  self.db = self.db or self:Load()
  self.db.settings = normalized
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
  self.db = self.db or self:Load()
  local angle = tonumber(self.db.minimapAngle)
  return angle
end

function Store:SetMinimapAngle(angle)
  self.db = self.db or self:Load()
  self.db.minimapAngle = tonumber(angle)
end

function Store:GetEvent()
  return self.db and self.db.event or nil
end

-- Guild the stored event belongs to (recorded locally, not on the wire); nil for legacy events.
function Store:GetEventGuild()
  return self.db and self.db.eventGuild or nil
end

function Store:SetEventGuild(name)
  self.db = self.db or self:Load()
  self.db.eventGuild = name
end

function Store:SetEvent(event)
  self.db = self.db or self:Load()
  local before = self.db.event
  self.db.event = event
  if not event then
    self.db.eventGuild = nil
  elseif not before or before.id ~= event.id then
    local Roster = Fundraiser.Adapters.Roster
    self.db.eventGuild = Roster and Roster.IsInGuild and Roster:IsInGuild() and Roster:GetGuildName() or nil
  end
  if event and (not before or before.id ~= event.id or before.revision ~= event.revision) then
    audit("EVENT_SET", string.format("id=%s rev=%s publisher=%s", tostring(event.id), tostring(event.revision), tostring(event.publisher)))
  end
end

function Store:GetContributions()
  self.db = self.db or self:Load()
  return self.db.contributions
end

-- Listeners run after every SetContributions (guild bank, guild sync, manual rows).
local contributionListeners = {}

function Store:OnContributionsChanged(fn)
  contributionListeners[#contributionListeners + 1] = fn
end

function Store:SetContributions(list)
  self.db = self.db or self:Load()
  self.db.contributions = list or {}
  for _, fn in ipairs(contributionListeners) do
    fn()
  end
end

function Store:GetPresence()
  self.db = self.db or self:Load()
  return self.db.presence
end

function Store:SetPresenceEntry(key, entry)
  self.db = self.db or self:Load()
  self.db.presence[key] = entry
end

function Store:GetReminderState()
  self.db = self.db or self:Load()
  return self.db.reminder
end

function Store:SetReminderState(state)
  self.db = self.db or self:Load()
  self.db.reminder = state or {}
end

function Store:GetArchives()
  self.db = self.db or self:Load()
  return self.db.archives or {}
end

function Store:GetResetEpoch()
  self.db = self.db or self:Load()
  return tonumber(self.db.resetEpoch) or 0
end

function Store:SetResetEpoch(epoch)
  self.db = self.db or self:Load()
  self.db.resetEpoch = math.max(0, math.floor(tonumber(epoch) or 0))
  return self.db.resetEpoch
end

function Store:BumpResetEpoch()
  return self:SetResetEpoch(self:GetResetEpoch() + 1)
end

-- Keep previous event + its ledger rows for later reference (capped).
function Store:ArchiveEvent(event, contributions, archivedAt)
  if not event then
    return nil
  end
  self.db = self.db or self:Load()
  self.db.archives = self.db.archives or {}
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
  self.db.archives[#self.db.archives + 1] = entry
  audit("EVENT_ENDED", string.format("id=%s rows=%d", tostring(event.id), #rows))
  while #self.db.archives > MAX_ARCHIVES do
    table.remove(self.db.archives, 1)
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

-- Wipe SavedVariables to empty defaults and restore Config file defaults for Options overlays.
function Store:ResetAll()
  local name = (Fundraiser.Config and Fundraiser.Config.SAVED_VARIABLE) or "FundraiserDB"
  local db = emptyDb()
  -- The audit trail survives a reset (it records the reset itself).
  if self.db and type(self.db.audit) == "table" then
    db.audit = self.db.audit
  end
  _G[name] = db
  self.db = db
  self:RestoreConfigFileDefaults()
  self:ApplySettingsToConfig()
  return db
end

function Store:ClearPresence()
  self.db = self.db or self:Load()
  self.db.presence = {}
  return self.db.presence
end

function Store:ClearLedger()
  self.db = self.db or self:Load()
  self.db.contributions = {}
  return self.db.contributions
end

function Store:ClearEvent()
  self.db = self.db or self:Load()
  self.db.event = nil
  self.db.reminder = {}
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

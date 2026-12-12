-- Thin guild sync: HELLO / EVENT / LEDGER / DIGEST / RESET over SendAddonMessage.
-- Ledger mesh: all installed clients store + relay rows; UI view stays rank-gated.
-- Epoch flow: BroadcastReset bumps local resetEpoch then encodes it; HELLO/DIGEST
-- from a higher epoch force a local ledger wipe so stale peers cannot refill.
Fundraiser = Fundraiser or {}
Fundraiser.Adapters = Fundraiser.Adapters or {}

local Sync = {}
Fundraiser.Adapters.ThinGuildSync = Sync

local function cfg()
  return Fundraiser.Config or {}
end

local function now()
  return (GetServerTime and GetServerTime()) or (time and time()) or 0
end

function Sync:IsEnabled()
  return Fundraiser:IsEnabled() and cfg().COMM == true
end

-- Ports for the guild-scope check (see UseCases.GuildScope).
function Sync:GuildScopeDeps()
  local Store = Fundraiser.Adapters.Store
  local Roster = Fundraiser.Adapters.Roster
  return {
    getEvent = function()
      return Store:GetEvent()
    end,
    isInGuild = function()
      return Roster:IsInGuild()
    end,
    getGuildName = function()
      return Roster:GetGuildName()
    end,
    getEventGuild = function()
      return Store:GetEventGuild()
    end,
    setEventGuild = function(name)
      Store:SetEventGuild(name)
    end,
    requireGuildMatch = function()
      return cfg().SYNC_REQUIRE_GUILD_MATCH ~= false
    end,
  }
end

-- True when this character may exchange the stored campaign with its guild channel.
function Sync:GuildScopeOk()
  return Fundraiser.Application.UseCases.GuildScope(self:GuildScopeDeps()) == "ok"
end

function Sync:Send(payload)
  if not self:IsEnabled() then
    return false
  end
  if not IsInGuild or not IsInGuild() then
    return false
  end
  -- Never put another guild's campaign (event, donor names, amounts) on this guild's channel.
  if not self:GuildScopeOk() then
    return false
  end
  local prefix = cfg().COMM_PREFIX or "Fundraiser"
  if C_ChatInfo and C_ChatInfo.SendAddonMessage then
    C_ChatInfo.SendAddonMessage(prefix, payload, "GUILD")
    return true
  end
  if SendAddonMessage then
    SendAddonMessage(prefix, payload, "GUILD")
    return true
  end
  return false
end

local function storeDeps()
  local Store = Fundraiser.Adapters.Store
  local Roster = Fundraiser.Adapters.Roster
  return {
    getEvent = function()
      return Store:GetEvent()
    end,
    setEvent = function(e)
      Store:SetEvent(e)
    end,
    getContributions = function()
      return Store:GetContributions()
    end,
    setContributions = function(list)
      Store:SetContributions(list)
    end,
    getResetEpoch = function()
      return Store:GetResetEpoch()
    end,
    getArchives = function()
      return Store:GetArchives()
    end,
    archiveEvent = function(event, contributions, archivedAt)
      Store:ArchiveEvent(event, contributions, archivedAt)
    end,
    clearContributions = function()
      Store:ClearLedger()
    end,
    clearReminder = function()
      Store:SetReminderState({})
    end,
    getPlayerName = function()
      return Roster:GetPlayerName()
    end,
    getPlayerRankIndex = function()
      return Roster:GetPlayerRankIndex()
    end,
    broadcastLedgerEntry = function(entry)
      Sync:BroadcastLedgerEntry(entry)
    end,
  }
end

-- Ports for use cases that store and broadcast ledger rows (used by Adapters/GuildBank.lua).
function Sync:StoreDeps()
  return storeDeps()
end

function Sync:LocalCanViewLedger()
  local Roles = Fundraiser.Domain.Roles
  local Store = Fundraiser.Adapters.Store
  local Roster = Fundraiser.Adapters.Roster
  local event = Store:GetEvent()
  return Roles.CanViewLedger(event, Roster:GetPlayerRankIndex(), Roster:GetPlayerName())
end

function Sync:LocalLedgerCount()
  local Store = Fundraiser.Adapters.Store
  local list = Store:GetContributions() or {}
  return #list
end

function Sync:BroadcastHello()
  local Codec = Fundraiser.Adapters.Codec
  local Store = Fundraiser.Adapters.Store
  local version = cfg().VERSION or "?"
  local guid = Fundraiser.Adapters.Roster:GetPlayerGUID() or ""
  local backupOnly = Fundraiser.Domain.Settings.IsBackupOnly(cfg())
  return self:Send(Codec.EncodeHello(version, guid, Store:GetResetEpoch(), backupOnly))
end

function Sync:BroadcastEvent(event)
  local Codec = Fundraiser.Adapters.Codec
  return self:Send(Codec.EncodeEvent(event))
end

-- Archive active campaign before wiping event/ledger (local end + remote campaign RESET).
local function archiveActiveCampaignIfNeeded(scope)
  if scope ~= "campaign" then
    return
  end
  local Store = Fundraiser.Adapters.Store
  local event = Store:GetEvent()
  if not event then
    return
  end
  Store:ArchiveEvent(event, Store:GetContributions() or {}, now())
end

-- Officer broadcast: apply local wipe, bump epoch, peers apply when sender rank is admin.
function Sync:BroadcastReset(scope)
  if not cfg().RESET_SYNC then
    return false
  end
  if not (Fundraiser.CanOpenAdminUi and Fundraiser:CanOpenAdminUi()) then
    return false
  end
  local Store = Fundraiser.Adapters.Store
  local Codec = Fundraiser.Adapters.Codec
  local Roster = Fundraiser.Adapters.Roster
  local publisher = Roster and Roster.GetPlayerName and Roster:GetPlayerName() or ""
  scope = scope or "all"
  archiveActiveCampaignIfNeeded(scope)
  local ok, epoch = Store:ApplyResetScope(scope)
  if not ok then
    return false
  end
  return self:Send(Codec.EncodeReset(scope, now(), publisher, epoch))
end

-- Originating write or mesh rebroadcast of a stored row (any holder may send).
function Sync:BroadcastLedgerEntry(entry)
  if not (cfg().LEDGER) then
    return false
  end
  if not entry then
    return false
  end
  local Codec = Fundraiser.Adapters.Codec
  local Store = Fundraiser.Adapters.Store
  return self:Send(Codec.EncodeLedgerEntry(entry, Store:GetResetEpoch()))
end

function Sync:BroadcastLedgerSnapshot()
  if not (cfg().LEDGER) then
    return false
  end
  local Store = Fundraiser.Adapters.Store
  local list = Store:GetContributions() or {}
  for _, entry in ipairs(list) do
    self:BroadcastLedgerEntry(entry)
  end
  if #list > 0 then
    Fundraiser.Adapters.Audit.Log("SNAPSHOT_SENT", string.format("rows=%d", #list))
  end
  return true
end

function Sync:BroadcastDigest()
  local Codec = Fundraiser.Adapters.Codec
  local Store = Fundraiser.Adapters.Store
  local Ledger = Fundraiser.Domain.Ledger
  local event = Store:GetEvent()
  local count, sum, maxAt = 0, 0, 0
  if cfg().LEDGER then
    count, sum, maxAt = Ledger.Fingerprint(Store:GetContributions() or {})
  end
  return self:Send(
    Codec.EncodeDigest(event and event.revision or 0, count, sum, maxAt, Store:GetResetEpoch())
  )
end

function Sync:OnAddonMessage(prefix, message, channel, sender)
  if not self:IsEnabled() then
    return
  end
  if prefix ~= (cfg().COMM_PREFIX or "Fundraiser") then
    return
  end
  if channel ~= "GUILD" then
    return
  end
  -- Ignore the guild channel of a guild the stored campaign does not belong to.
  if not self:GuildScopeOk() then
    return
  end
  local Codec = Fundraiser.Adapters.Codec
  local msg = Codec.Decode(message)
  if not msg then
    return
  end

  local Store = Fundraiser.Adapters.Store
  local Roster = Fundraiser.Adapters.Roster
  local UC = Fundraiser.Application.UseCases
  local t = now()

  if msg.kind == "HELLO" then
    local key = msg.guid ~= "" and msg.guid or sender
    local backupOnly = msg.backupOnly == true
    Store:SetPresenceEntry(key, { name = sender, guid = msg.guid, version = msg.version, lastHello = t, backupOnly = backupOnly })
    local full = sender and Fundraiser.Domain.Roles.DisplayName(sender)
    if full then
      Store:SetPresenceEntry(full, { name = full, guid = msg.guid, version = msg.version, lastHello = t, backupOnly = backupOnly })
    end
    local remoteEpoch = tonumber(msg.resetEpoch) or 0
    local localEpoch = Store:GetResetEpoch()
    if remoteEpoch > localEpoch then
      -- Peer already wiped; drop stale local ledger and adopt their epoch.
      Store:ApplyResetScope("ledger", remoteEpoch)
    elseif remoteEpoch < localEpoch then
      self:BroadcastDigest()
    elseif Store:GetEvent() and self:LocalLedgerCount() > 0 then
      -- Same epoch: any peer holding rows can push so officers need not all be online.
      if Sync.SnapshotAllowed(self.lastSnapshotAt, t) then
        self.lastSnapshotAt = t
        self:BroadcastLedgerSnapshot()
      end
    end
    return
  end

  if msg.kind == "EVENT" then
    local rank = Roster:RankIndexOfName(sender)
    UC.AcceptRemoteEvent(storeDeps(), msg, rank)
    return
  end

  if msg.kind == "RESET" then
    if not cfg().RESET_SYNC then
      return
    end
    local rank = Roster:RankIndexOfName(sender)
    local ok = UC.AcceptRemoteReset({
      applyReset = function(scope, epoch)
        archiveActiveCampaignIfNeeded(scope)
        return Store:ApplyResetScope(scope, epoch)
      end,
    }, msg.scope, rank, msg.resetEpoch)
    if ok and DEFAULT_CHAT_FRAME and Fundraiser.T then
      DEFAULT_CHAT_FRAME:AddMessage(
        Fundraiser:T("CHAT_PREFIX") .. Fundraiser:T("CHAT_RESET_APPLIED", tostring(msg.scope), tostring(sender))
      )
    end
    return
  end

  if msg.msgKind == "LEDGER" then
    if not cfg().LEDGER then
      return
    end
    local event = Store:GetEvent()
    if not event then
      return
    end
    local senderRank = Roster:RankIndexOfName(sender)
    -- A row we already hold that changes is an edit or delete by someone else: log it by name.
    -- A row we did not have is just new data (counted as one burst line).
    local existing
    for _, row in ipairs(Store:GetContributions() or {}) do
      if row.id == msg.id then
        existing = row
        break
      end
    end
    local _, changed = UC.MergeRemoteLedger(storeDeps(), { msg }, sender, senderRank)
    if changed then
      if existing then
        local Audit = Fundraiser.Domain.Audit
        local removal = (tonumber(msg.copper) or 0) <= 0
        Fundraiser.Adapters.Audit.Log(
          removal and "LEDGER_DELETE" or "LEDGER_EDIT",
          string.format("from %s: %s", tostring(sender), removal and Audit.DescribeRow(existing) or Audit.DescribeChange(existing, msg))
        )
      else
        self:NoteRemoteRows(sender)
      end
    end
    return
  end

  if msg.kind == "DIGEST" then
    local remoteEpoch = tonumber(msg.resetEpoch) or 0
    local localEpoch = Store:GetResetEpoch()
    if remoteEpoch > localEpoch then
      Store:ApplyResetScope("ledger", remoteEpoch)
    end
    local event = Store:GetEvent()
    local myRev = event and event.revision or 0
    if (msg.eventRevision or 0) < myRev then
      if event then
        self:BroadcastEvent(event)
      end
    elseif (msg.eventRevision or 0) > myRev then
      self:BroadcastDigest()
    end
    if cfg().LEDGER then
      localEpoch = Store:GetResetEpoch()
      remoteEpoch = tonumber(msg.resetEpoch) or 0
      if remoteEpoch ~= localEpoch then
        -- Epoch mismatch: digest already handled adopt; do not exchange stale rows.
        return
      end
      local Ledger = Fundraiser.Domain.Ledger
      local count, sum, maxAt = Ledger.Fingerprint(Store:GetContributions() or {})
      local remoteNewer = (msg.ledgerMaxAt or 0) > maxAt
        or (msg.ledgerCount or 0) > count
        or (msg.ledgerSum or 0) > sum
      if remoteNewer then
        self:BroadcastHello()
      elseif (msg.ledgerCount or 0) < count then
        self:BroadcastLedgerSnapshot()
      end
    end
  end
end

function Sync:Initialize()
  if self.initialized then
    return
  end
  if not self:IsEnabled() then
    return
  end

  local prefix = cfg().COMM_PREFIX or "Fundraiser"
  if C_ChatInfo and C_ChatInfo.RegisterAddonMessagePrefix then
    C_ChatInfo.RegisterAddonMessagePrefix(prefix)
  end

  local frame = CreateFrame("Frame", "FundraiserSyncFrame")
  frame:RegisterEvent("CHAT_MSG_ADDON")
  frame:RegisterEvent("PLAYER_GUILD_UPDATE")
  frame:SetScript("OnEvent", function(_, event, ...)
    if event == "CHAT_MSG_ADDON" then
      self:OnAddonMessage(...)
    elseif event == "PLAYER_GUILD_UPDATE" then
      self:BroadcastHello()
      self:BroadcastDigest()
    end
  end)
  self.frame = frame
  self.initialized = true

  self:BroadcastHello()
  self:BroadcastDigest()
  if cfg().LOGIN_RESYNC == true then
    Fundraiser.Adapters.Audit.Log("RESYNC_LOGIN", "HELLO + DIGEST sent, retries after 15 s and 45 s")
  end

  -- The first handshake can be lost (guild roster not ready, no peer online yet), so ask again.
  if C_Timer and C_Timer.After then
    for _, delay in ipairs(Sync.RetryDelays()) do
      C_Timer.After(delay, function()
        if Sync.ShouldRetry(cfg(), Fundraiser.Adapters.Store:GetEvent() ~= nil) then
          self:BroadcastHello()
          self:BroadcastDigest()
        end
      end)
    end
  end
end

-- A snapshot arrives as one LEDGER message per row: fold the rows that changed this client into one
-- audit line a few seconds after the last one, with the senders involved.
local REMOTE_FLUSH_DELAY = 5

function Sync:NoteRemoteRows(sender)
  local stats = self.remoteStats
  if not stats then
    stats = { rows = 0, senders = {}, names = {} }
    self.remoteStats = stats
    local function flush()
      self.remoteStats = nil
      Fundraiser.Adapters.Audit.Log(
        "SYNC_RECEIVED",
        string.format("rows=%d from %s", stats.rows, table.concat(stats.names, ", "))
      )
    end
    stats.flush = flush
    if C_Timer and C_Timer.After then
      C_Timer.After(REMOTE_FLUSH_DELAY, flush)
    end
  end
  stats.rows = stats.rows + 1
  if not stats.senders[sender] then
    stats.senders[sender] = true
    stats.names[#stats.names + 1] = tostring(sender)
  end
  -- Without a timer (tests) every row is its own line.
  if not (C_Timer and C_Timer.After) then
    stats.flush()
  end
end

-- Login handshake retry schedule (seconds after the initial HELLO/DIGEST).
function Sync.RetryDelays()
  return { 15, 45 }
end

-- LOGIN_RESYNC: always re-ask (peers holding rows push their ledger), even when a campaign is
-- already known. Without it, retry only while there is no campaign.
function Sync.ShouldRetry(config, hasEvent)
  if config and config.LOGIN_RESYNC == true then
    return true
  end
  return not hasEvent
end

-- Minimum seconds between full ledger pushes triggered by peer HELLOs, so a burst of logins
-- cannot make this client flood the guild channel. Shorter than the first retry delay.
Sync.SNAPSHOT_MIN_INTERVAL = 10

function Sync.SnapshotAllowed(lastAt, nowT)
  return lastAt == nil or (nowT - lastAt) >= Sync.SNAPSHOT_MIN_INTERVAL
end

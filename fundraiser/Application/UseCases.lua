-- Application use cases (pure; ports injected).
Fundraiser = Fundraiser or {}
Fundraiser.Application = Fundraiser.Application or {}

local UC = {}
Fundraiser.Application.UseCases = UC

local Domain = function()
  return Fundraiser.Domain
end

-- Save the "Only backup" choice and tell guild peers (HELLO). Keeps the other settings.
-- Shared by the Options checkbox and "/fundraiser backup".
function UC.SaveBackupOnly(deps, value)
  local current = deps.getSettings()
  local saved, err = deps.setSettings({
    defaultMinAdminRank = current.defaultMinAdminRank,
    backupOnly = value == true,
  })
  if not saved then
    return nil, err
  end
  if deps.broadcastHello then
    deps.broadcastHello()
  end
  return true
end

-- "/fundraiser backup [on|off|status]".
-- Returns "disabled" | "invalid" | "status", value | "changed", value | "error", err.
function UC.SetBackupOnlyFromCommand(deps, arg)
  if not deps.isOptionEnabled() then
    return "disabled"
  end
  local action, value = Domain().Settings.ParseBackupCommand(arg, deps.getSettings().backupOnly)
  if action ~= "set" then
    return action, value
  end
  local ok, err = UC.SaveBackupOnly(deps, value)
  if not ok then
    return "error", err
  end
  if deps.refreshOptions then
    deps.refreshOptions()
  end
  return "changed", value
end

function UC.PublishEvent(deps, fields, actor)
  local Event = Domain().Event
  local Rank = Domain().Rank
  local Roles = Domain().Roles
  actor = actor or {}
  -- Admin gate and stamped wire field both use global Config/Options rank.
  local minRank = (Roles and Roles.GetMinAdminRank and Roles.GetMinAdminRank()) or 0
  if not Rank.IsAdmin(actor.rankIndex, minRank) then
    return nil, "not_admin"
  end
  local current = deps.getEvent and deps.getEvent() or nil
  fields = fields or {}
  -- Numeric fundraising goal is required at publish (legacy wire may still carry 0).
  local goalCopper = math.floor(tonumber(fields.goalCopper) or 0)
  if goalCopper <= 0 then
    return nil, "bad_goal"
  end
  fields.goalCopper = goalCopper
  -- Publishing replaces the active fundraiser: archive old event+ledger, start a new id.
  if current then
    if deps.archiveEvent then
      deps.archiveEvent(current, deps.getContributions and deps.getContributions() or {}, actor.now or 0)
    end
    if deps.clearContributions then
      deps.clearContributions()
    end
    if deps.clearReminder then
      deps.clearReminder()
    end
  end
  fields.id = nil
  fields.minAdminRank = minRank
  fields.revision = 1
  fields.publishedAt = actor.now or fields.publishedAt or 0
  fields.publisher = actor.name or fields.publisher or ""
  local event, err = Event.Create(fields)
  if not event then
    return nil, err
  end
  if deps.setEvent then
    deps.setEvent(event)
  end
  if deps.broadcastEvent then
    deps.broadcastEvent(event)
  end
  return event
end

-- Officer re-broadcast of the active campaign (event first: peers drop ledger rows without one).
UC.FORCE_SYNC_COOLDOWN = 30

function UC.ForceSyncCampaign(deps, actor)
  local Rank = Domain().Rank
  local Roles = Domain().Roles
  actor = actor or {}
  if deps.isOptionEnabled and not deps.isOptionEnabled() then
    return nil, "disabled"
  end
  local minRank = (Roles and Roles.GetMinAdminRank and Roles.GetMinAdminRank()) or 0
  if not Rank.IsAdmin(actor.rankIndex, minRank) then
    return nil, "not_admin"
  end
  local event = deps.getEvent and deps.getEvent() or nil
  if not event then
    return nil, "no_event"
  end
  local now = actor.now or 0
  local state = deps.state
  if state and state.lastForceSyncAt and now - state.lastForceSyncAt < UC.FORCE_SYNC_COOLDOWN then
    return nil, "cooldown"
  end
  if not (deps.broadcastEvent and deps.broadcastEvent(event)) then
    return nil, "send_failed"
  end
  if state then
    state.lastForceSyncAt = now
  end
  if deps.broadcastDigest then
    deps.broadcastDigest()
  end
  if deps.broadcastLedgerSnapshot then
    deps.broadcastLedgerSnapshot()
  end
  return event
end

local function isArchivedEventId(deps, eventId)
  if not eventId or not deps.getArchives then
    return false
  end
  local archives = deps.getArchives() or {}
  for i = 1, #archives do
    local archived = archives[i]
    if archived and archived.event and archived.event.id == eventId then
      return true
    end
  end
  return false
end

function UC.AcceptRemoteEvent(deps, event, senderRankIndex)
  local Event = Domain().Event
  local Rank = Domain().Rank
  local Roles = Domain().Roles
  if not event then
    return nil, "no_event"
  end
  local minRank = (Roles and Roles.GetMinAdminRank and Roles.GetMinAdminRank()) or 0
  if not Rank.IsAdmin(senderRankIndex, minRank) then
    return nil, "not_admin"
  end
  -- Reject revival of a campaign that was ended/archived locally.
  if isArchivedEventId(deps, event.id) then
    return nil, "archived"
  end
  local current = deps.getEvent and deps.getEvent() or nil
  if current and event.id and current.id and event.id ~= current.id then
    -- A different campaign only replaces the current one when it was published later; an
    -- officer holding an older campaign must not overwrite a newer one (and wipe its ledger).
    if (event.publishedAt or 0) <= (current.publishedAt or 0) then
      return nil, "stale"
    end
    if deps.archiveEvent then
      deps.archiveEvent(current, deps.getContributions and deps.getContributions() or {}, event.publishedAt or 0)
    end
    if deps.clearContributions then
      deps.clearContributions()
    end
    if deps.clearReminder then
      deps.clearReminder()
    end
  elseif not Event.IsNewer(event, current) then
    return nil, "stale"
  end
  if deps.setEvent then
    deps.setEvent(event)
  end
  return event
end

local function isResetScope(scope)
  return scope == "all"
    or scope == "event"
    or scope == "ledger"
    or scope == "presence"
    or scope == "campaign"
end

-- Officer ends the active campaign without publishing a replacement.
-- Always archives + ApplyResetScope(campaign) locally (bumps resetEpoch).
-- Returns true, "guild" when RESET was sent; true, "local_only" when only local wipe ran.
function UC.EndActiveEvent(deps, actor)
  local Rank = Domain().Rank
  local Roles = Domain().Roles
  actor = actor or {}
  local minRank = (Roles and Roles.GetMinAdminRank and Roles.GetMinAdminRank()) or 0
  if not Rank.IsAdmin(actor.rankIndex, minRank) then
    return nil, "not_admin"
  end
  local current = deps.getEvent and deps.getEvent() or nil
  if not current then
    return nil, "no_event"
  end

  local sent = false
  if deps.broadcastReset then
    sent = deps.broadcastReset("campaign") and true or false
  end

  -- Ensure local campaign wipe + epoch bump even if broadcast was skipped/failed mid-way.
  if deps.getEvent and deps.getEvent() then
    if deps.archiveEvent then
      deps.archiveEvent(current, deps.getContributions and deps.getContributions() or {}, actor.now or 0)
    end
    if deps.applyResetScope then
      deps.applyResetScope("campaign")
    else
      if deps.clearContributions then
        deps.clearContributions()
      end
      if deps.clearReminder then
        deps.clearReminder()
      end
      if deps.clearEvent then
        deps.clearEvent()
      end
      if deps.bumpResetEpoch then
        deps.bumpResetEpoch()
      end
    end
  end

  if sent then
    return true, "guild"
  end
  return true, "local_only"
end

-- Officer-only remote wipe (guild addon message). Local apply via deps.applyReset(scope, epoch).
-- All clients that accept apply the wipe (not only officers).
function UC.AcceptRemoteReset(deps, scope, senderRankIndex, resetEpoch)
  local Rank = Domain().Rank
  local Roles = Domain().Roles
  local minRank = (Roles and Roles.GetMinAdminRank and Roles.GetMinAdminRank()) or 0
  if not Rank.IsAdmin(senderRankIndex, minRank) then
    return nil, "not_admin"
  end
  scope = tostring(scope or "all")
  if not isResetScope(scope) then
    return nil, "bad_scope"
  end
  if not deps.applyReset then
    return nil, "no_apply"
  end
  local ok, err = deps.applyReset(scope, resetEpoch)
  if ok == nil and err then
    return nil, err
  end
  return true
end

-- Store a new ledger row for the active event and replicate it (no permission check here).
local function appendEntry(deps, event, fields)
  local Ledger = Domain().Ledger
  fields = fields or {}
  fields.eventId = fields.eventId or event.id
  local entry, err = Ledger.CreateEntry(fields)
  if not entry then
    return nil, err
  end
  local list = (deps.getContributions and deps.getContributions()) or {}
  local updated, changed = Ledger.Upsert(list, entry)
  if deps.setContributions then
    deps.setContributions(updated)
  end
  if changed and deps.broadcastLedgerEntry then
    deps.broadcastLedgerEntry(entry)
  end
  return entry, changed
end

local manualSeq = 0

-- Manual donation entered by hand; stored and meshed like other ledger rows.
-- Allowed for officers (Roles.CanAddManualDonation).
-- fields: name (donor), copper (> 0), detail (optional). actor: name, rankIndex, now.
function UC.AddManualDonation(deps, fields, actor)
  local Roles = Domain().Roles
  fields = fields or {}
  actor = actor or {}
  local name = Roles.DisplayName(fields.name)
  if not name then
    return nil, "bad_name"
  end
  local copper = math.floor(tonumber(fields.copper) or 0)
  if copper <= 0 then
    return nil, "bad_copper"
  end
  local event = deps.getEvent and deps.getEvent() or nil
  if not event then
    return nil, "no_event"
  end
  if not Roles.CanAddManualDonation(event, actor.rankIndex, actor.name) then
    return nil, "not_allowed"
  end
  local at = tonumber(actor.now) or 0
  -- Sequence keeps two identical donations in the same second as separate rows.
  manualSeq = manualSeq + 1
  return appendEntry(deps, event, {
    id = string.format("manual:%s:%d:%d:%d", name, copper, at, manualSeq),
    kind = "manual",
    name = name,
    detail = fields.detail or "",
    copper = copper,
    at = at,
  })
end

-- Shared by edit and delete: permission + active event + store the new list + replicate the row.
local function changeRow(deps, actor, id, action, op)
  local Roles = Domain().Roles
  local Ledger = Domain().Ledger
  actor = actor or {}
  local event = deps.getEvent and deps.getEvent() or nil
  if not event then
    return nil, "no_event"
  end
  if not Roles.CanManageFundraiser(actor.rankIndex, event) then
    return nil, "not_allowed"
  end
  local list = (deps.getContributions and deps.getContributions()) or {}
  local before
  for _, row in ipairs(list) do
    if row.id == id then
      before = row
      break
    end
  end
  local result, err = op(Ledger, list)
  if not result then
    return nil, err
  end
  if result.entry.eventId ~= event.id then
    return nil, "not_active_event"
  end
  if deps.setContributions then
    deps.setContributions(result.entries)
  end
  if deps.broadcastLedgerEntry then
    deps.broadcastLedgerEntry(result.entry)
  end
  -- Adding a row is visible in the ledger; edits and deletes are not, so they go to the audit log.
  if deps.audit and before then
    local Audit = Domain().Audit
    if action == "LEDGER_DELETE" then
      deps.audit(action, Audit.DescribeRow(before))
    else
      deps.audit(action, Audit.DescribeChange(before, result.entry))
    end
  end
  return result.entry
end

-- Officer edits a ledger row of the active event (name, copper, detail). Returns row | nil, reason.
function UC.EditLedgerEntry(deps, actor, id, fields)
  return changeRow(deps, actor, id, "LEDGER_EDIT", function(Ledger, list)
    return Ledger.EditEntry(list, id, fields, (actor or {}).now)
  end)
end

-- Officer removes a ledger row of the active event (tombstone, replicated). Returns tombstone | nil, reason.
function UC.DeleteLedgerEntry(deps, actor, id)
  return changeRow(deps, actor, id, "LEDGER_DELETE", function(Ledger, list)
    return Ledger.RemoveEntry(list, id, (actor or {}).now)
  end)
end

-- A donor's own guild bank gold deposit: the acting player is the donor (CanSelfReport), so a member
-- can only report their own deposit. The id is deterministic (Ledger.GuildBankId), so reporting the
-- same deposit again, or an officer importing the money log, does not add a second row.
-- deposit: { copper, at }. actor: { name }. Returns row, changed | nil, reason.
function UC.RecordBankDonation(deps, deposit, actor)
  local Roles = Domain().Roles
  local Ledger = Domain().Ledger
  deposit = deposit or {}
  actor = actor or {}
  local name = Roles.DisplayName(actor.name)
  if not name then
    return nil, "no_player"
  end
  local copper = math.floor(tonumber(deposit.copper) or 0)
  if copper <= 0 then
    return nil, "bad_copper"
  end
  local event = deps.getEvent and deps.getEvent() or nil
  if not event then
    return nil, "no_event"
  end
  if not Roles.CanSelfReport(event, name, actor.name) then
    return nil, "not_allowed"
  end
  local at = tonumber(deposit.at) or 0
  -- Deposits from before the event was published are not part of it.
  if (tonumber(event.publishedAt) or 0) > 0 and at < event.publishedAt then
    return nil, "before_event"
  end
  -- An import may already hold this deposit with an hour-rounded time. The donor's own rows have
  -- exact times, so only the same second counts as the same deposit: a second deposit of the same
  -- amount a few minutes later is a new row.
  local list = (deps.getContributions and deps.getContributions()) or {}
  local known = Ledger.FindGuildBankMatch(list, name, copper, at, {
    preciseTolerance = 5,
    eventId = event.id,
  })
  if known then
    local row = list[known]
    if not Ledger.IsPreciseTime(row) then
      -- Take the exact time so this row is not matched again by the donor's next deposit.
      row.at = at
      if deps.setContributions then
        deps.setContributions(list)
      end
    end
    return row, false
  end
  return appendEntry(deps, event, {
    id = Ledger.UniqueGuildBankId(list, name, copper, at),
    kind = "guildbank",
    name = name,
    copper = copper,
    at = at,
  })
end

-- Officer import of the guild money log: adds a guildbank row for every deposit in the event that
-- is not in the ledger yet (same id as the donor's own row, so those merge). lines: see
-- Domain/GuildBankLog.lua. Returns { added, known, skipped } | nil, reason.
function UC.ImportBankLog(deps, lines, actor, now)
  local Roles = Domain().Roles
  local Ledger = Domain().Ledger
  actor = actor or {}
  local event = deps.getEvent and deps.getEvent() or nil
  if not event then
    return nil, "no_event"
  end
  if not Roles.CanManageFundraiser(actor.rankIndex, event) then
    return nil, "not_allowed"
  end
  local result = { added = 0, known = 0, skipped = 0 }
  local publishedAt = tonumber(event.publishedAt) or 0
  local claimed = {}
  for _, deposit in ipairs(Domain().GuildBankLog.ToDeposits(lines, now)) do
    if publishedAt > 0 and deposit.at < publishedAt then
      result.skipped = result.skipped + 1
    else
      local list = (deps.getContributions and deps.getContributions()) or {}
      -- The same log line gets a slightly different reconstructed time on every import, so match
      -- an existing row (the donor's own or an earlier import) by donor + amount + closeness.
      -- Each row is claimed once: two real identical deposits stay two rows.
      -- A manual row for the same donor and amount is the officer's hand-entered copy of this
      -- deposit, so it counts as known too (otherwise the import would count it twice).
      local idx = Ledger.MatchDeposit(list, deposit, { claimed = claimed, eventId = event.id })
      if idx then
        claimed[idx] = true
        result.known = result.known + 1
      else
        local entry, changed = appendEntry(deps, event, {
          id = Ledger.UniqueGuildBankId(list, deposit.name, deposit.copper, deposit.at),
          kind = "guildbank",
          name = Roles.DisplayName(deposit.name) or deposit.name,
          copper = deposit.copper,
          at = deposit.at,
        })
        if changed then
          result.added = result.added + 1
          -- Claim the new row by id (the store decides where a row ends up in the list).
          local after = (deps.getContributions and deps.getContributions()) or {}
          for i = #after, 1, -1 do
            if after[i].id == entry.id then
              claimed[i] = true
              break
            end
          end
        else
          result.known = result.known + 1
        end
      end
    end
  end
  return result
end

-- Clean up duplicate guildbank rows left by the old import. Officers only.
-- opts: { lines = money log lines (optional, the truth for the log's window), now, dryRun }.
-- With lines, live rows in the log's window that no log deposit claims are removed first; then
-- near-identical rows (same donor, amount, within the tolerance) older than the window are collapsed.
-- Removed rows become tombstones (copper 0, newer time) that are broadcast, so peers drop them too.
-- Returns { removed, removedIds, applied } | nil, reason.
function UC.CleanupGuildBankDuplicates(deps, actor, opts)
  local Roles = Domain().Roles
  local Ledger = Domain().Ledger
  local Log = Domain().GuildBankLog
  actor = actor or {}
  opts = opts or {}
  local event = deps.getEvent and deps.getEvent() or nil
  if not event then
    return nil, "no_event"
  end
  if not Roles.CanManageFundraiser(actor.rankIndex, event) then
    return nil, "not_allowed"
  end
  local now = tonumber(opts.now) or 0
  local list = (deps.getContributions and deps.getContributions()) or {}
  local entries, removedIds = list, {}
  local dedupeOpts = {}
  if type(opts.lines) == "table" and #opts.lines > 0 then
    local oldest
    for _, line in ipairs(opts.lines) do
      local t = Log.TimeOf(now, line.years, line.months, line.days, line.hours)
      if not oldest or t < oldest then
        oldest = t
      end
    end
    -- The log is capped, so rows near and before its oldest line can be real deposits it no
    -- longer shows. Only trust the log from a safe margin after its oldest line; older rows (and
    -- rows the log claims) are not touched by it.
    local cutoff = oldest + Ledger.GUILDBANK_TOLERANCE
    local r = Ledger.ReconcileWithLog(entries, Log.ToDeposits(opts.lines, now), cutoff, now, {
      eventId = event.id,
    })
    entries = r.entries
    for _, id in ipairs(r.removedIds) do
      removedIds[#removedIds + 1] = id
    end
    -- Rows inside the window are settled by the log: the heuristic only looks at older rows and
    -- never at rows the log confirms (two real identical deposits stay two rows).
    dedupeOpts.before = cutoff
    dedupeOpts.skip = r.claimed
  end
  local d = Ledger.DedupeGuildBank(entries, now, dedupeOpts)
  entries = d.entries
  for _, id in ipairs(d.removedIds) do
    removedIds[#removedIds + 1] = id
  end
  local result = { removed = #removedIds, removedIds = removedIds, applied = false }
  if opts.dryRun or #removedIds == 0 then
    return result
  end
  if deps.setContributions then
    deps.setContributions(entries)
  end
  result.applied = true
  if deps.broadcastLedgerEntry then
    -- Tell peers about every removed row, and about kept rows that got a more precise time.
    local send = {}
    for _, id in ipairs(removedIds) do
      send[id] = true
    end
    for _, id in ipairs(d.changedIds) do
      send[id] = true
    end
    for _, row in ipairs(entries) do
      if send[row.id] then
        deps.broadcastLedgerEntry(row)
      end
    end
  end
  return result
end

-- Mesh merge: every installed client stores the id-union replica.
-- UI still gates view via Roles.CanViewLedger. Addon messages are not signed;
-- a malicious peer can forge rows (documented in SYNC.md).
-- Rows stamped with resetEpoch < local epoch are dropped so a post-RESET HELLO
-- cannot refill wiped ledgers from peers that never saw the wipe.
function UC.MergeRemoteLedger(deps, remoteEntries, senderName, senderRankIndex)
  local Ledger = Domain().Ledger
  local event = deps.getEvent and deps.getEvent() or nil
  if not event then
    return nil, "no_event"
  end
  if not senderName or tostring(senderName) == "" then
    return nil, "bad_sender"
  end
  local localEpoch = 0
  if deps.getResetEpoch then
    localEpoch = tonumber(deps.getResetEpoch()) or 0
  end
  local accepted = {}
  for _, entry in ipairs(remoteEntries or {}) do
    local entryEpoch = tonumber(entry and entry.resetEpoch) or 0
    -- Keep equal epoch (same wipe generation); reject older generations only.
    -- A removal (copper 0) replaces a donation on every peer, so only officers may send one.
    local removal = entry and (tonumber(entry.copper) or 0) <= 0
    if removal and not Domain().Roles.CanManageFundraiser(senderRankIndex, event) then
      entryEpoch = -1
    end
    if entryEpoch >= localEpoch then
      accepted[#accepted + 1] = entry
    end
  end
  if #accepted == 0 then
    return (deps.getContributions and deps.getContributions()) or {}, false
  end
  local localList = (deps.getContributions and deps.getContributions()) or {}
  local merged = Ledger.Merge(localList, accepted)
  -- Changed when a row is new or any row differs (an edit may change only the name or the note,
  -- leaving the count and the sum alone).
  local byId = {}
  for _, row in ipairs(localList) do
    byId[row.id] = row
  end
  local changed = #merged ~= #localList
  for _, row in ipairs(merged) do
    local old = byId[row.id]
    if not old
      or old.at ~= row.at
      or old.copper ~= row.copper
      or old.name ~= row.name
      or old.detail ~= row.detail
      or old.kind ~= row.kind
    then
      changed = true
      break
    end
  end
  if changed and deps.setContributions then
    deps.setContributions(merged)
  end
  return merged, changed
end

-- Does the stored campaign belong to the guild this character is in? SavedVariables are account-wide,
-- so an alt in another guild (or none) must not show, send or accept the main character's campaign.
-- Returns "ok" | "no_guild" | "unknown" (guild name not loaded yet) | "mismatch".
-- Without a stored event there is nothing to protect ("ok"); events stored before the guild was
-- recorded are bound to the first guild that loads them.
function UC.GuildScope(deps)
  local event = deps.getEvent and deps.getEvent() or nil
  if not event then
    return "ok"
  end
  if deps.requireGuildMatch and deps.requireGuildMatch() == false then
    return "ok"
  end
  if deps.isInGuild and not deps.isInGuild() then
    return "no_guild"
  end
  local live = deps.getGuildName and deps.getGuildName() or nil
  if not live then
    return "unknown"
  end
  local stored = deps.getEventGuild and deps.getEventGuild() or nil
  if stored and stored ~= live then
    return "mismatch"
  end
  if not stored and deps.setEventGuild then
    deps.setEventGuild(live)
  end
  return "ok"
end

-- Donor title key for a guild member's tooltip, or nil when none may be shown. Titles of other
-- players come from ledger rows, so they follow the ledger rank gate: officers see everyone's,
-- everyone sees their own.
function UC.TooltipTitleKey(deps, playerName, isSelf)
  local event = deps.getEvent and deps.getEvent() or nil
  if not event then
    return nil
  end
  if not isSelf then
    local Roles = Domain().Roles
    local myRank = deps.getPlayerRankIndex and deps.getPlayerRankIndex() or nil
    if not Roles.CanViewLedger(event, myRank, deps.getPlayerName and deps.getPlayerName() or nil) then
      return nil
    end
  end
  local donated = Domain().Reminder.DonorTotal(deps.getContributions and deps.getContributions() or {}, playerName, event.id)
  return Domain().Titles.KeyFor(donated, tonumber(event.goalCopper) or 0)
end

function UC.ShouldShowReminder(deps, now)
  local Reminder = Domain().Reminder
  local event = deps.getEvent and deps.getEvent() or nil
  local state = deps.getReminderState and deps.getReminderState() or {}
  local me = deps.getPlayerName and deps.getPlayerName() or nil
  -- "Only backup" members keep the addon for sync and never get the popup.
  if deps.isBackupOnly and deps.isBackupOnly() then
    return false, event
  end
  if event and UC.GuildScope(deps) ~= "ok" then
    return false, event
  end
  local donorTotal = 0
  if event and deps.getContributions then
    donorTotal = Reminder.DonorTotal(deps.getContributions(), me, event.id)
  end
  return Reminder.ShouldRemind(now, event, state, donorTotal), event
end

function UC.DismissReminder(deps, now, eventId)
  local Reminder = Domain().Reminder
  local state = deps.getReminderState and deps.getReminderState() or {}
  state = Reminder.MarkDismissed(state, now, eventId)
  if deps.setReminderState then
    deps.setReminderState(state)
  end
  return state
end

function UC.ListMissingInstalls(deps, now)
  local roster = (deps.getRoster and deps.getRoster()) or {}
  local presence = (deps.getPresence and deps.getPresence()) or {}
  local stale = tonumber(deps.presenceStale) or 600
  now = tonumber(now) or 0
  local missing = {}
  for _, member in ipairs(roster) do
    if member.online then
      local p = presence[member.guid] or presence[member.name]
      local lastHello = p and tonumber(p.lastHello) or 0
      if lastHello <= 0 or (now - lastHello) > stale then
        missing[#missing + 1] = {
          name = member.name,
          guid = member.guid,
          status = lastHello > 0 and "unknown" or "missing",
        }
      end
    end
  end
  return missing
end

function UC.GetLedger(deps, eventId)
  local Ledger = Domain().Ledger
  local Roles = Domain().Roles
  local event = deps.getEvent and deps.getEvent() or nil
  local me = deps.getPlayerName and deps.getPlayerName() or nil
  local myRank = deps.getPlayerRankIndex and deps.getPlayerRankIndex() or nil
  if event and not Roles.CanViewLedger(event, myRank, me) then
    return {}, 0
  end
  local list = (deps.getContributions and deps.getContributions()) or {}
  local filtered = Ledger.FilterByEvent(list, eventId)
  return filtered, Ledger.TotalCopper(filtered)
end

local function canViewLedgerNow(deps, event)
  local Roles = Domain().Roles
  local me = deps.getPlayerName and deps.getPlayerName() or nil
  local myRank = deps.getPlayerRankIndex and deps.getPlayerRankIndex() or nil
  if event then
    return Roles.CanViewLedger(event, myRank, me)
  end
  -- No active event (e.g. after End event): officers may still read archived summaries.
  return Roles.CanManageFundraiser(myRank, nil)
end

-- Ledger window model (today's view gate). Returns nil, "no_access" when not allowed.
function UC.GetLedgerView(deps)
  local event = deps.getEvent and deps.getEvent() or nil
  if not canViewLedgerNow(deps, event) then
    return nil, "no_access"
  end
  local rows = (deps.getContributions and deps.getContributions()) or {}
  local archives = (deps.getArchives and deps.getArchives()) or {}
  return Domain().LedgerView.Build(event, rows, archives)
end

-- Text that "Set MOTD" would publish (also used for the confirm dialog).
function UC.PrepareMotd(deps)
  local event = deps.getEvent and deps.getEvent() or nil
  if not event then
    return nil, "no_event"
  end
  if not canViewLedgerNow(deps, event) then
    return nil, "no_access"
  end
  local LV = Domain().LedgerView
  local view = UC.GetLedgerView(deps)
  -- Donors of the excluded guild rank (rank 0, the guild master) stay in the total but are not
  -- the "top contributor". Unknown ranks (not in the guild roster) count.
  local excluded = Fundraiser.Config and Fundraiser.Config.LEADERBOARD_EXCLUDED_RANK
  local skip
  if excluded ~= nil and deps.getDonorRankIndex then
    skip = function(name)
      return deps.getDonorRankIndex(name) == excluded
    end
  end
  local top = LV.TopContributors(view.active.rows, { skip = skip })[1]
  return LV.MotdText(event, view.active.total, top)
end

function UC.SetMotd(deps)
  local text, err = UC.PrepareMotd(deps)
  if not text then
    return nil, err
  end
  if not (deps.canEditMotd and deps.canEditMotd()) then
    return nil, "cannot_edit_motd"
  end
  -- Adapter returns false when the client API is missing or refuses.
  if not deps.setMotd or deps.setMotd(text) == false then
    return nil, "set_failed"
  end
  return text
end

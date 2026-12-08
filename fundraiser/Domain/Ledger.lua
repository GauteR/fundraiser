-- Domain: guild donation ledger with id-based merge (union / newer wins).
Fundraiser = Fundraiser or {}
Fundraiser.Domain = Fundraiser.Domain or {}

local Ledger = {}
Fundraiser.Domain.Ledger = Ledger

local function trim(s)
  if type(s) ~= "string" then
    return ""
  end
  return (s:gsub("^%s+", ""):gsub("%s+$", ""))
end

-- Build a stable entry. id optional; derived from kind/name/copper/at/detail when missing.
function Ledger.CreateEntry(fields)
  fields = fields or {}
  local kind = trim(fields.kind or "")
  -- manual = donation entered by hand by an officer (e.g. gold traded in person).
  -- guildbank = gold deposited to the guild vault (donor self-report or officer import).
  -- mail / ah = legacy rows from before the addon was slimmed; kept readable.
  if kind ~= "mail" and kind ~= "ah" and kind ~= "manual" and kind ~= "guildbank" then
    return nil, "bad_kind"
  end
  local eventId = trim(fields.eventId or "")
  if eventId == "" then
    return nil, "bad_event"
  end
  local copper = tonumber(fields.copper) or 0
  if copper < 0 then
    return nil, "bad_copper"
  end
  local at = tonumber(fields.at) or 0
  local name = trim(fields.name or "")
  local detail = trim(fields.detail or "")
  local id = trim(fields.id or "")
  if id == "" then
    id = string.format("%s:%s:%d:%d:%s", kind, name, copper, at, detail)
  end
  return {
    id = id,
    kind = kind,
    name = name,
    detail = detail,
    copper = copper,
    eventId = eventId,
    at = at,
  }
end

-- Deterministic id for a guild bank deposit so the donor's own row and an officer's import of the
-- money log merge into one row. The log only knows the hour, so the time is bucketed to the hour.
-- Returns nil when the donor is empty.
function Ledger.GuildBankId(donor, copper, at)
  local Roles = Fundraiser.Domain.Roles
  local name = Roles and Roles.NormalizeName(donor)
  if not name then
    return nil
  end
  local bucket = math.floor((tonumber(at) or 0) / 3600)
  return string.format("guildbank:%s:%d:%d", name, math.floor(tonumber(copper) or 0), bucket)
end

-- A removed row stays in the list as a tombstone: same id, copper 0, a newer `at` and the marker
-- detail. The id-union merge then carries the removal to every peer and an old copy of the row
-- cannot come back. Only rows with the marker are tombstones (a plain copper 0 row stays visible).
Ledger.TOMBSTONE_DETAIL = "[removed]"

function Ledger.IsTombstone(row)
  return type(row) == "table"
    and (tonumber(row.copper) or 0) <= 0
    and row.detail == Ledger.TOMBSTONE_DETAIL
end

-- The money log only knows a whole-hour age, so an import's reconstructed time is off by up to two
-- hours (truncated age + floor to the hour) and differs between imports. Rows for the same deposit
-- are therefore matched by donor + amount within this tolerance instead of by exact time.
Ledger.GUILDBANK_TOLERANCE = 2 * 3600

-- A guildbank row's time is "precise" when it was not floored to the hour (the donor's own row).
local function isPrecise(row)
  return (tonumber(row.at) or 0) % 3600 ~= 0
end
Ledger.IsPreciseTime = isPrecise

-- Index of the live guildbank row for the same donor and amount closest in time to `at` that is
-- not claimed. nil if none. opts (all optional):
--   tolerance        seconds, default GUILDBANK_TOLERANCE
--   preciseTolerance seconds; rows with a precise time (the donor's own) only match this closely
--   claimed          set of row indexes already matched to another deposit
--   eventId          only rows of this event
--   matchManual      also match `manual` rows (an officer's hand-entered copy of the deposit)
--   manualOnly       match `manual` rows only
function Ledger.FindGuildBankMatch(entries, donor, copper, at, opts)
  local Roles = Fundraiser.Domain.Roles
  local name = Roles and Roles.NormalizeName(donor)
  if not name or type(entries) ~= "table" then
    return nil
  end
  opts = opts or {}
  copper = math.floor(tonumber(copper) or 0)
  at = tonumber(at) or 0
  local tolerance = tonumber(opts.tolerance) or Ledger.GUILDBANK_TOLERANCE
  local best, bestDist
  for i, row in ipairs(entries) do
    if ((row.kind == "guildbank" and not opts.manualOnly)
      or (row.kind == "manual" and (opts.matchManual or opts.manualOnly)))
      and not Ledger.IsTombstone(row)
      and not (opts.claimed and opts.claimed[i])
      and (not opts.eventId or row.eventId == opts.eventId)
      and math.floor(tonumber(row.copper) or 0) == copper
      and Roles.NormalizeName(row.name) == name
    then
      local limit = tolerance
      if opts.preciseTolerance and isPrecise(row) then
        limit = opts.preciseTolerance
      end
      local dist = math.abs((tonumber(row.at) or 0) - at)
      if dist <= limit and (not bestDist or dist < bestDist) then
        best, bestDist = i, dist
      end
    end
  end
  return best
end

-- A manual row is stamped when the officer typed it in, often a day or two after the deposit, so it
-- matches a log deposit over a wider window than a bank row does.
Ledger.MANUAL_TOLERANCE = 3 * 86400

-- Index of the row that already stands for a money log deposit, or nil: first the closest bank row
-- (donor + amount within GUILDBANK_TOLERANCE), then a hand-entered manual row (within
-- MANUAL_TOLERANCE). opts: claimed (set of row indexes already matched), eventId.
function Ledger.MatchDeposit(entries, deposit, opts)
  opts = opts or {}
  local idx = Ledger.FindGuildBankMatch(entries, deposit.name, deposit.copper, deposit.at, {
    claimed = opts.claimed,
    eventId = opts.eventId,
  })
  if idx then
    return idx
  end
  return Ledger.FindGuildBankMatch(entries, deposit.name, deposit.copper, deposit.at, {
    claimed = opts.claimed,
    eventId = opts.eventId,
    manualOnly = true,
    tolerance = Ledger.MANUAL_TOLERANCE,
  })
end

-- Id for a new guildbank row: the bucketed id, with a counter when that id is already taken (two
-- real deposits of the same amount by one donor in the same hour must stay two rows).
function Ledger.UniqueGuildBankId(entries, donor, copper, at)
  local base = Ledger.GuildBankId(donor, copper, at)
  if not base then
    return nil
  end
  local taken = {}
  for _, row in ipairs(entries or {}) do
    taken[row.id] = true
  end
  if not taken[base] then
    return base
  end
  local n = 2
  while taken[base .. ":" .. n] do
    n = n + 1
  end
  return base .. ":" .. n
end

local function copyRows(entries)
  local out = {}
  for i, row in ipairs(entries or {}) do
    local copy = {}
    for k, v in pairs(row) do
      copy[k] = v
    end
    out[i] = copy
  end
  return out
end

-- Turn a (copied) row into a tombstone that is newer than the row it replaces.
local function tombstone(row, now)
  row.at = math.max(tonumber(now) or 0, (tonumber(row.at) or 0) + 1)
  row.copper = 0
  row.detail = Ledger.TOMBSTONE_DETAIL
end

local function findIndex(entries, id)
  for i, row in ipairs(entries or {}) do
    if row.id == id then
      return i
    end
  end
  return nil
end

-- Edit one live row by id. Keeps id, kind and eventId; `at` is bumped past the old value so the
-- edit wins the id-union merge on every peer even when made in the same second as the original.
-- fields: name, copper (> 0), detail; omitted fields keep their value. Only manual rows can be
-- edited: an edit moves `at`, and a guildbank row's `at` is the deposit time that the money log
-- import and Reconcile match on (delete a bank row instead). Legacy rows and tombstones cannot.
-- Pure: returns { entries = new list, entry = edited row } | nil, reason.
function Ledger.EditEntry(entries, id, fields, now)
  local i = findIndex(entries, id)
  if not i then
    return nil, "not_found"
  end
  local row = entries[i]
  if Ledger.IsTombstone(row) then
    return nil, "not_found"
  end
  if row.kind ~= "manual" then
    return nil, "not_editable"
  end
  fields = fields or {}
  local name = fields.name ~= nil and trim(fields.name) or row.name
  if name == "" then
    return nil, "bad_name"
  end
  local copper = fields.copper ~= nil and math.floor(tonumber(fields.copper) or 0) or row.copper
  if copper <= 0 then
    return nil, "bad_copper"
  end
  local detail = fields.detail ~= nil and trim(fields.detail) or row.detail
  if detail == Ledger.TOMBSTONE_DETAIL then
    return nil, "bad_detail"
  end
  local out = copyRows(entries)
  local edited = out[i]
  edited.name, edited.copper, edited.detail = name, copper, detail
  edited.at = math.max(tonumber(now) or 0, (tonumber(row.at) or 0) + 1)
  return { entries = out, entry = edited }
end

-- Remove one live row by id: it becomes a tombstone (see tombstone()) that peers merge in.
-- Pure: returns { entries = new list, entry = the tombstone } | nil, reason.
function Ledger.RemoveEntry(entries, id, now)
  local i = findIndex(entries, id)
  if not i or Ledger.IsTombstone(entries[i]) then
    return nil, "not_found"
  end
  local out = copyRows(entries)
  tombstone(out[i], now)
  return { entries = out, entry = out[i] }
end

-- Make the ledger agree with the officer's current money log (the truth) for the log's window:
-- every log deposit claims one live guildbank row (closest in time); live guildbank rows from
-- `windowStart` on that no deposit claims are duplicates or phantoms and become tombstones. The
-- caller passes a windowStart that is safely inside the log (the log is capped, so rows near and
-- before its oldest line may be real deposits it no longer shows). Pure, like DedupeGuildBank.
-- deposits: { { name, copper, at } }. opts: { eventId, tolerance }.
-- Returns { entries, removed, removedIds, claimed = set of ids claimed by the log }.
function Ledger.ReconcileWithLog(entries, deposits, windowStart, now, opts)
  opts = opts or {}
  local out = copyRows(entries)
  local claimed = {}
  local sorted = {}
  for _, d in ipairs(deposits or {}) do
    sorted[#sorted + 1] = d
  end
  table.sort(sorted, function(a, b)
    return (tonumber(a.at) or 0) < (tonumber(b.at) or 0)
  end)
  for _, d in ipairs(sorted) do
    local idx = Ledger.FindGuildBankMatch(out, d.name, d.copper, d.at, {
      tolerance = opts.tolerance,
      claimed = claimed,
      eventId = opts.eventId,
    })
    if idx then
      claimed[idx] = true
    end
  end
  local removedIds, claimedIds = {}, {}
  local start = tonumber(windowStart)
  for i, row in ipairs(out) do
    if claimed[i] then
      claimedIds[row.id] = true
    elseif start and row.kind == "guildbank" and not Ledger.IsTombstone(row)
      and (not opts.eventId or row.eventId == opts.eventId)
      and (tonumber(row.at) or 0) >= start
    then
      removedIds[#removedIds + 1] = row.id
      tombstone(row, now)
    end
  end
  table.sort(removedIds)
  return { entries = out, removed = #removedIds, removedIds = removedIds, claimed = claimedIds }
end

-- Collapse duplicate guildbank rows left by the old import: same donor and amount closer in time
-- than the tolerance, where at least one of the two has an hour-floored time (an import row).
-- Two rows with precise times are two real self-reported deposits and are never merged. Keeps the
-- earliest id and the most precise time; the others become tombstones stamped `now`. Other kinds
-- are never touched. opts: { tolerance, before = only rows older than this take part,
-- skip = set of row ids that must stay (e.g. rows claimed by the money log) }.
-- Pure: returns { entries = new list, removed = n, removedIds = {...}, changedIds = {...} }
-- (changedIds: kept rows whose time was made more precise); the input is not modified.
function Ledger.DedupeGuildBank(entries, now, opts)
  opts = opts or {}
  local tolerance = tonumber(opts.tolerance) or Ledger.GUILDBANK_TOLERANCE
  local Roles = Fundraiser.Domain.Roles
  local out = copyRows(entries)
  local groups, order = {}, {}
  for _, copy in ipairs(out) do
    local name = copy.kind == "guildbank" and not Ledger.IsTombstone(copy) and Roles.NormalizeName(copy.name)
    if name
      and not (opts.skip and opts.skip[copy.id])
      and (not opts.before or (tonumber(copy.at) or 0) < opts.before)
    then
      local key = name .. "|" .. math.floor(tonumber(copy.copper) or 0) .. "|" .. tostring(copy.eventId)
      if not groups[key] then
        groups[key] = {}
        order[#order + 1] = key
      end
      table.insert(groups[key], copy)
    end
  end
  local removedIds, changed = {}, {}
  for _, key in ipairs(order) do
    local rows = groups[key]
    table.sort(rows, function(a, b)
      local aa, ba = tonumber(a.at) or 0, tonumber(b.at) or 0
      if aa ~= ba then
        return aa < ba
      end
      return tostring(a.id) < tostring(b.id)
    end)
    local keeper
    for _, row in ipairs(rows) do
      local isDuplicate = keeper
        and (tonumber(row.at) or 0) - (tonumber(keeper.at) or 0) <= tolerance
        and not (isPrecise(row) and isPrecise(keeper))
      if isDuplicate then
        if isPrecise(row) and not isPrecise(keeper) then
          keeper.at = row.at
          changed[keeper.id] = true
        end
        removedIds[#removedIds + 1] = row.id
        tombstone(row, now)
      else
        keeper = row
      end
    end
  end
  table.sort(removedIds)
  local changedIds = {}
  for id in pairs(changed) do
    changedIds[#changedIds + 1] = id
  end
  table.sort(changedIds)
  return { entries = out, removed = #removedIds, removedIds = removedIds, changedIds = changedIds }
end

function Ledger.FilterByEvent(entries, eventId)
  local out = {}
  if type(entries) ~= "table" or not eventId then
    return out
  end
  for _, row in ipairs(entries) do
    if row.eventId == eventId and not Ledger.IsTombstone(row) then
      out[#out + 1] = row
    end
  end
  return out
end

function Ledger.TotalCopper(entries)
  local sum = 0
  if type(entries) ~= "table" then
    return 0
  end
  for _, row in ipairs(entries) do
    sum = sum + (tonumber(row.copper) or 0)
  end
  return sum
end

-- Insert or replace by id (newer at wins; equal at keeps higher copper).
function Ledger.Upsert(entries, entry)
  entries = entries or {}
  if not entry or not entry.id then
    return entries, false
  end
  for i, row in ipairs(entries) do
    if row.id == entry.id then
      local ea, ra = tonumber(entry.at) or 0, tonumber(row.at) or 0
      if ea > ra or (ea == ra and (tonumber(entry.copper) or 0) > (tonumber(row.copper) or 0)) then
        entries[i] = entry
        return entries, true
      end
      return entries, false
    end
  end
  entries[#entries + 1] = entry
  return entries, true
end

-- Union merge like a repo merge: keep every id; conflicts → newer at / richer copper.
function Ledger.Merge(localEntries, remoteEntries)
  local byId = {}
  local function consider(list)
    if type(list) ~= "table" then
      return
    end
    for _, row in ipairs(list) do
      if row and row.id then
        local cur = byId[row.id]
        if not cur then
          byId[row.id] = row
        else
          local ra, ca = tonumber(row.at) or 0, tonumber(cur.at) or 0
          if ra > ca or (ra == ca and (tonumber(row.copper) or 0) > (tonumber(cur.copper) or 0)) then
            byId[row.id] = row
          end
        end
      end
    end
  end
  consider(localEntries)
  consider(remoteEntries)
  local out = {}
  for _, row in pairs(byId) do
    out[#out + 1] = row
  end
  table.sort(out, function(a, b)
    local aa, ba = tonumber(a.at) or 0, tonumber(b.at) or 0
    if aa ~= ba then
      return aa < ba
    end
    return tostring(a.id) < tostring(b.id)
  end)
  return out
end

function Ledger.Fingerprint(entries)
  entries = entries or {}
  local n = #entries
  local sum = Ledger.TotalCopper(entries)
  local maxAt = 0
  for _, row in ipairs(entries) do
    local at = tonumber(row.at) or 0
    if at > maxAt then
      maxAt = at
    end
  end
  return n, sum, maxAt
end

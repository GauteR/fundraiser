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

-- A removed row stays in the list as a tombstone: same id, copper 0, newer `at`. The id-union merge
-- then carries the removal to every peer and an old copy of the row cannot come back.
function Ledger.IsTombstone(row)
  return type(row) == "table" and (tonumber(row.copper) or 0) <= 0
end

-- The money log only knows a whole-hour age, so an import's reconstructed time is off by up to two
-- hours (truncated age + floor to the hour) and differs between imports. Rows for the same deposit
-- are therefore matched by donor + amount within this tolerance instead of by exact time.
Ledger.GUILDBANK_TOLERANCE = 2 * 3600

-- Index of the live guildbank row for the same donor and amount closest in time to `at` (within
-- `tolerance`, default GUILDBANK_TOLERANCE) that is not in `claimed` (set of indexes). nil if none.
function Ledger.FindGuildBankMatch(entries, donor, copper, at, tolerance, claimed)
  local Roles = Fundraiser.Domain.Roles
  local name = Roles and Roles.NormalizeName(donor)
  if not name or type(entries) ~= "table" then
    return nil
  end
  copper = math.floor(tonumber(copper) or 0)
  at = tonumber(at) or 0
  tolerance = tonumber(tolerance) or Ledger.GUILDBANK_TOLERANCE
  local best, bestDist
  for i, row in ipairs(entries) do
    if row.kind == "guildbank"
      and not (claimed and claimed[i])
      and math.floor(tonumber(row.copper) or 0) == copper
      and Roles.NormalizeName(row.name) == name
    then
      local dist = math.abs((tonumber(row.at) or 0) - at)
      if dist <= tolerance and (not bestDist or dist < bestDist) then
        best, bestDist = i, dist
      end
    end
  end
  return best
end

-- A guildbank row's time is "precise" when it was not floored to the hour (the donor's own row).
local function isPrecise(row)
  return (tonumber(row.at) or 0) % 3600 ~= 0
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

-- Turn a (copied) row into a tombstone that is newer than the row it replaces.
local function tombstone(row, now)
  row.at = math.max(tonumber(now) or 0, (tonumber(row.at) or 0) + 1)
  row.copper = 0
end

-- Make the ledger agree with the officer's current money log (the truth): every log deposit claims
-- one live guildbank row (closest in time); live guildbank rows inside the log's window that no
-- deposit claims are duplicates or phantoms and become tombstones. Rows older than the window
-- (`windowStart`, the oldest log line) are left for DedupeGuildBank. Pure, like DedupeGuildBank.
-- deposits: { { name, copper, at } }.
function Ledger.ReconcileWithLog(entries, deposits, windowStart, now, tolerance)
  local out = {}
  for i, row in ipairs(entries or {}) do
    local copy = {}
    for k, v in pairs(row) do
      copy[k] = v
    end
    out[i] = copy
  end
  local claimed = {}
  local sorted = {}
  for _, d in ipairs(deposits or {}) do
    sorted[#sorted + 1] = d
  end
  table.sort(sorted, function(a, b)
    return (tonumber(a.at) or 0) < (tonumber(b.at) or 0)
  end)
  for _, d in ipairs(sorted) do
    local idx = Ledger.FindGuildBankMatch(out, d.name, d.copper, d.at, tolerance, claimed)
    if idx then
      claimed[idx] = true
    end
  end
  local removedIds = {}
  local start = tonumber(windowStart)
  for i, row in ipairs(out) do
    if start and row.kind == "guildbank" and not Ledger.IsTombstone(row) and not claimed[i]
      and (tonumber(row.at) or 0) >= start
    then
      removedIds[#removedIds + 1] = row.id
      tombstone(row, now)
    end
  end
  table.sort(removedIds)
  return { entries = out, removed = #removedIds, removedIds = removedIds }
end

-- Collapse duplicate guildbank rows left by the old import: same donor and amount closer in time
-- than the tolerance. Keeps the earliest id (the older row, so peers that have it agree) and the most
-- precise time; the others become tombstones stamped `now`. Other kinds are never touched.
-- Pure: returns { entries = new list, removed = n, removedIds = {...} }; the input is not modified.
function Ledger.DedupeGuildBank(entries, now, tolerance)
  tolerance = tonumber(tolerance) or Ledger.GUILDBANK_TOLERANCE
  local Roles = Fundraiser.Domain.Roles
  local out, groups, order = {}, {}, {}
  for i, row in ipairs(entries or {}) do
    local copy = {}
    for k, v in pairs(row) do
      copy[k] = v
    end
    out[i] = copy
    local name = row.kind == "guildbank" and not Ledger.IsTombstone(row) and Roles.NormalizeName(row.name)
    if name then
      local key = name .. "|" .. math.floor(tonumber(row.copper) or 0) .. "|" .. tostring(row.eventId)
      if not groups[key] then
        groups[key] = {}
        order[#order + 1] = key
      end
      table.insert(groups[key], copy)
    end
  end
  local removedIds = {}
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
      if keeper and (tonumber(row.at) or 0) - (tonumber(keeper.at) or 0) <= tolerance then
        -- duplicate of keeper: keep the precise time on the keeper, tombstone this row
        if isPrecise(row) and not isPrecise(keeper) then
          keeper.at = row.at
        end
        removedIds[#removedIds + 1] = row.id
        tombstone(row, now)
      else
        keeper = row
      end
    end
  end
  table.sort(removedIds)
  return { entries = out, removed = #removedIds, removedIds = removedIds }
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

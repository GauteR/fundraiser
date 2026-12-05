-- Domain: pure view-model helpers for the admin window (no frames, no client API).
-- The window renders these tables; tests exercise them outside the game client.
-- Ledger row details belong in the dedicated ledger window (#15), not here.
Fundraiser = Fundraiser or {}
Fundraiser.Domain = Fundraiser.Domain or {}

local AdminSummary = {}
Fundraiser.Domain.AdminSummary = AdminSummary

local DEFAULT_MAX_BARS = 12

-- Status line data for the active event (nil event = nothing published yet).
function AdminSummary.EventStatus(event)
  if type(event) ~= "table" then
    return {
      hasEvent = false,
      name = "",
      revision = 0,
      publisher = "",
      startedAt = 0,
      goalCopper = 0,
      goalNote = "",
    }
  end
  return {
    hasEvent = true,
    name = event.name or "",
    revision = tonumber(event.revision) or 0,
    publisher = event.publisher or "",
    -- Unix time the event was published (0 = unknown, e.g. a legacy event).
    startedAt = math.max(0, math.floor(tonumber(event.publishedAt) or 0)),
    goalCopper = math.floor(tonumber(event.goalCopper) or 0),
    goalNote = event.goal or "",
  }
end

-- Ledger status for the admin window: count + total only (no row preview).
function AdminSummary.Ledger(rows, total)
  rows = type(rows) == "table" and rows or {}
  return {
    count = #rows,
    total = tonumber(total) or 0,
  }
end

-- Progress toward the numeric fundraising goal.
function AdminSummary.Progress(total, goalCopper)
  total = tonumber(total) or 0
  if total < 0 then
    total = 0
  end
  goalCopper = math.floor(tonumber(goalCopper) or 0)
  local percent = 0
  if goalCopper > 0 then
    percent = (total / goalCopper) * 100
  end
  local capped = percent
  if capped > 100 then
    capped = 100
  elseif capped < 0 then
    capped = 0
  end
  local remaining = 0
  if goalCopper > total then
    remaining = goalCopper - total
  end
  return {
    total = total,
    goal = goalCopper,
    remaining = remaining,
    percent = percent,
    cappedPercent = capped,
    hasGoal = goalCopper > 0,
  }
end

-- Initials for a donor name: first letter of each word, upper case, at most three
-- ("First Last" -> "FL"). Forever names have spaces, so "Mary Jane" is "MJ". Empty -> "?".
function AdminSummary.Initials(name)
  local out = {}
  for word in tostring(name or ""):gmatch("%S+") do
    local first = word:match("^[\1-\127\194-\244][\128-\191]*")
    if first then
      out[#out + 1] = first:upper()
    end
    if #out >= 3 then
      break
    end
  end
  if #out == 0 then
    return "?"
  end
  return table.concat(out)
end

-- Amount donated per donor for the bar chart (largest first). Rows of the same donor
-- (any ledger kind, realm suffix ignored) are summed; rows without copper are skipped.
-- Returns { bars = { { name, initials, copper } ... up to maxBars }, maxY, total,
-- hiddenCount, hiddenCopper } where hidden* describe donors that did not fit.
function AdminSummary.DonorBars(rows, maxBars)
  rows = type(rows) == "table" and rows or {}
  maxBars = math.floor(tonumber(maxBars) or DEFAULT_MAX_BARS)
  if maxBars < 1 then
    maxBars = DEFAULT_MAX_BARS
  end
  local Roles = Fundraiser.Domain and Fundraiser.Domain.Roles

  local byKey = {}
  local donors = {}
  local total = 0
  for _, row in ipairs(rows) do
    local copper = math.floor(tonumber(row.copper) or 0)
    if copper > 0 then
      local raw = tostring(row.name or "")
      local display = (Roles and Roles.DisplayName(raw)) or raw:gsub("^%s+", ""):gsub("%s+$", "")
      local key = (Roles and Roles.NormalizeName(raw)) or display:lower()
      local donor = byKey[key]
      if not donor then
        donor = { name = display, key = key, copper = 0 }
        byKey[key] = donor
        donors[#donors + 1] = donor
      end
      donor.copper = donor.copper + copper
      total = total + copper
    end
  end
  table.sort(donors, function(a, b)
    if a.copper ~= b.copper then
      return a.copper > b.copper
    end
    return a.key < b.key
  end)

  local bars = {}
  local hiddenCount, hiddenCopper = 0, 0
  for i, donor in ipairs(donors) do
    if i <= maxBars then
      bars[i] = { name = donor.name, initials = AdminSummary.Initials(donor.name), copper = donor.copper }
    else
      hiddenCount = hiddenCount + 1
      hiddenCopper = hiddenCopper + donor.copper
    end
  end
  local maxY = bars[1] and bars[1].copper or 1
  if maxY < 1 then
    maxY = 1
  end
  return {
    bars = bars,
    maxY = maxY,
    total = total,
    hiddenCount = hiddenCount,
    hiddenCopper = hiddenCopper,
  }
end

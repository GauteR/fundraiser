-- Domain: who may view/write/accept ledger replicas.
-- Forever character names are "First Last" (spaces); do not truncate at the first space.
Fundraiser = Fundraiser or {}
Fundraiser.Domain = Fundraiser.Domain or {}

local Roles = {}
Fundraiser.Domain.Roles = Roles

-- Strip a trailing -Realm token only; keep "First Last".
local function stripRealm(name)
  -- "First Last-Realm" or "Name-Realm" → drop realm when it has no spaces.
  local base, realm = name:match("^(.-)%-([%w]+)$")
  if base and realm then
    return base
  end
  return name
end

-- Canonical compare key: full Forever name, lowercased, collapsed spaces.
function Roles.NormalizeName(name)
  if name == nil then
    return nil
  end
  name = tostring(name)
  name = stripRealm(name)
  name = name:gsub("^%s+", ""):gsub("%s+$", "")
  name = name:gsub("%s+", " ")
  if name == "" then
    return nil
  end
  return name:lower()
end

-- Preserve "First Last" casing for storage/display (still strip realm + collapse spaces).
function Roles.DisplayName(name)
  if name == nil then
    return nil
  end
  name = tostring(name)
  name = stripRealm(name)
  name = name:gsub("^%s+", ""):gsub("%s+$", "")
  name = name:gsub("%s+", " ")
  if name == "" then
    return nil
  end
  return name
end

function Roles.IsFullCharacterName(name)
  local n = Roles.NormalizeName(name)
  if not n then
    return false
  end
  local parts = 0
  for _ in n:gmatch("%S+") do
    parts = parts + 1
  end
  return parts >= 2
end

function Roles.NamesEqual(a, b)
  local na, nb = Roles.NormalizeName(a), Roles.NormalizeName(b)
  return na ~= nil and nb ~= nil and na == nb
end

-- Global Options/Config gate (event.minAdminRank is wire-only, ignored locally).
function Roles.GetMinAdminRank()
  return (Fundraiser.Config and tonumber(Fundraiser.Config.DEFAULT_MIN_ADMIN_RANK)) or 0
end

-- Officers (and GM) may open the admin window / publish. Members may not.
function Roles.CanManageFundraiser(rankIndex, _event)
  local Rank = Fundraiser.Domain.Rank
  return Rank.IsAdmin(rankIndex, Roles.GetMinAdminRank())
end

-- Officers (and GM) may view the ledger.
function Roles.CanViewLedger(event, rankIndex, _playerName)
  if not event then
    return false
  end
  return Roles.CanManageFundraiser(rankIndex, event)
end

-- Manual donations (entered by hand) may be added by officers.
function Roles.CanAddManualDonation(event, rankIndex, _playerName)
  if not event then
    return false
  end
  return Roles.CanManageFundraiser(rankIndex, event)
end

-- Officers write ledger rows locally (guild bank rows are self-reported, see #119).
function Roles.CanWriteLedger(event, _playerName, rankIndex)
  if not event then
    return false
  end
  return Roles.CanManageFundraiser(rankIndex, event)
end

function Roles.CanAcceptLedgerFrom(event, _senderName, senderRankIndex)
  if not event then
    return false
  end
  local Rank = Fundraiser.Domain.Rank
  return Rank.IsAdmin(senderRankIndex, Roles.GetMinAdminRank())
end

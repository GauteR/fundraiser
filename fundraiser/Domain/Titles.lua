-- Domain: silly donor titles. Pure bling (popup and main window): no gameplay effect.
-- The title follows the donor's share of the event goal, so it means the same for a 500g and a
-- 500,000g campaign.
Fundraiser = Fundraiser or {}
Fundraiser.Domain = Fundraiser.Domain or {}

local Titles = {}
Fundraiser.Domain.Titles = Titles

-- Ascending by minimum share of the goal, in percent. `key` is the locale key (TITLE_<key>).
-- The first tier is "nothing donated"; any donation at all reaches the second.
Titles.TIERS = {
  { percent = 0, key = "WINDOW_SHOPPER" },
  { percent = 0, key = "POCKET_CHANGE" },
  { percent = 1, key = "COPPER_COLLECTOR" },
  { percent = 2.5, key = "SILVER_SPOON" },
  { percent = 5, key = "GOLD_DIGGER" },
  { percent = 10, key = "VAULT_STUFFER" },
  { percent = 25, key = "DRAGON_HOARDER" },
  { percent = 50, key = "LORD_OF_THE_VAULT" },
}

-- Copper the donor needs for tier `index`, or nil when it cannot be reached (no numeric goal).
local function needCopper(index, goal)
  if index == 1 then
    return 0
  end
  if index == 2 then
    return 1
  end
  if goal <= 0 then
    return nil
  end
  return math.ceil(Titles.TIERS[index].percent * goal / 100)
end

local function reached(index, amount, goal)
  local need = needCopper(index, goal)
  return need ~= nil and amount >= need
end

-- Locale key of the highest tier the donor has reached for this goal (copper).
function Titles.KeyFor(donatedCopper, goalCopper)
  local amount = tonumber(donatedCopper) or 0
  local goal = tonumber(goalCopper) or 0
  local key = Titles.TIERS[1].key
  for i = 1, #Titles.TIERS do
    if reached(i, amount, goal) then
      key = Titles.TIERS[i].key
    end
  end
  return key
end

-- Next tier above the donor's current one: { key, percent, needCopper, remainingCopper }, or nil
-- at the top tier (or when the goal is unknown and only the first donation is left to reach).
function Titles.Next(donatedCopper, goalCopper)
  local amount = tonumber(donatedCopper) or 0
  local goal = tonumber(goalCopper) or 0
  for i = 2, #Titles.TIERS do
    local need = needCopper(i, goal)
    if need ~= nil and amount < need then
      return {
        key = Titles.TIERS[i].key,
        percent = Titles.TIERS[i].percent,
        needCopper = need,
        remainingCopper = need - amount,
      }
    end
  end
  return nil
end

-- Guild line of a unit tooltip: "<guild> - <rank> - <title>". The title part is wrapped in the
-- gold colour escape; `colorHex` ("rrggbb") keeps the original colour of the guild and rank part.
Titles.GOLD_HEX = "ffd100"

function Titles.GuildLine(guildName, rankName, titleText, colorHex)
  local base = guildName or ""
  if rankName and rankName ~= "" then
    base = base .. " - " .. rankName
  end
  if colorHex then
    base = "|cff" .. colorHex .. base .. "|r"
  end
  if not titleText or titleText == "" then
    return base
  end
  return base .. " - |cff" .. Titles.GOLD_HEX .. titleText .. "|r"
end

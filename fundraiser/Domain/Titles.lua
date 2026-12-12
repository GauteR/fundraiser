-- Domain: silly donor titles. Pure bling (popup and main window header): no gameplay effect.
Fundraiser = Fundraiser or {}
Fundraiser.Domain = Fundraiser.Domain or {}

local Titles = {}
Fundraiser.Domain.Titles = Titles

local COPPER_PER_GOLD = 10000

-- Ascending by minimum donated gold. `key` is the locale key (TITLE_<key>).
Titles.TIERS = {
  { gold = 0, key = "WINDOW_SHOPPER" },
  { gold = 1, key = "POCKET_CHANGE" },
  { gold = 10, key = "COPPER_COLLECTOR" },
  { gold = 50, key = "SILVER_SPOON" },
  { gold = 100, key = "GOLD_DIGGER" },
  { gold = 500, key = "VAULT_STUFFER" },
  { gold = 1000, key = "DRAGON_HOARDER" },
  { gold = 5000, key = "LORD_OF_THE_VAULT" },
}

-- Locale key of the highest tier whose threshold the donor has reached.
function Titles.KeyFor(copper)
  local amount = tonumber(copper) or 0
  local key = Titles.TIERS[1].key
  for _, tier in ipairs(Titles.TIERS) do
    if amount >= tier.gold * COPPER_PER_GOLD then
      key = tier.key
    end
  end
  return key
end

-- Next tier above the donor's current one: { key, gold, remainingCopper }, or nil at the top tier.
function Titles.Next(copper)
  local amount = tonumber(copper) or 0
  for _, tier in ipairs(Titles.TIERS) do
    local need = tier.gold * COPPER_PER_GOLD
    if amount < need then
      return { key = tier.key, gold = tier.gold, remainingCopper = need - amount }
    end
  end
  return nil
end

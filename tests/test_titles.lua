-- Pure Lua tests for the silly donor titles.
-- Style: Given / When / Then scenarios.
local root = arg and arg[0] and arg[0]:match("(.+)[/\\]") or "."
local repo = root .. "/.."

dofile(repo .. "/fundraiser/Domain/Titles.lua")

local Titles = Fundraiser.Domain.Titles
local failed = 0

local function assert_eq(a, b, msg)
  if a ~= b then
    failed = failed + 1
    io.stderr:write(string.format("FAIL: %s (%s ~= %s)\n", msg or "assert_eq", tostring(a), tostring(b)))
  end
end

local G = 10000

-- Scenario: the title follows the donated gold, boundaries first
do
  assert_eq(Titles.KeyFor(0), "WINDOW_SHOPPER", "nothing given")
  assert_eq(Titles.KeyFor(nil), "WINDOW_SHOPPER", "nil total")
  assert_eq(Titles.KeyFor(G - 1), "WINDOW_SHOPPER", "just below 1g")
  assert_eq(Titles.KeyFor(G), "POCKET_CHANGE", "exactly 1g")
  assert_eq(Titles.KeyFor(10 * G), "COPPER_COLLECTOR", "10g")
  assert_eq(Titles.KeyFor(100 * G - 1), "SILVER_SPOON", "just below 100g")
  assert_eq(Titles.KeyFor(100 * G), "GOLD_DIGGER", "100g")
  assert_eq(Titles.KeyFor(1000 * G), "DRAGON_HOARDER", "1000g")
  assert_eq(Titles.KeyFor(5000 * G), "LORD_OF_THE_VAULT", "5000g")
  assert_eq(Titles.KeyFor(999999 * G), "LORD_OF_THE_VAULT", "far above the top tier")
end

-- Scenario: tiers are ascending so the lookup is well defined
do
  for i = 2, #Titles.TIERS do
    assert_eq(Titles.TIERS[i].gold > Titles.TIERS[i - 1].gold, true, "ascending at " .. i)
  end
end

-- Scenario: the next tier and the gold still missing
do
  local n = Titles.Next(0)
  assert_eq(n.key, "POCKET_CHANGE", "from zero the next tier is 1g")
  assert_eq(n.remainingCopper, G, "1g to go")
  n = Titles.Next(5 * G)
  assert_eq(n.key, "COPPER_COLLECTOR", "5g: next is 10g tier")
  assert_eq(n.remainingCopper, 5 * G, "5g to go")
  assert_eq(Titles.Next(5000 * G), nil, "top tier has no next")
end

if failed > 0 then
  io.stderr:write(string.format("%d test(s) failed\n", failed))
  os.exit(1)
end
print("titles tests passed")

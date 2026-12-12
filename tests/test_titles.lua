-- Pure Lua tests for the silly donor titles (share of the goal).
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

local GOAL = 1000000 -- 100 gold in copper; 1% = 10000 copper

-- Scenario: the title follows the share of the goal, boundaries first
do
  assert_eq(Titles.KeyFor(0, GOAL), "WINDOW_SHOPPER", "nothing given")
  assert_eq(Titles.KeyFor(nil, GOAL), "WINDOW_SHOPPER", "nil total")
  assert_eq(Titles.KeyFor(1, GOAL), "POCKET_CHANGE", "any donation")
  assert_eq(Titles.KeyFor(9999, GOAL), "POCKET_CHANGE", "just below 1%")
  assert_eq(Titles.KeyFor(10000, GOAL), "COPPER_COLLECTOR", "exactly 1%")
  assert_eq(Titles.KeyFor(25000, GOAL), "SILVER_SPOON", "exactly 2.5%")
  assert_eq(Titles.KeyFor(50000, GOAL), "GOLD_DIGGER", "5%")
  assert_eq(Titles.KeyFor(100000, GOAL), "VAULT_STUFFER", "10%")
  assert_eq(Titles.KeyFor(250000, GOAL), "DRAGON_HOARDER", "25%")
  assert_eq(Titles.KeyFor(499999, GOAL), "DRAGON_HOARDER", "just below 50%")
  assert_eq(Titles.KeyFor(500000, GOAL), "LORD_OF_THE_VAULT", "50%")
  assert_eq(Titles.KeyFor(GOAL * 3, GOAL), "LORD_OF_THE_VAULT", "far above the goal")
end

-- Scenario: the same gold means a different title for a different goal
do
  local gold = 10000 * 500 -- 500g
  assert_eq(Titles.KeyFor(gold, 500 * 10000), "LORD_OF_THE_VAULT", "all of a 500g goal")
  assert_eq(Titles.KeyFor(gold, 500000 * 10000), "POCKET_CHANGE", "tiny share of a huge goal")
end

-- Scenario: without a numeric goal only "any donation" can be told apart
do
  assert_eq(Titles.KeyFor(0, 0), "WINDOW_SHOPPER", "no goal, nothing given")
  assert_eq(Titles.KeyFor(5000000, 0), "POCKET_CHANGE", "no goal, donated")
  assert_eq(Titles.KeyFor(5000000, nil), "POCKET_CHANGE", "nil goal, donated")
end

-- Scenario: tiers are ascending so the lookup is well defined
do
  for i = 2, #Titles.TIERS do
    assert_eq(Titles.TIERS[i].percent >= Titles.TIERS[i - 1].percent, true, "ascending at " .. i)
  end
end

-- Scenario: the next tier and the copper still missing
do
  local n = Titles.Next(0, GOAL)
  assert_eq(n.key, "POCKET_CHANGE", "from zero the next tier is any donation")
  assert_eq(n.remainingCopper, 1, "1 copper to go")
  n = Titles.Next(5000, GOAL)
  assert_eq(n.key, "COPPER_COLLECTOR", "next is 1%")
  assert_eq(n.percent, 1, "percent of the next tier")
  assert_eq(n.remainingCopper, 5000, "5000 copper to 1%")
  assert_eq(Titles.Next(500000, GOAL), nil, "top tier has no next")
  assert_eq(Titles.Next(5, 0), nil, "no goal: nothing further to reach")
end

if failed > 0 then
  io.stderr:write(string.format("%d test(s) failed\n", failed))
  os.exit(1)
end
print("titles tests passed")

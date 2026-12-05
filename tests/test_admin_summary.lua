-- Pure Lua tests for the admin window summary model.
-- Style: Given / When / Then scenarios.
local root = arg and arg[0] and arg[0]:match("(.+)[/\\]") or "."
local repo = root .. "/.."

dofile(repo .. "/fundraiser/Domain/Roles.lua")
dofile(repo .. "/fundraiser/Domain/AdminSummary.lua")

local failed = 0

local function assert_eq(a, b, msg)
  if a ~= b then
    failed = failed + 1
    io.stderr:write(string.format("FAIL: %s (%s ~= %s)\n", msg or "assert_eq", tostring(a), tostring(b)))
  end
end

local function assert_true(v, msg)
  if not v then
    failed = failed + 1
    io.stderr:write("FAIL: " .. (msg or "assert_true") .. "\n")
  end
end

local AdminSummary = Fundraiser.Domain.AdminSummary

-- Scenario: no event published yet
do
  local s = AdminSummary.EventStatus(nil)
  assert_eq(s.hasEvent, false, "no event: hasEvent false")
  assert_eq(s.goalCopper, 0, "no event: goalCopper 0")
  assert_eq(s.goalNote, "", "no event: empty note")
end

-- Scenario: active event includes goal fields
do
  local ev = {
    name = "Raid Fund",
    target = "Bank Alt",
    revision = 3,
    publisher = "Officer One",
    goalCopper = 500000,
    goal = "Tabards",
  }
  local s = AdminSummary.EventStatus(ev)
  assert_eq(s.hasEvent, true, "event: hasEvent")
  assert_eq(s.name, "Raid Fund", "event: name")
  assert_eq(s.revision, 3, "event: revision")
  assert_eq(s.startedAt, 0, "event: no publishedAt means unknown start")
  assert_eq(s.goalCopper, 500000, "event: goalCopper")
  assert_eq(s.goalNote, "Tabards", "event: goalNote")
end

-- Scenario: empty ledger status
do
  local s = AdminSummary.Ledger({}, 0)
  assert_eq(s.count, 0, "ledger empty: count")
  assert_eq(s.total, 0, "ledger empty: total")
  assert_eq(s.recent, nil, "ledger empty: no recent list")
end

-- Scenario: Progress percent and cap
do
  local p = AdminSummary.Progress(25000, 100000)
  assert_eq(p.total, 25000, "progress: total")
  assert_eq(p.goal, 100000, "progress: goal")
  assert_eq(p.percent, 25, "progress: 25%")
  assert_eq(p.cappedPercent, 25, "progress: capped 25")
  assert_true(p.hasGoal, "progress: hasGoal")

  p = AdminSummary.Progress(150000, 100000)
  assert_eq(p.percent, 150, "progress: over 100%")
  assert_eq(p.cappedPercent, 100, "progress: capped at 100")

  assert_eq(AdminSummary.Progress(25000, 100000).remaining, 75000, "progress: remaining")
  assert_eq(AdminSummary.Progress(150000, 100000).remaining, 0, "progress: remaining never negative")
  assert_eq(AdminSummary.Progress(0, 100000).remaining, 100000, "progress: nothing raised yet")
  assert_eq(AdminSummary.Progress(50, 0).remaining, 0, "progress: no goal, nothing remaining")
  p = AdminSummary.Progress(50, 0)
  assert_eq(p.percent, 0, "progress: no goal percent 0")
  assert_true(not p.hasGoal, "progress: no goal")
end

-- Scenario: initials come from each word of a Forever name
do
  assert_eq(AdminSummary.Initials("Mary Jane"), "MJ", "initials: two words")
  assert_eq(AdminSummary.Initials("thrall"), "T", "initials: one word, upper case")
  assert_eq(AdminSummary.Initials("  anna   maria  lee "), "AML", "initials: extra spaces")
  assert_eq(AdminSummary.Initials("a b c d"), "ABC", "initials: at most three")
  assert_eq(AdminSummary.Initials(""), "?", "initials: empty")
  assert_eq(AdminSummary.Initials(nil), "?", "initials: nil")
end

-- Scenario: the event start comes from publishedAt
do
  assert_eq(AdminSummary.EventStatus({ name = "A", publishedAt = 1700000000 }).startedAt, 1700000000, "started: publishedAt")
  assert_eq(AdminSummary.EventStatus({ name = "A", publishedAt = -5 }).startedAt, 0, "started: never negative")
  assert_eq(AdminSummary.EventStatus(nil).startedAt, 0, "started: no event")
end

-- Scenario: DonorBars sums per donor and sorts largest first
do
  local rows = {
    { name = "Anna Berg", copper = 100, kind = "manual" },
    { name = "Carl Dahl", copper = 500, kind = "guildbank" },
    { name = "anna berg-Realm", copper = 250, kind = "guildbank" },
    { name = "Eva Moe", copper = 0 },
  }
  local s = AdminSummary.DonorBars(rows)
  assert_eq(#s.bars, 2, "bars: zero-copper rows are skipped")
  assert_eq(s.bars[1].name, "Carl Dahl", "bars: largest first")
  assert_eq(s.bars[1].copper, 500, "bars: first amount")
  assert_eq(s.bars[2].name, "Anna Berg", "bars: realm and case merge into one donor")
  assert_eq(s.bars[2].copper, 350, "bars: donor rows are summed")
  assert_eq(s.bars[2].initials, "AB", "bars: initials")
  assert_eq(s.maxY, 500, "bars: maxY is the largest donor")
  assert_eq(s.total, 850, "bars: total")
  assert_eq(s.hiddenCount, 0, "bars: nothing hidden")
end

-- Scenario: equal amounts keep a stable order
do
  local s = AdminSummary.DonorBars({ { name = "Zed", copper = 5 }, { name = "Amy", copper = 5 } })
  assert_eq(s.bars[1].name, "Amy", "bars: ties sort by name")
end

-- Scenario: more donors than bars are counted as hidden
do
  local rows = {}
  for i = 1, 5 do
    rows[i] = { name = "Donor" .. i, copper = i * 10 }
  end
  local s = AdminSummary.DonorBars(rows, 3)
  assert_eq(#s.bars, 3, "limit: three bars")
  assert_eq(s.bars[3].copper, 30, "limit: smallest shown is third largest")
  assert_eq(s.hiddenCount, 2, "limit: two donors hidden")
  assert_eq(s.hiddenCopper, 30, "limit: hidden amount")
  assert_eq(s.total, 150, "limit: total includes hidden donors")
end

-- Scenario: empty and nameless rows
do
  local empty = AdminSummary.DonorBars({})
  assert_eq(#empty.bars, 0, "empty: no bars")
  assert_eq(empty.maxY, 1, "empty: maxY floor")
  assert_eq(#AdminSummary.DonorBars(nil).bars, 0, "empty: nil rows")
  local nameless = AdminSummary.DonorBars({ { copper = 40 }, { name = "  ", copper = 2 } })
  assert_eq(#nameless.bars, 1, "nameless rows form one donor")
  assert_eq(nameless.bars[1].copper, 42, "nameless amount")
  assert_eq(nameless.bars[1].initials, "?", "nameless initials")
end

if failed > 0 then
  io.stderr:write(string.format("%d test(s) failed\n", failed))
  os.exit(1)
end
print("admin summary tests passed")

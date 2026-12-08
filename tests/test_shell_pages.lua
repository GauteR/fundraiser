-- Pure Lua tests for the shell page gate (which pages and menu entries each player may use).
-- Style: Given / When / Then scenarios.
local root = arg and arg[0] and arg[0]:match("(.+)[/\\]") or "."
local repo = root .. "/.."

dofile(repo .. "/fundraiser/Domain/ShellPages.lua")

local SP = Fundraiser.Domain.ShellPages
local failed = 0

local function assert_eq(a, b, msg)
  if a ~= b then
    failed = failed + 1
    io.stderr:write(string.format("FAIL: %s (%s ~= %s)\n", msg or "assert_eq", tostring(a), tostring(b)))
  end
end

-- Scenario: other pages keep their old rules
do
  assert_eq(SP.Resolve("create", { officer = true, ledger = true }), "create", "officer: create form")
  assert_eq(SP.Resolve("status", { officer = true, ledger = true }), "status", "officer: home")
  assert_eq(SP.Resolve("status", { officer = false, ledger = true }), "ledger", "non-officer: home becomes ledger")
  assert_eq(SP.Resolve("ledger", { officer = true, ledger = false }), nil, "no ledger access: nothing")
  assert_eq(SP.Resolve("donation", { ledger = true, donation = true }), "donation", "donation form allowed")
  assert_eq(SP.Resolve("donation", { ledger = true, donation = false }), "ledger", "donation form falls back")
  assert_eq(SP.Allowed("officer", { officer = true }), true, "officer entries")
  assert_eq(SP.Allowed("motd", { motd = true }), true, "motd entry")
  assert_eq(SP.Allowed("unknown", { officer = true }), false, "unknown needs: hidden")
end

-- Scenario: the advanced page follows the donation permission
do
  assert_eq(SP.Resolve("advanced", { ledger = true, donation = true }), "advanced", "advanced page allowed")
  assert_eq(SP.Resolve("advanced", { ledger = true, donation = false }), "ledger", "advanced falls back")
  assert_eq(SP.Allowed("donation", { donation = true }), true, "advanced menu entry uses the donation gate")
end

-- Scenario: the audit page is for officers with the audit flag only
do
  assert_eq(SP.Resolve("audit", { officer = true, ledger = true, audit = true }), "audit", "audit page shown")
  assert_eq(SP.Resolve("audit", { officer = true, ledger = true, audit = false }), "status", "flag off: home")
  assert_eq(SP.Resolve("audit", { officer = false, ledger = true }), "ledger", "non-officer: ledger")
  assert_eq(SP.Allowed("audit", { audit = true }), true, "audit entry shown")
  assert_eq(SP.Allowed("audit", { officer = true }), false, "audit entry hidden without access")
end

-- Scenario: the target page no longer exists
do
  assert_eq(SP.Allowed("target", { target = true, officer = true }), false, "target: menu entry gone")
  assert_eq(SP.Resolve("target", { officer = true, ledger = true }), "status", "target: falls back to the home page")
end

if failed > 0 then
  io.stderr:write(string.format("%d test(s) failed\n", failed))
  os.exit(1)
end
print("shell pages tests passed")

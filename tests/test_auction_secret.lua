-- Pure Lua tests for Auction:OnSystemMessage and secret chat strings (#114).
-- Style: Given / When / Then scenarios.
local root = arg and arg[0] and arg[0]:match("(.+)[/\\]") or "."
local repo = root .. "/.."

Fundraiser = { Adapters = {} }
dofile(repo .. "/fundraiser/Adapters/Auction.lua")

local Auction = Fundraiser.Adapters.Auction
local failed = 0

local function assert_eq(a, b, msg)
  if a ~= b then
    failed = failed + 1
    io.stderr:write(string.format("FAIL: %s (%s ~= %s)\n", msg or "assert_eq", tostring(a), tostring(b)))
  end
end

-- Records whether the handler read the message (target check) or logged a sale.
local function spy()
  local calls = { target = 0, sales = {} }
  Auction.IsDonationTarget = function()
    calls.target = calls.target + 1
    return true
  end
  Auction.RecordSale = function(_, item, gross)
    calls.sales[#calls.sales + 1] = { item = item, gross = gross }
  end
  return calls
end

do -- Given a secret message, When the handler runs, Then it is skipped without being read
  local secret = "Your auction of Linen Cloth sold for 1 Gold."
  issecretvalue = function(v)
    return v == secret
  end
  local calls = spy()
  local ok = pcall(Auction.OnSystemMessage, Auction, secret)
  assert_eq(ok, true, "secret: no error")
  assert_eq(calls.target, 0, "secret: message not inspected")
  assert_eq(#calls.sales, 0, "secret: no sale recorded")
end

do -- Given a normal sold message, When the handler runs, Then the sale is recorded
  issecretvalue = function()
    return false
  end
  local calls = spy()
  Auction:OnSystemMessage("Your auction of Linen Cloth sold for 1 Gold 20 Silver.")
  assert_eq(#calls.sales, 1, "normal: one sale")
  assert_eq(calls.sales[1] and calls.sales[1].item, "Linen Cloth", "normal: item")
  assert_eq(calls.sales[1] and calls.sales[1].gross, 12000, "normal: gross copper")
end

do -- Given a client without issecretvalue, When the handler runs, Then it still works
  issecretvalue = nil
  local calls = spy()
  Auction:OnSystemMessage("You sold Linen Cloth for 50 Copper.")
  assert_eq(#calls.sales, 1, "no api: one sale")
end

if failed > 0 then
  io.stderr:write(string.format("%d test(s) failed\n", failed))
  os.exit(1)
end
print("auction secret tests passed")

-- Pure Lua smoke test for the "Amount donated by" bar chart drawing (Window:UpdateChart) with stub frames.
-- Style: Given / When / Then scenarios.
local root = arg and arg[0] and arg[0]:match("(.+)[/\\]") or "."
local repo = root .. "/.."

Fundraiser = Fundraiser or {}
Fundraiser.T = function(_, key, ...)
  if select("#", ...) > 0 then
    return key .. ":" .. table.concat({ ... }, ",")
  end
  return key
end

dofile(repo .. "/fundraiser/Domain/Roles.lua")
dofile(repo .. "/fundraiser/Domain/AdminSummary.lua")
dofile(repo .. "/fundraiser/UI/Window.lua")

local Window = Fundraiser.UI.Window
local Summary = Fundraiser.Domain.AdminSummary
local failed = 0

local function assert_eq(a, b, msg)
  if a ~= b then
    failed = failed + 1
    io.stderr:write(string.format("FAIL: %s (%s ~= %s)\n", msg or "assert_eq", tostring(a), tostring(b)))
  end
end

-- Minimal frame / texture / fontstring stub that records what the chart sets.
local function stub(extra)
  local obj = { shown = false }
  local mt = {
    __index = function(t, key)
      if key == "Show" then
        return function(o) o.shown = true end
      elseif key == "Hide" then
        return function(o) o.shown = false end
      elseif key == "IsShown" then
        return function(o) return o.shown end
      elseif key == "SetText" then
        return function(o, text) o.text = text end
      elseif key == "SetSize" then
        return function(o, w, h) o.w, o.h = w, h end
      end
      return function() end
    end,
  }
  setmetatable(obj, mt)
  for k, v in pairs(extra or {}) do
    obj[k] = v
  end
  return obj
end

local function newWindow(plotW, plotH)
  local bars = {}
  for i = 1, 12 do
    bars[i] = stub({ fill = stub(), label = stub() })
  end
  local labels = { stub(), stub(), stub() }
  local frame = {
    chartBars = bars,
    chartPlot = stub({ GetWidth = function() return plotW end, GetHeight = function() return plotH end }),
    chartCard = stub({ shown = true }),
    chartEmpty = stub(),
    chartMore = stub(),
    chartYLabels = labels,
  }
  Window.frame = frame
  return frame
end

-- Scenario: bars are drawn largest first with initials, heights relative to the largest donor
do
  local f = newWindow(500, 100)
  Window:UpdateChart(Summary.DonorBars({
    { name = "Anna Berg", copper = 20000 },
    { name = "Carl Dahl", copper = 10000 },
  }))
  assert_eq(f.chartBars[1].shown, true, "bar 1 shown")
  assert_eq(f.chartBars[2].shown, true, "bar 2 shown")
  assert_eq(f.chartBars[3].shown, false, "bar 3 hidden")
  assert_eq(f.chartBars[1].label.text, "AB", "bar 1 initials")
  assert_eq(f.chartBars[2].label.text, "CD", "bar 2 initials")
  assert_eq(f.chartBars[1].data.name, "Anna Berg", "bar 1 keeps the full name for the tooltip")
  assert_eq(f.chartBars[1].fill.h, 88, "largest donor fills the inner height (100 - 2 * 6)")
  assert_eq(f.chartBars[2].fill.h, 44, "half the amount is half the height")
  assert_eq(f.chartEmpty.shown, false, "empty text hidden")
  assert_eq(f.chartMore.shown, false, "no '+N more'")
  assert_eq(f.chartYLabels[1].shown, true, "axis labels shown")
end

-- Scenario: no donations shows the empty text and hides bars and axis
do
  local f = newWindow(500, 100)
  f.chartBars[1].shown = true
  Window:UpdateChart({ bars = {}, maxY = 1 })
  assert_eq(f.chartBars[1].shown, false, "bars hidden")
  assert_eq(f.chartEmpty.shown, true, "empty text shown")
  assert_eq(f.chartYLabels[1].shown, false, "axis hidden")
end

-- Scenario: more donors than bars shows how many are not drawn
do
  local f = newWindow(500, 100)
  local rows = {}
  for i = 1, 15 do
    rows[i] = { name = "Donor " .. string.char(64 + i), copper = i * 100 }
  end
  Window:UpdateChart(Summary.DonorBars(rows, 12))
  assert_eq(f.chartBars[12].shown, true, "twelve bars drawn")
  assert_eq(f.chartMore.shown, true, "'+N more' shown")
  assert_eq(f.chartMore.text, "CHART_MORE_FMT:3", "three donors hidden")
end

-- Scenario: a hidden chart card is left alone
do
  local f = newWindow(500, 100)
  f.chartCard.shown = false
  f.chartBars[1].shown = true
  Window:UpdateChart(Summary.DonorBars({ { name = "A B", copper = 5 } }))
  assert_eq(f.chartBars[1].shown, true, "nothing redrawn while the card is hidden")
end

if failed > 0 then
  io.stderr:write(string.format("%d test(s) failed\n", failed))
  os.exit(1)
end
print("donor chart tests passed")

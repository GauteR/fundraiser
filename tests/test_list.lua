-- Pure Lua test: Lib.CreateList builds rows on demand in a Blazon scroll area and sizes its content.
-- Style: Given / When / Then scenarios. Needs blazon (BLAZON_PATH or a sibling checkout).
local root = arg and arg[0] and arg[0]:match("(.+)[/\\]") or "."
local repo = root .. "/.."

local failed = 0
local function assert_eq(a, b, msg)
  if a ~= b then
    failed = failed + 1
    io.stderr:write(string.format("FAIL: %s (%s ~= %s)\n", msg or "assert_eq", tostring(a), tostring(b)))
  end
end

dofile(root .. "/_load.lua").new(arg[0]).load_blazon()

-- The frame fakes lack some client API: every capitalised method that is missing is a no-op.
local lenient = { __index = function(_, key)
  if type(key) == "string" and key:match("^%u") then return function() end end
end }
local create = CreateFrame
CreateFrame = function(...)
  local frame = setmetatable(create(...), lenient)
  for _, make in ipairs({ "CreateFontString", "CreateTexture" }) do
    local original = frame[make]
    frame[make] = function(self, ...) return setmetatable(original(self, ...), lenient) end
  end
  return frame
end

dofile(repo .. "/fundraiser/UI/Lib/Theme.lua")
dofile(repo .. "/fundraiser/UI/Lib/List.lua")
local Lib = Fundraiser.UI.Lib

local built = 0
local parent = CreateFrame("Frame", nil, UIParent)
parent:SetSize(400, 300)
local list = Lib.CreateList(parent, {
  name = "TestList", rowHeight = 18, left = 10, top = -46, right = 26, bottom = 12,
  makeRow = function(content, index)
    built = built + 1
    local row = CreateFrame("Frame", nil, content)
    row.index = index
    return row
  end,
})

-- Scenario: rows are built only as far as needed and the scroll height follows the row count
do
  list:SetRowCount(3)
  assert_eq(built, 3, "three rows built for three items")
  assert_eq(#list.rows, 3, "rows are kept in list.rows")
  assert_eq(list.content:GetHeight(), 54, "content is 3 x 18 px tall")
  list:SetRowCount(5)
  assert_eq(built, 5, "only the two missing rows are built")
  assert_eq(list.content:GetHeight(), 90, "content grows with the rows")
end

-- Scenario: fewer items hide the spare rows and keep them for later
do
  list:SetRowCount(2)
  assert_eq(list.rows[2]:IsShown(), true, "row 2 stays shown")
  assert_eq(list.rows[3]:IsShown(), false, "row 3 is hidden")
  assert_eq(list.content:GetHeight(), 36, "content shrinks")
  list:SetRowCount(4)
  assert_eq(built, 5, "no row is rebuilt when the list grows back")
  assert_eq(list.rows[3]:IsShown(), true, "row 3 is shown again")
end

-- Scenario: an empty list keeps a 1 px content (Blazon minimum) and hides every row
do
  list:SetRowCount(0)
  assert_eq(list.rows[1]:IsShown(), false, "all rows hidden")
  assert_eq(list.content:GetHeight(), 1, "content keeps Blazon's minimum height")
end

if failed > 0 then
  io.stderr:write(string.format("%d test(s) failed\n", failed))
  os.exit(1)
end
print("list tests passed")

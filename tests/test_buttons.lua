-- Pure Lua tests for the flat buttons: colour states per kind and the button behaviour with stub frames.
-- Style: Given / When / Then scenarios.
local root = arg and arg[0] and arg[0]:match("(.+)[/\\]") or "."
local repo = root .. "/.."

dofile(repo .. "/fundraiser/UI/Lib/Theme.lua")
dofile(repo .. "/fundraiser/UI/Lib/Button.lua")

local Lib = Fundraiser.UI.Lib
local Theme = Lib.Theme
local failed = 0

local function assert_eq(a, b, msg)
  if a ~= b then
    failed = failed + 1
    io.stderr:write(string.format("FAIL: %s (%s ~= %s)\n", msg or "assert_eq", tostring(a), tostring(b)))
  end
end

local function same(a, b)
  for i = 1, 3 do
    if math.abs(a[i] - b[i]) > 1e-6 then
      return false
    end
  end
  return true
end

-- Scenario: every kind and state gives an RGBA fill, RGBA border and RGB text
do
  for _, kind in ipairs({ "default", "primary", "danger", "unknown-kind" }) do
    for _, state in ipairs({ "normal", "hover", "pressed", "active", "disabled" }) do
      local fill, border, text = Theme.ButtonColors(kind, state)
      assert_eq(#fill, 4, kind .. "/" .. state .. ": fill is RGBA")
      assert_eq(#border, 4, kind .. "/" .. state .. ": border is RGBA")
      assert_eq(#text, 3, kind .. "/" .. state .. ": text is RGB")
    end
  end
end

-- Scenario: states are visually distinct and follow the accent of the kind
do
  local _, normalBorder = Theme.ButtonColors("default", "normal")
  local hoverFill, hoverBorder = Theme.ButtonColors("default", "hover")
  local normalFill = Theme.ButtonColors("default", "normal")
  assert_eq(same(normalBorder, Theme.BORDER), true, "normal border is the theme border")
  assert_eq(hoverFill[1] > normalFill[1], true, "hover fill is lighter than normal")
  assert_eq(same(hoverBorder, normalBorder), false, "hover border takes the accent")
  local _, primaryHover = Theme.ButtonColors("primary", "hover")
  assert_eq(same(primaryHover, Theme.GOLD), true, "primary accent is gold")
  local _, dangerHover = Theme.ButtonColors("danger", "hover")
  assert_eq(dangerHover[1] > dangerHover[2], true, "danger accent is red")
  local _, activeBorder, activeText = Theme.ButtonColors("default", "active")
  assert_eq(same(activeBorder, Theme.GOLD), true, "active page has a gold border")
  assert_eq(same(activeText, Theme.GOLD), true, "active page has gold text")
  local _, _, disabledText = Theme.ButtonColors("primary", "disabled")
  assert_eq(same(disabledText, Theme.DISABLED), true, "disabled text is grey")
  local pressedFill = Theme.ButtonColors("default", "pressed")
  assert_eq(pressedFill[1] < normalFill[1], true, "pressed fill is darker than normal")
end

-- Frame stub that records backdrop colours and keeps hooked scripts.
local function frameStub()
  local obj = { hooks = {} }
  local function child()
    local c = { }
    return setmetatable(c, { __index = function(t, k)
      if k == "SetText" then return function(o, text) o.text = text end end
      if k == "GetText" then return function(o) return o.text end end
      if k == "SetTextColor" then return function(o, r, g, b) o.color = { r, g, b } end end
      if k == "SetVertexColor" then return function(o, r, g, b) o.vertex = { r, g, b } end end
      return function() end
    end })
  end
  setmetatable(obj, { __index = function(t, k)
    if k == "SetBackdropColor" then return function(o, r, g, b) o.fill = { r, g, b } end end
    if k == "SetBackdropBorderColor" then return function(o, r, g, b) o.border = { r, g, b } end end
    if k == "SetBackdrop" then return function() end end
    if k == "CreateFontString" or k == "CreateTexture" then return function() return child() end end
    if k == "HookScript" then return function(o, name, fn) o.hooks[name] = fn end end
    if k == "GetWidth" or k == "GetHeight" then return function() return 22 end end
    if k == "Enable" or k == "Disable" then return function(o) o.native = k end end
    return function() end
  end })
  return obj
end

CreateFrame = function()
  return frameStub()
end
UIPanelButtonTemplate = nil

-- Scenario: hover, press, active page and disabled repaint the button
do
  local btn = Lib.CreateButton(nil, { name = "X", text = "Home", width = 120, height = 26 })
  local normal = Theme.ButtonColors("default", "normal")
  assert_eq(same(btn.fill, normal), true, "starts in the normal colours")
  assert_eq(btn:GetText(), "Home", "text is set")

  btn.hooks.OnEnter()
  assert_eq(same(btn.fill, Theme.ButtonColors("default", "hover")), true, "hover repaints")
  btn.hooks.OnMouseDown()
  assert_eq(same(btn.fill, Theme.ButtonColors("default", "pressed")), true, "mouse down shows pressed")
  btn.hooks.OnMouseUp()
  btn.hooks.OnLeave()
  assert_eq(same(btn.fill, normal), true, "leave goes back to normal")

  btn:LockHighlight()
  local _, activeBorder = Theme.ButtonColors("default", "active")
  assert_eq(same(btn.border, activeBorder), true, "LockHighlight marks the current page")
  btn.hooks.OnEnter()
  assert_eq(same(btn.border, activeBorder), true, "the current page keeps its look on hover")
  btn:UnlockHighlight()
  btn.hooks.OnLeave()
  assert_eq(same(btn.fill, normal), true, "UnlockHighlight clears it")

  btn:Disable()
  assert_eq(btn.native, "Disable", "native Disable still runs")
  assert_eq(same(btn.fill, Theme.ButtonColors("default", "disabled")), true, "Disable greys the button")
  btn.hooks.OnMouseDown()
  assert_eq(same(btn.fill, Theme.ButtonColors("default", "disabled")), true, "a disabled button is not pressed")
  btn:SetEnabled(true)
  assert_eq(btn.native, "Enable", "SetEnabled(true) enables")
  assert_eq(same(btn.fill, normal), true, "enabled again")
end

-- Scenario: icon and glyph buttons
do
  local icon = Lib.CreateButton(nil, { icon = "Interface\\Buttons\\UI-RefreshButton", width = 24, height = 24 })
  assert_eq(rawget(icon, "icon") ~= nil, true, "icon button has an icon texture")
  local glyph = Lib.CreateButton(nil, { glyph = "+", kind = "primary", width = 24, height = 24 })
  assert_eq(glyph:GetText(), "+", "glyph is the label")
  assert_eq(rawget(glyph, "icon"), nil, "glyph button has no icon")
end

-- Scenario: Lib.Button follows Config.FLAT_UI
do
  Fundraiser.Config = { FLAT_UI = true }
  local flat = Lib.Button(nil, { text = "A" })
  assert_eq(flat.hooks ~= nil and flat.hooks.OnEnter ~= nil, true, "FLAT_UI on: flat button (hover hook)")
  Fundraiser.Config = { FLAT_UI = false }
  local template = Lib.Button(nil, { text = "A" })
  assert_eq(template.hooks.OnEnter, nil, "FLAT_UI off: Blizzard template button")
end

if failed > 0 then
  io.stderr:write(string.format("%d test(s) failed\n", failed))
  os.exit(1)
end
print("button tests passed")

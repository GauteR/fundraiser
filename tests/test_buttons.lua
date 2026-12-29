-- Pure Lua tests for the Blazon buttons: classes per kind and the button behaviour on Blazon's frame fakes.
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
dofile(repo .. "/fundraiser/UI/Lib/Theme.lua")
dofile(repo .. "/fundraiser/UI/Lib/Button.lua")
local Lib = Fundraiser.UI.Lib

-- Scenario: every kind gets the size and its accent; an unknown kind falls back to default
do
  local default = Lib.ButtonClasses("default", 120, 26)
  assert_eq(default:find("w-[120px]", 1, true) ~= nil, true, "width class")
  assert_eq(default:find("h-[26px]", 1, true) ~= nil, true, "height class")
  assert_eq(Lib.ButtonClasses("unknown-kind", 1, 1):find("bg-fundraiser-btn ", 1, true) ~= nil, true, "unknown kind is default")
  assert_eq(Lib.ButtonClasses("primary"):find("hover:border-fundraiser-gold", 1, true) ~= nil, true, "primary accent is gold")
  assert_eq(Lib.ButtonClasses("danger"):find("hover:border-fundraiser-danger-edge", 1, true) ~= nil, true, "danger accent is red")
  assert_eq(Lib.ButtonClasses("default"):find("active:border-fundraiser-gold", 1, true) ~= nil, true, "current page is gold")
  assert_eq(Lib.ButtonClasses(nil):find("w-[100px] h-[24px]", 1, true) ~= nil, true, "default size 100x24")
end

-- Scenario: every kind parses as Blazon classes without error
do
  for _, kind in ipairs({ "default", "primary", "danger" }) do
    local btn = Lib.Button(UIParent, { kind = kind, text = "A" })
    assert_eq(btn:GetText(), "A", kind .. ": text is set")
  end
end

-- Scenario: Blazon's button API is kept (text, enable, highlight)
do
  local btn = Lib.Button(UIParent, { name = "X", text = "Home", width = 120, height = 26 })
  assert_eq(btn:GetText(), "Home", "text is set")
  btn:SetText("Ledger")
  assert_eq(btn:GetText(), "Ledger", "SetText works")
  btn:LockHighlight()
  assert_eq(btn.bz.state.locked, true, "LockHighlight marks the current page")
  btn:UnlockHighlight()
  assert_eq(btn.bz.state.locked, false, "UnlockHighlight clears it")
  btn:Disable()
  assert_eq(btn.bz.state.disabled, true, "Disable marks the button disabled")
  btn:SetEnabled(true)
  assert_eq(btn.bz.state.disabled, false, "SetEnabled(true) enables")
end

-- Scenario: icon and glyph buttons
do
  local icon = Lib.Button(UIParent, { icon = "Interface\\Buttons\\UI-RefreshButton", width = 24, height = 24 })
  assert_eq(icon.icon ~= nil, true, "icon button has an icon texture")
  icon.icon.SetVertexColor = function(self, r) self.red = r end -- the fake texture lacks it
  icon:Disable()
  assert_eq(icon.icon.red, 0.45, "a disabled icon button greys its icon")
  icon:Enable()
  assert_eq(icon.icon.red, 1, "enabled again restores the icon colour")
  -- The fake font strings lack SetFontObject (the client has it): give them one that records the font.
  local create = CreateFrame
  CreateFrame = function(...)
    local frame = create(...)
    local makeFs = frame.CreateFontString
    frame.CreateFontString = function(self, ...)
      local fs = makeFs(self, ...)
      fs.SetFontObject = function(o, font) o.fontObject = font end
      return fs
    end
    return frame
  end
  local glyph = Lib.Button(UIParent, { glyph = "+", kind = "primary", width = 24, height = 24 })
  assert_eq(glyph:GetText(), "+", "glyph is the label")
  assert_eq(glyph.label.fontObject, "GameFontNormalLarge", "glyph is drawn large")
  assert_eq(glyph.icon, nil, "glyph button has no icon")
end

if failed > 0 then
  io.stderr:write(string.format("%d test(s) failed\n", failed))
  os.exit(1)
end
print("button tests passed")

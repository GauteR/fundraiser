-- Flat buttons in the Theme style: dark fill, 1 px border that takes an accent colour on hover,
-- gold for the current menu page, gold accent for primary actions and red for destructive ones.
-- Lib.Button picks the flat button when Config.FLAT_UI is on and the Blizzard template otherwise.
-- UI text is ASCII only: icon buttons use "+" / "-" glyphs or a texture, never Unicode symbols.
Fundraiser = Fundraiser or {}
Fundraiser.UI = Fundraiser.UI or {}

local Lib = Fundraiser.UI.Lib or {}
Fundraiser.UI.Lib = Lib

local Theme = Lib.Theme

--- Flat button. opts: name, text, width, height, kind ("default" | "primary" | "danger"),
--- icon (texture path), glyph (short ASCII text drawn large, e.g. "+").
--- Works with the Button API the window already uses: SetText, Enable/Disable/SetEnabled,
--- LockHighlight/UnlockHighlight (marks the current menu page) and SetScript("OnClick").
function Lib.CreateButton(parent, opts)
  opts = opts or {}
  local ok, btn = pcall(CreateFrame, "Button", opts.name, parent, "BackdropTemplate")
  if not ok or not btn then
    btn = CreateFrame("Button", opts.name, parent)
  end
  local kind = opts.kind or "default"
  btn:SetSize(opts.width or 100, opts.height or 24)
  btn:RegisterForClicks("LeftButtonUp")

  local hasBackdrop = btn.SetBackdrop ~= nil
  local bgTex
  if hasBackdrop then
    btn:SetBackdrop({
      bgFile = "Interface\\Buttons\\WHITE8X8",
      edgeFile = "Interface\\Buttons\\WHITE8X8",
      edgeSize = 1,
      insets = { left = 1, right = 1, top = 1, bottom = 1 },
    })
  else
    bgTex = btn:CreateTexture(nil, "BACKGROUND")
    bgTex:SetAllPoints()
  end

  local label = btn:CreateFontString(nil, "OVERLAY", opts.glyph and "GameFontNormalLarge" or "GameFontNormal")
  label:SetPoint("CENTER", 0, opts.glyph and 1 or 0)
  label:SetText(opts.glyph or opts.text or "")
  btn.label = label

  local icon
  if opts.icon then
    icon = btn:CreateTexture(nil, "OVERLAY")
    local size = math.max(12, math.min(btn:GetWidth(), btn:GetHeight()) - 8)
    icon:SetSize(size, size)
    icon:SetPoint("CENTER", 0, 0)
    icon:SetTexture(opts.icon)
    btn.icon = icon
  end

  local state = { hover = false, pressed = false, active = false, enabled = true }

  local function current()
    if not state.enabled then
      return "disabled"
    elseif state.pressed then
      return "pressed"
    elseif state.active then
      return "active"
    elseif state.hover then
      return "hover"
    end
    return "normal"
  end

  local function paint()
    local which = current()
    local fill, border, text = Theme.ButtonColors(kind, which)
    if hasBackdrop then
      btn:SetBackdropColor(fill[1], fill[2], fill[3], fill[4])
      btn:SetBackdropBorderColor(border[1], border[2], border[3], border[4])
    else
      bgTex:SetColorTexture(fill[1], fill[2], fill[3], fill[4])
    end
    label:SetTextColor(text[1], text[2], text[3], 1)
    if icon then
      if which == "disabled" then
        icon:SetVertexColor(0.45, 0.45, 0.45, 1)
      else
        icon:SetVertexColor(text[1], text[2], text[3], 1)
      end
    end
  end

  -- HookScript keeps these handlers when callers later SetScript their own OnEnter/OnLeave (tooltips).
  btn:HookScript("OnEnter", function()
    state.hover = true
    paint()
  end)
  btn:HookScript("OnLeave", function()
    state.hover = false
    state.pressed = false
    paint()
  end)
  btn:HookScript("OnMouseDown", function()
    if state.enabled then
      state.pressed = true
      paint()
    end
  end)
  btn:HookScript("OnMouseUp", function()
    state.pressed = false
    paint()
  end)

  local nativeEnable, nativeDisable = btn.Enable, btn.Disable
  function btn:Enable()
    nativeEnable(self)
    state.enabled = true
    paint()
  end
  function btn:Disable()
    nativeDisable(self)
    state.enabled = false
    state.pressed = false
    paint()
  end
  function btn:SetEnabled(enabled)
    if enabled then
      self:Enable()
    else
      self:Disable()
    end
  end
  -- The window marks the current menu page with LockHighlight / UnlockHighlight.
  function btn:LockHighlight()
    state.active = true
    paint()
  end
  function btn:UnlockHighlight()
    state.active = false
    paint()
  end
  function btn:SetText(text)
    label:SetText(text or "")
  end
  function btn:GetText()
    return label:GetText()
  end

  paint()
  return btn
end

--- Flat button when Config.FLAT_UI is on, else a Blizzard UIPanelButtonTemplate button with the
--- same size, text and (for icon buttons) glyph or icon overlay. Same opts as Lib.CreateButton.
function Lib.Button(parent, opts)
  local cfg = Fundraiser.Config
  if cfg and cfg.FLAT_UI then
    return Lib.CreateButton(parent, opts)
  end
  opts = opts or {}
  local btn = CreateFrame("Button", opts.name, parent, "UIPanelButtonTemplate")
  btn:SetSize(opts.width or 100, opts.height or 24)
  btn:SetText(opts.glyph or opts.text or "")
  if opts.icon then
    btn:SetText("")
    local icon = btn:CreateTexture(nil, "OVERLAY")
    local size = math.max(12, math.min(btn:GetWidth(), btn:GetHeight()) - 8)
    icon:SetSize(size, size)
    icon:SetPoint("CENTER", 0, 0)
    icon:SetTexture(opts.icon)
    btn.icon = icon
  end
  return btn
end

-- Flat UI theme: palette plus the flat panel style. Ported from the PvP Brackets UI library
-- (copied, not shared: Fundraiser has no dependency on bracket-core).
-- UI text is ASCII only: the Forever fonts show empty boxes for Unicode arrows and dashes.
Fundraiser = Fundraiser or {}
Fundraiser.UI = Fundraiser.UI or {}

local Lib = Fundraiser.UI.Lib or {}
Fundraiser.UI.Lib = Lib

local Theme = {}
Lib.Theme = Theme

Theme.PANEL_BG = { 0.07, 0.07, 0.09, 0.96 }
Theme.TITLE_BG = { 0.11, 0.11, 0.14, 1 }
Theme.BORDER = { 0.22, 0.22, 0.27, 1 }
Theme.CARD_BG = { 0.11, 0.11, 0.14, 0.85 }
Theme.ROW_BG = { 1, 1, 1, 0.04 }
Theme.GOOD = { 0.12, 1.00, 0.00 }
Theme.GOLD = { 1.00, 0.82, 0.00 }
Theme.DISABLED = { 0.45, 0.45, 0.45 }

local FLAT_BACKDROP = {
  bgFile = "Interface\\Buttons\\WHITE8X8",
  edgeFile = "Interface\\Buttons\\WHITE8X8",
  edgeSize = 1,
  insets = { left = 1, right = 1, top = 1, bottom = 1 },
}

--- Flat style: fill and 1 px border (BackdropTemplate when available, else a plain texture).
--- fill and border default to Theme.PANEL_BG and Theme.BORDER.
function Lib.ApplyPanelStyle(frame, fill, border)
  fill = fill or Theme.PANEL_BG
  border = border or Theme.BORDER
  if frame.SetBackdrop then
    frame:SetBackdrop(FLAT_BACKDROP)
    frame:SetBackdropColor(fill[1], fill[2], fill[3], fill[4] or 1)
    frame:SetBackdropBorderColor(border[1], border[2], border[3], border[4] or 1)
  else
    local bg = frame:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints()
    bg:SetColorTexture(fill[1], fill[2], fill[3], fill[4] or 1)
  end
end

--- CreateFrame with BackdropTemplate when the client supports it, else a plain frame.
function Lib.CreatePanel(parent, name, fill, border)
  local ok, frame = pcall(CreateFrame, "Frame", name, parent, "BackdropTemplate")
  if not ok or not frame then
    frame = CreateFrame("Frame", name, parent)
  end
  Lib.ApplyPanelStyle(frame, fill, border)
  return frame
end

-- Button colours. kind: "default" (menu, secondary), "primary" (main action, gold accent) or
-- "danger" (destructive, red accent). state: "normal", "hover", "pressed", "active" (current
-- menu page) or "disabled". Returns fill (RGBA), border (RGBA), text (RGB). Pure.
local BUTTON_ACCENT = {
  default = { 0.55, 0.55, 0.64 },
  primary = { 1.00, 0.82, 0.00 },
  danger = { 0.85, 0.25, 0.25 },
}
local BUTTON_FILL = {
  default = { 0.15, 0.15, 0.19 },
  primary = { 0.22, 0.18, 0.06 },
  danger = { 0.20, 0.10, 0.11 },
}

local function shade(rgb, delta, alpha)
  local function clamp(v)
    return math.max(0, math.min(1, v))
  end
  return { clamp(rgb[1] + delta), clamp(rgb[2] + delta), clamp(rgb[3] + delta), alpha or 1 }
end

function Theme.ButtonColors(kind, state)
  local accent = BUTTON_ACCENT[kind] or BUTTON_ACCENT.default
  local fill = BUTTON_FILL[kind] or BUTTON_FILL.default
  if state == "disabled" then
    return { 0.10, 0.10, 0.12, 1 }, { 0.18, 0.18, 0.22, 1 }, { Theme.DISABLED[1], Theme.DISABLED[2], Theme.DISABLED[3] }
  elseif state == "pressed" then
    return shade(fill, -0.06), { accent[1], accent[2], accent[3], 1 }, { 1, 1, 1 }
  elseif state == "active" then
    return { 0.20, 0.16, 0.06, 1 }, { Theme.GOLD[1], Theme.GOLD[2], Theme.GOLD[3], 1 }, { Theme.GOLD[1], Theme.GOLD[2], Theme.GOLD[3] }
  elseif state == "hover" then
    return shade(fill, 0.07), { accent[1], accent[2], accent[3], 1 }, { 1, 1, 1 }
  end
  return shade(fill, 0), { Theme.BORDER[1], Theme.BORDER[2], Theme.BORDER[3], 1 }, { 0.92, 0.92, 0.92 }
end

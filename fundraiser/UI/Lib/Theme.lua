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

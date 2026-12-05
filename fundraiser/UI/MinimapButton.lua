-- Minimap button that toggles the Fundraiser window. Hand-rolled (no third-party library); ported
-- from the PvP Brackets button. The dragged position is saved in FundraiserDB (Store) and starts
-- at DEFAULT_ANGLE.
Fundraiser = Fundraiser or {}
Fundraiser.UI = Fundraiser.UI or {}

local MinimapButton = {}
Fundraiser.UI.MinimapButton = MinimapButton

MinimapButton.DEFAULT_ANGLE = 225 -- degrees, counter-clockwise from the right (225 = bottom left)
local DEFAULT_RADIUS = 80 -- fits the default 140 px minimap
local ICON_TEXTURE = "Interface\\AddOns\\fundraiser\\Media\\logo"

--- Distance from the minimap centre to the button centre for a minimap of the given width.
--- Falls back to the default size when the width is unknown. Pure.
function MinimapButton.RadiusFor(width)
  if type(width) == "number" and width > 0 then
    return width / 2 + 10
  end
  return DEFAULT_RADIUS
end

--- Offset from the minimap centre for an angle in degrees. A square minimap (square = true)
--- puts the button on its edge instead of on a circle. Pure.
function MinimapButton.OffsetFromAngle(angle, radius, square)
  radius = radius or DEFAULT_RADIUS
  local rad = math.rad(angle)
  local cos, sin = math.cos(rad), math.sin(rad)
  if square then
    local scale = 1 / math.max(math.abs(cos), math.abs(sin))
    return cos * radius * scale, sin * radius * scale
  end
  return cos * radius, sin * radius
end

--- Angle in degrees (0-360) for an offset from the minimap centre. Pure.
function MinimapButton.AngleFromOffset(dx, dy)
  local atan2 = math.atan2 or function(y, x) return math.atan(y, x) end
  local angle = math.deg(atan2(dy, dx))
  if angle < 0 then
    angle = angle + 360
  end
  return angle
end

--- Version shown under the name in the tooltip: the TOC version when the packager filled it in
--- (no "@" placeholder left), else Config.VERSION, else nil. Pure.
function MinimapButton.VersionText(tocVersion, configVersion)
  if type(tocVersion) == "string" and tocVersion ~= "" and not tocVersion:find("@", 1, true) then
    return tocVersion
  end
  if type(configVersion) == "string" and configVersion ~= "" then
    return configVersion
  end
  return nil
end

local function addonVersion()
  local toc
  if C_AddOns and C_AddOns.GetAddOnMetadata then
    toc = C_AddOns.GetAddOnMetadata("fundraiser", "Version")
  elseif GetAddOnMetadata then
    toc = GetAddOnMetadata("fundraiser", "Version")
  end
  return MinimapButton.VersionText(toc, Fundraiser.Config and Fundraiser.Config.VERSION)
end

local function store()
  return Fundraiser.Adapters and Fundraiser.Adapters.Store
end

function MinimapButton:Place(angle)
  self.angle = angle
  local width = Minimap.GetWidth and Minimap:GetWidth() or nil
  local square = type(GetMinimapShape) == "function" and GetMinimapShape() == "SQUARE"
  local x, y = MinimapButton.OffsetFromAngle(angle, MinimapButton.RadiusFor(width), square)
  self.button:ClearAllPoints()
  self.button:SetPoint("CENTER", Minimap, "CENTER", x, y)
end

function MinimapButton:Create()
  if self.button then
    return self.button
  end
  local button = CreateFrame("Button", "FundraiserMinimapButton", Minimap)
  button:SetSize(31, 31)
  button:SetFrameStrata("MEDIUM")
  button:SetFrameLevel(8)
  button:RegisterForClicks("LeftButtonUp")
  button:RegisterForDrag("LeftButton")

  local icon = button:CreateTexture(nil, "BACKGROUND")
  icon:SetSize(20, 20)
  icon:SetPoint("CENTER", 0, 1)
  icon:SetTexture(ICON_TEXTURE)

  local border = button:CreateTexture(nil, "OVERLAY")
  border:SetSize(53, 53)
  border:SetPoint("TOPLEFT")
  border:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder")

  button:SetHighlightTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight")

  -- Tooltip: just the addon name with the version in yellow below.
  button:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_LEFT")
    GameTooltip:SetText(Fundraiser:T("WINDOW_TITLE"), 1, 1, 1)
    local version = addonVersion()
    if version then
      GameTooltip:AddLine(version, 1, 0.82, 0)
    end
    GameTooltip:Show()
  end)
  button:SetScript("OnLeave", function()
    GameTooltip:Hide()
  end)
  button:SetScript("OnClick", function()
    Fundraiser:ToggleWindow()
  end)
  button:SetScript("OnDragStart", function(self)
    self:SetScript("OnUpdate", function()
      local mx, my = Minimap:GetCenter()
      local cx, cy = GetCursorPosition()
      local scale = Minimap:GetEffectiveScale()
      MinimapButton:Place(MinimapButton.AngleFromOffset(cx / scale - mx, cy / scale - my))
    end)
  end)
  button:SetScript("OnDragStop", function(self)
    self:SetScript("OnUpdate", nil)
    local s = store()
    if s and s.SetMinimapAngle then
      s:SetMinimapAngle(MinimapButton.angle)
    end
  end)

  self.button = button
  local s = store()
  local saved = s and s.GetMinimapAngle and s:GetMinimapAngle() or nil
  self:Place(type(saved) == "number" and saved or MinimapButton.DEFAULT_ANGLE)
  return button
end

function MinimapButton:Initialize()
  local cfg = Fundraiser.Config
  if self.button or not cfg or not cfg.ENABLED or not cfg.MINIMAP_BUTTON then
    return
  end
  if not CreateFrame or not Minimap then
    return
  end
  self:Create()
end

if CreateFrame then
  local eventFrame = CreateFrame("Frame")
  eventFrame:RegisterEvent("PLAYER_LOGIN")
  eventFrame:SetScript("OnEvent", function()
    MinimapButton:Initialize()
  end)
end

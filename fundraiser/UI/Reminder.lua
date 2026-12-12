-- Donation popup: centered, transparent background, icons, large outlined fonts, fades in and out.
-- Shown by Adapters/PopupTrigger.lua (login and guild bank open); click dismisses it.
Fundraiser = Fundraiser or {}
Fundraiser.UI = Fundraiser.UI or {}

local Reminder = {}
Fundraiser.UI.Reminder = Reminder

local WIDTH, HEIGHT = 520, 195
local OFFSET_Y = 180
local ICON_SIZE = 52
local FADE_IN, HOLD, FADE_OUT = 0.5, 12, 0.8
local GOLD = { 1, 0.82, 0 }

-- Font objects derive from the game's own fonts so non-Latin glyphs keep working.
local function makeFont(name, template, size, flags)
  local font = _G[name] or CreateFont(name)
  local source = _G[template]
  if source and source.GetFont then
    local path = source:GetFont()
    if path then
      font:SetFont(path, size, flags)
      return font
    end
  end
  if font.CopyFontObject and source then
    font:CopyFontObject(source)
  end
  return font
end

local function setBackground(tex)
  tex:SetAllPoints()
  tex:SetColorTexture(0, 0, 0, 0.35)
  -- Soft fade towards the edges where the client supports gradients; flat tint otherwise.
  if tex.SetGradient and CreateColor then
    pcall(tex.SetGradient, tex, "HORIZONTAL", CreateColor(0, 0, 0, 0), CreateColor(0, 0, 0, 0.5))
  end
end

local function addLine(f, point, relPoint)
  local line = f:CreateTexture(nil, "BORDER")
  line:SetHeight(1)
  line:SetPoint(point .. "LEFT", f, relPoint .. "LEFT", 40, 0)
  line:SetPoint(point .. "RIGHT", f, relPoint .. "RIGHT", -40, 0)
  line:SetColorTexture(GOLD[1], GOLD[2], GOLD[3], 0.7)
  return line
end

local function addIcon(f, texture, side)
  local icon = f:CreateTexture(nil, "ARTWORK")
  icon:SetSize(ICON_SIZE, ICON_SIZE)
  icon:SetPoint("CENTER", f, side, side == "LEFT" and 52 or -52, 6)
  icon:SetTexture(texture)
  icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
  return icon
end

function Reminder:EnsureFrame()
  if self.frame then
    return self.frame
  end
  local titleFont = makeFont("FundraiserPopupTitleFont", "GameFontNormalHuge", 26, "OUTLINE")
  local subFont = makeFont("FundraiserPopupSubFont", "GameFontNormalLarge", 14, "OUTLINE")
  local bodyFont = makeFont("FundraiserPopupBodyFont", "GameFontHighlightLarge", 16, "")
  local smallFont = makeFont("FundraiserPopupSmallFont", "GameFontDisableSmall", 11, "")

  local f = CreateFrame("Frame", "FundraiserReminderFrame", UIParent)
  f:SetSize(WIDTH, HEIGHT)
  f:SetPoint("CENTER", UIParent, "CENTER", 0, OFFSET_Y)
  f:SetFrameStrata("FULLSCREEN_DIALOG")
  f:EnableMouse(true)
  f:SetAlpha(0)
  f:Hide()

  setBackground(f:CreateTexture(nil, "BACKGROUND"))
  addLine(f, "TOP", "TOP")
  addLine(f, "BOTTOM", "BOTTOM")
  addIcon(f, "Interface\\Icons\\INV_Misc_Coin_01", "LEFT")
  addIcon(f, "Interface\\Icons\\INV_Misc_Bag_07", "RIGHT")

  local textLeft, textRight = 100, -100
  f.sub = f:CreateFontString(nil, "ARTWORK")
  f.sub:SetFontObject(subFont)
  f.sub:SetTextColor(0.9, 0.9, 0.9)
  f.sub:SetPoint("TOP", f, "TOP", 0, -14)

  f.title = f:CreateFontString(nil, "ARTWORK")
  f.title:SetFontObject(titleFont)
  f.title:SetTextColor(GOLD[1], GOLD[2], GOLD[3])
  f.title:SetPoint("TOPLEFT", f, "TOPLEFT", textLeft, -34)
  f.title:SetPoint("TOPRIGHT", f, "TOPRIGHT", textRight, -34)
  f.title:SetWordWrap(false)

  f.body = f:CreateFontString(nil, "ARTWORK")
  f.body:SetFontObject(bodyFont)
  f.body:SetPoint("TOPLEFT", f.title, "BOTTOMLEFT", 0, -8)
  f.body:SetPoint("TOPRIGHT", f.title, "BOTTOMRIGHT", 0, -8)
  f.body:SetWordWrap(true)

  f.progress = f:CreateFontString(nil, "ARTWORK")
  f.progress:SetFontObject(smallFont)
  f.progress:SetTextColor(0.85, 0.92, 1)
  f.progress:SetJustifyH("CENTER")
  f.progress:SetSpacing(3)
  f.progress:SetPoint("BOTTOM", f, "BOTTOM", 0, 22)

  f.hint = f:CreateFontString(nil, "ARTWORK")
  f.hint:SetFontObject(smallFont)
  f.hint:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -10, 6)
  f.hint:SetText(Fundraiser:T("REMINDER_DISMISS_HINT"))

  f:SetScript("OnMouseDown", function()
    Reminder:Hide()
  end)
  f:SetScript("OnUpdate", function(self, elapsed)
    Reminder:Tick(elapsed)
  end)

  self.frame = f
  return f
end

-- Fade state machine: "in" -> "hold" -> "out" -> hidden. No animation API needed.
function Reminder:Tick(elapsed)
  local f = self.frame
  if not f or not self.phase then
    return
  end
  self.t = (self.t or 0) + elapsed
  if self.phase == "in" then
    f:SetAlpha(math.min(1, self.t / FADE_IN))
    if self.t >= FADE_IN then
      self.phase, self.t = "hold", 0
    end
  elseif self.phase == "hold" then
    if self.t >= HOLD then
      self.phase, self.t = "out", 0
    end
  elseif self.phase == "out" then
    f:SetAlpha(math.max(0, 1 - self.t / FADE_OUT))
    if self.t >= FADE_OUT then
      self:Hide()
    end
  end
end

-- info: { donatedCopper, raisedCopper } (optional); raised is the guild total used for the remaining amount.
function Reminder:ShowForEvent(event, info)
  local f = self:EnsureFrame()
  local guild = Fundraiser.Adapters.Roster:GetGuildName() or Fundraiser:T("REMINDER_GUILD_FALLBACK")
  f.sub:SetText(Fundraiser:T("REMINDER_GUILD_FMT", guild))
  f.title:SetText(event.name or "")
  f.body:SetText(Fundraiser:T("REMINDER_BODY"))
  local donated = info and tonumber(info.donatedCopper) or 0
  local goal = tonumber(event.goalCopper) or 0
  local raised = info and tonumber(info.raisedCopper) or 0
  -- Bottom lines: "Remaining until goal: 100g" (when the event has a goal) and "You've donated: 23g".
  local lines = {}
  if goal > 0 then
    if raised >= goal then
      lines[#lines + 1] = Fundraiser:T("REMINDER_GOAL_REACHED")
    else
      lines[#lines + 1] = Fundraiser:T("REMINDER_REMAINING_FMT", Fundraiser.FormatCopper(goal - raised))
    end
  end
  lines[#lines + 1] = Fundraiser:T("REMINDER_DONATED_FMT", Fundraiser.FormatCopper(donated))
  local titleKey = Fundraiser.Domain.Titles.KeyFor(donated)
  lines[#lines + 1] = Fundraiser:T("REMINDER_TITLE_FMT", Fundraiser:T("TITLE_" .. titleKey))
  f.progress:SetText(table.concat(lines, "\n"))
  f:SetAlpha(0)
  f:Show()
  self.phase, self.t = "in", 0
end

function Reminder:Hide()
  self.phase, self.t = nil, 0
  if self.frame then
    self.frame:SetAlpha(0)
    self.frame:Hide()
  end
end

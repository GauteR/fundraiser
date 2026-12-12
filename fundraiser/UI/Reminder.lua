-- Donation popup: centered translucent dark plate, icons, outlined fonts, fades in and out.
-- Shown by Adapters/PopupTrigger.lua (login and guild bank open); click dismisses it.
Fundraiser = Fundraiser or {}
Fundraiser.UI = Fundraiser.UI or {}

local Reminder = {}
Fundraiser.UI.Reminder = Reminder

local WIDTH, HEIGHT = 520, 255
local OFFSET_Y = 180
local ICON_SIZE = 52
local FADE_IN, HOLD, FADE_OUT = 0.5, 12, 0.8
local GOLD = { 1, 0.82, 0 }
local BAR_WIDTH = 340
local BAR_HEIGHT = 10
-- Panel: one black, see-through plate with a thin gold frame (no fade: nothing floats outside it).
local BG_ALPHA = 0.85
local EDGE_ALPHA = 0.55

-- Font objects derive from the game's own fonts so non-Latin glyphs keep working.
local function makeFont(name, template, size, flags)
  local font = _G[name] or CreateFont(name)
  local source = _G[template]
  if source and source.GetFont then
    local path = source:GetFont()
    if path then
      font:SetFont(path, size, flags)
    end
  end
  if font.GetFont and not font:GetFont() and font.CopyFontObject and source then
    font:CopyFontObject(source)
  end
  -- A soft shadow keeps small text readable on light ground.
  if font.SetShadowColor then
    font:SetShadowColor(0, 0, 0, 0.9)
    font:SetShadowOffset(1, -1)
  end
  return font
end

local function addLine(f, point, relPoint, vertical)
  local line = f:CreateTexture(nil, "BORDER")
  if vertical then
    line:SetWidth(1)
    line:SetPoint("TOP" .. point, f, "TOP" .. relPoint)
    line:SetPoint("BOTTOM" .. point, f, "BOTTOM" .. relPoint)
  else
    line:SetHeight(1)
    line:SetPoint(point .. "LEFT", f, relPoint .. "LEFT")
    line:SetPoint(point .. "RIGHT", f, relPoint .. "RIGHT")
  end
  line:SetColorTexture(GOLD[1], GOLD[2], GOLD[3], EDGE_ALPHA)
  return line
end

local function setBackground(f)
  local plate = f:CreateTexture(nil, "BACKGROUND")
  plate:SetAllPoints()
  plate:SetColorTexture(0, 0, 0, BG_ALPHA)
  addLine(f, "TOP", "TOP")
  addLine(f, "BOTTOM", "BOTTOM")
  addLine(f, "LEFT", "LEFT", true)
  addLine(f, "RIGHT", "RIGHT", true)
end

local function addIcon(f, texture, side)
  local icon = f:CreateTexture(nil, "ARTWORK")
  icon:SetSize(ICON_SIZE, ICON_SIZE)
  icon:SetPoint("TOP" .. side, f, "TOP" .. side, side == "LEFT" and 22 or -22, -24)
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
  local bodyFont = makeFont("FundraiserPopupBodyFont", "GameFontHighlightLarge", 16, "OUTLINE")
  local rankFont = makeFont("FundraiserPopupRankFont", "GameFontNormalLarge", 22, "OUTLINE")
  local detailFont = makeFont("FundraiserPopupDetailFont", "GameFontHighlight", 13, "OUTLINE")
  local smallFont = makeFont("FundraiserPopupSmallFont", "GameFontDisableSmall", 11, "OUTLINE")

  local f = CreateFrame("Frame", "FundraiserReminderFrame", UIParent)
  f:SetSize(WIDTH, HEIGHT)
  f:SetPoint("CENTER", UIParent, "CENTER", 0, OFFSET_Y)
  f:SetFrameStrata("FULLSCREEN_DIALOG")
  f:EnableMouse(true)
  f:SetAlpha(0)
  f:Hide()

  setBackground(f)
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
  f.body:SetPoint("TOPLEFT", f.title, "BOTTOMLEFT", 0, -10)
  f.body:SetPoint("TOPRIGHT", f.title, "BOTTOMRIGHT", 0, -10)
  f.body:SetWordWrap(true)

  -- Divider between the message (top) and the personal block (bottom).
  local divider = f:CreateTexture(nil, "BORDER")
  divider:SetHeight(1)
  divider:SetPoint("TOPLEFT", f, "TOPLEFT", 60, -130)
  divider:SetPoint("TOPRIGHT", f, "TOPRIGHT", -60, -130)
  divider:SetColorTexture(1, 1, 1, 0.18)

  -- Donor title: the rank badge, larger than the body text, in gold.
  f.rank = f:CreateFontString(nil, "ARTWORK")
  f.rank:SetFontObject(rankFont)
  f.rank:SetTextColor(GOLD[1], GOLD[2], GOLD[3])
  f.rank:SetPoint("TOP", f, "TOP", 0, -142)

  f.donated = f:CreateFontString(nil, "ARTWORK")
  f.donated:SetFontObject(detailFont)
  f.donated:SetTextColor(0.92, 0.96, 1)
  f.donated:SetPoint("TOP", f.rank, "BOTTOM", 0, -3)

  -- Goal bar: dark track with a gold fill whose width follows the raised share.
  f.barTrack = f:CreateTexture(nil, "ARTWORK")
  f.barTrack:SetSize(BAR_WIDTH, BAR_HEIGHT)
  f.barTrack:SetPoint("TOP", f.donated, "BOTTOM", 0, -12)
  f.barTrack:SetColorTexture(1, 1, 1, 0.14)
  f.barFill = f:CreateTexture(nil, "OVERLAY")
  f.barFill:SetHeight(BAR_HEIGHT)
  f.barFill:SetPoint("LEFT", f.barTrack, "LEFT")
  f.barFill:SetColorTexture(GOLD[1], GOLD[2], GOLD[3], 0.95)

  f.progress = f:CreateFontString(nil, "ARTWORK")
  f.progress:SetFontObject(detailFont)
  f.progress:SetTextColor(0.92, 0.96, 1)
  f.progress:SetJustifyH("CENTER")
  f.progress:SetPoint("TOP", f.barTrack, "BOTTOM", 0, -6)

  f.hint = f:CreateFontString(nil, "ARTWORK")
  f.hint:SetFontObject(smallFont)
  f.hint:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -12, 8)
  f.hint:SetText(Fundraiser:T("REMINDER_DISMISS_HINT"))
  f.hint:SetTextColor(0.75, 0.75, 0.75)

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
  local ratio = Fundraiser.Domain.Reminder.Progress(raised, goal)
  if ratio then
    f.barTrack:Show()
    f.barFill:SetWidth(math.max(0.001, BAR_WIDTH * ratio))
    f.barFill:SetShown(ratio > 0)
    if raised >= goal then
      f.progress:SetText(Fundraiser:T("REMINDER_GOAL_REACHED"))
    else
      f.progress:SetText(Fundraiser:T("REMINDER_REMAINING_FMT", Fundraiser.FormatCopper(goal - raised)))
    end
  else
    f.barTrack:Hide()
    f.barFill:Hide()
    f.progress:SetText("")
  end
  local titleKey = Fundraiser.Domain.Titles.KeyFor(donated, goal)
  f.rank:SetText(Fundraiser:T("TITLE_" .. titleKey))
  f.donated:SetText(Fundraiser:T("REMINDER_DONATED_FMT", Fundraiser.FormatCopper(donated)))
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

-- Audit page: local log of campaign, reset, settings and sync actions (never ledger rows), newest
-- first. Officers only (Window:Access().audit). Layout mirrors the Ledger page table.
Fundraiser = Fundraiser or {}
Fundraiser.UI = Fundraiser.UI or {}

local Audit = {}
Fundraiser.UI.Audit = Audit

local PANEL_W = 620
local MARGIN = 16
local CARD_PAD = 10
local CARD_W = PANEL_W - 2 * MARGIN
local ROWS = 18
local ROW_H = 18
local HEADER_Y = -28
local LIST_TOP = -46
local TABLE_CARD_H = -LIST_TOP + ROWS * ROW_H + 12
local TABLE_W = CARD_W - CARD_PAD - 34
local COL_TIME_X, COL_TIME_W = 4, 100
local COL_ACTOR_X, COL_ACTOR_W = 104, 96
local COL_ACTION_X, COL_ACTION_W = 200, 110
local COL_DETAIL_X, COL_DETAIL_W = 310, TABLE_W - 310
local GRID_X = { 0, COL_ACTOR_X - 4, COL_ACTION_X - 4, COL_DETAIL_X - 4, TABLE_W - 1 }
local GRID_COLOR = { 0.55, 0.50, 0.35, 0.55 }

local function formatDate(at)
  at = tonumber(at) or 0
  if at <= 0 then
    return "-"
  end
  return date("%y-%m-%d %H:%M", at)
end

local function makeCell(parent, template, x, width)
  local fs = parent:CreateFontString(nil, "ARTWORK", template)
  fs:SetPoint("LEFT", x + 2, 0)
  fs:SetWidth(width - 6)
  fs:SetJustifyH("LEFT")
  fs:SetWordWrap(false)
  return fs
end

local function addGrid(frame)
  frame.bg = frame:CreateTexture(nil, "BACKGROUND")
  frame.bg:SetAllPoints()
  frame.bg:SetColorTexture(0, 0, 0, 0)
  for _, x in ipairs(GRID_X) do
    local v = frame:CreateTexture(nil, "BORDER")
    v:SetColorTexture(GRID_COLOR[1], GRID_COLOR[2], GRID_COLOR[3], GRID_COLOR[4])
    v:SetWidth(1)
    v:SetPoint("TOPLEFT", x, 0)
    v:SetPoint("BOTTOMLEFT", x, 0)
  end
  local b = frame:CreateTexture(nil, "BORDER")
  b:SetColorTexture(GRID_COLOR[1], GRID_COLOR[2], GRID_COLOR[3], GRID_COLOR[4])
  b:SetHeight(1)
  b:SetPoint("BOTTOMLEFT", 0, 0)
  b:SetPoint("BOTTOMRIGHT", 0, 0)
end

local function actionLabel(action)
  local key = "AUDIT_ACTION_" .. tostring(action)
  local text = Fundraiser:T(key)
  return text ~= key and text or tostring(action)
end

-- Builds the panel inside the shell window (called once from Window:Ensure).
function Audit:Attach(shell)
  if self.frame then
    return self.frame
  end
  local Window = Fundraiser.UI.Window
  local f = CreateFrame("Frame", "FundraiserAuditPanel", shell)
  f:SetPoint("TOPLEFT", shell, "TOPLEFT", Window.NAV_W, -Window.HEADER_H)
  f:SetPoint("BOTTOMRIGHT", 0, 0)
  f:Hide()

  local card = Window.MakeCard(f, "FundraiserAuditCard", CARD_W, TABLE_CARD_H)
  card:SetPoint("TOPLEFT", MARGIN, -34)
  card.title:SetText(Fundraiser:T("CARD_AUDIT"))

  f.count = card:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
  f.count:SetPoint("TOPRIGHT", -CARD_PAD - 90, -8)

  local clear = Fundraiser.UI.Lib.Button(card, {
    name = "FundraiserAuditClearButton",
    text = Fundraiser:T("BTN_AUDIT_CLEAR"),
    width = 80,
    height = 20,
    kind = "danger",
  })
  clear:SetPoint("TOPRIGHT", card, "TOPRIGHT", -CARD_PAD, -4)
  clear:SetScript("OnClick", function()
    Audit:ConfirmClear()
  end)

  local header = CreateFrame("Frame", nil, card)
  header:SetPoint("TOPLEFT", CARD_PAD, HEADER_Y)
  header:SetSize(TABLE_W, ROW_H)
  addGrid(header)
  header.bg:SetColorTexture(1, 0.82, 0, 0.18)
  makeCell(header, "GameFontNormalSmall", COL_TIME_X, COL_TIME_W):SetText(Fundraiser:T("AUDIT_COL_TIME"))
  makeCell(header, "GameFontNormalSmall", COL_ACTOR_X, COL_ACTOR_W):SetText(Fundraiser:T("AUDIT_COL_ACTOR"))
  makeCell(header, "GameFontNormalSmall", COL_ACTION_X, COL_ACTION_W):SetText(Fundraiser:T("AUDIT_COL_ACTION"))
  makeCell(header, "GameFontNormalSmall", COL_DETAIL_X, COL_DETAIL_W):SetText(Fundraiser:T("AUDIT_COL_DETAIL"))

  local scroll = CreateFrame("ScrollFrame", "FundraiserAuditScroll", card, "FauxScrollFrameTemplate")
  scroll:SetPoint("TOPLEFT", CARD_PAD, LIST_TOP)
  scroll:SetPoint("BOTTOMRIGHT", -34, 12)
  scroll:SetScript("OnVerticalScroll", function(self, offset)
    FauxScrollFrame_OnVerticalScroll(self, offset, ROW_H, function()
      Audit:UpdateRows()
    end)
  end)
  f.scroll = scroll

  f.rows = {}
  for i = 1, ROWS do
    local r = CreateFrame("Frame", nil, card)
    r:SetSize(TABLE_W, ROW_H)
    addGrid(r)
    r:SetPoint("TOPLEFT", CARD_PAD, LIST_TOP - (i - 1) * ROW_H)
    r.time = makeCell(r, "GameFontHighlightSmall", COL_TIME_X, COL_TIME_W)
    r.actor = makeCell(r, "GameFontHighlightSmall", COL_ACTOR_X, COL_ACTOR_W)
    r.action = makeCell(r, "GameFontHighlightSmall", COL_ACTION_X, COL_ACTION_W)
    r.detail = makeCell(r, "GameFontHighlightSmall", COL_DETAIL_X, COL_DETAIL_W)
    -- Full detail on hover: it is long and the cell is truncated.
    r:EnableMouse(true)
    r:SetScript("OnEnter", function(self)
      if self.entry and GameTooltip then
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText(actionLabel(self.entry.action), 1, 1, 1)
        GameTooltip:AddLine(self.entry.actor .. " - " .. formatDate(self.entry.at), 1, 0.82, 0, true)
        GameTooltip:AddLine(self.entry.detail, 1, 1, 1, true)
        GameTooltip:Show()
      end
    end)
    r:SetScript("OnLeave", function()
      if GameTooltip then
        GameTooltip:Hide()
      end
    end)
    f.rows[i] = r
  end

  self.frame = f
  return f
end

function Audit:UpdateRows()
  local f = self.frame
  if not f then
    return
  end
  local items = self.items or {}
  FauxScrollFrame_Update(f.scroll, #items, ROWS, ROW_H)
  local offset = FauxScrollFrame_GetOffset(f.scroll)
  for i = 1, ROWS do
    local row = f.rows[i]
    local e = items[offset + i]
    row.entry = e
    if not e then
      row:Hide()
    else
      row:Show()
      row.bg:SetColorTexture(1, 1, 1, (offset + i) % 2 == 0 and 0.07 or 0.02)
      row.time:SetText(formatDate(e.at))
      row.actor:SetText(e.actor ~= "" and e.actor or "?")
      row.action:SetText(actionLabel(e.action))
      row.detail:SetText(e.detail)
    end
  end
end

function Audit:Refresh()
  local f = self.frame
  if not f then
    return
  end
  local Store = Fundraiser.Adapters.Store
  self.items = Fundraiser.Domain.Audit.NewestFirst(Store:GetAudit())
  f.count:SetText(#self.items == 0 and Fundraiser:T("AUDIT_EMPTY") or Fundraiser:T("AUDIT_COUNT_FMT", #self.items))
  self:UpdateRows()
end

function Audit:ConfirmClear()
  local function accept()
    Fundraiser.Adapters.Store:ClearAudit()
    -- The clearing itself stays on record.
    Fundraiser.Adapters.Audit.Log("AUDIT_CLEARED", "")
    Audit:Refresh()
  end
  if StaticPopupDialogs and StaticPopup_Show then
    StaticPopupDialogs["FUNDRAISER_CLEAR_AUDIT"] = {
      text = Fundraiser:T("AUDIT_CONFIRM_CLEAR"),
      button1 = YES or ACCEPT or "Yes",
      button2 = NO or CANCEL or "No",
      OnAccept = accept,
      timeout = 0,
      whileDead = 1,
      hideOnEscape = 1,
      preferredIndex = 3,
    }
    StaticPopup_Show("FUNDRAISER_CLEAR_AUDIT")
    return
  end
  accept()
end

-- Shell window: logo band on top, menu on the left, page content on the right.
-- Pages: status dashboard (default), New event form (Publish archives the current campaign),
-- and the ledger (UI/Ledger.lua).
-- Summary data comes from Domain/AdminSummary.lua so the rendering here stays thin.
Fundraiser = Fundraiser or {}
Fundraiser.UI = Fundraiser.UI or {}

local Window = {}
Fundraiser.UI.Window = Window
Window.NAV_W = 140
Window.HEADER_H = 56

-- Content width of a page (status/create/ledger); the shell adds the menu column on the left.
local FRAME_WIDTH = 620
local NAV_W = 140
-- Logo band under the title bar; page panels start this far below the frame top.
local HEADER_H = 56
local TITLE_BAR_H = 26
local LOGO_TEXTURE = "Interface\\AddOns\\fundraiser\\Media\\logo"
local LOGO_SIZE = 44
local SHELL_W = NAV_W + FRAME_WIDTH
-- Event card: name, detail, goal note and the donor title row.
local EVENT_CARD_H = 100
-- Tall enough for event + progress/ledger + chart + Settings row above the inset edge.
local FRAME_HEIGHT_STATUS = 512
-- One fixed shell height for every page (the Home page with goal widgets is the tallest).
local SHELL_H = FRAME_HEIGHT_STATUS + HEADER_H
local MARGIN = 16
local CONTENT_WIDTH = FRAME_WIDTH - 2 * MARGIN
local LABEL_WIDTH = 190
local FIELD_X = 214
local ROW_HEIGHT = 30
local CARD_GAP = 10
local CHART_MAX_BARS = 12
local CHART_BAR_MAX_W = 28
local CHART_Y_LABEL_W = 56
local CHART_X_LABEL_H = 20
-- Fallback height before the chart card has been laid out (it normally fills the page).
local CHART_CARD_H = 168
-- Gap between the chart card and the bottom of the Home page.
local CHART_CARD_BOTTOM = 12
local PROGRESS_CARD_H = 96
local COPPER_PER_GOLD = 10000
local COLOR_BAR = { 0.30, 0.65, 1.00, 1 }
local COLOR_BAR_HOVER = { 0.55, 0.82, 1.00, 1 }

local function money(copper)
  if Fundraiser.FormatCopper then
    return Fundraiser.FormatCopper(copper)
  end
  return tostring(copper or 0) .. "c"
end

local function showTooltip(owner, titleKey, bodyKey)
  if not GameTooltip then
    return
  end
  GameTooltip:SetOwner(owner, "ANCHOR_RIGHT")
  GameTooltip:SetText(Fundraiser:T(titleKey), 1, 1, 1)
  GameTooltip:AddLine(Fundraiser:T(bodyKey), 1, 0.82, 0, true)
  GameTooltip:Show()
end

local function hideTooltip()
  if GameTooltip then
    GameTooltip:Hide()
  end
end

local function confirmAction(dialogKey, textKey, onAccept)
  if StaticPopupDialogs and StaticPopup_Show then
    StaticPopupDialogs[dialogKey] = {
      text = Fundraiser:T(textKey),
      button1 = YES or ACCEPT or "Yes",
      button2 = NO or CANCEL or "No",
      OnAccept = onAccept,
      timeout = 0,
      whileDead = 1,
      hideOnEscape = 1,
      preferredIndex = 3,
    }
    StaticPopup_Show(dialogKey)
    return
  end
  onAccept()
end

local function flatUi()
  local cfg = Fundraiser.Config
  return cfg and cfg.FLAT_UI and Fundraiser.UI.Lib and Fundraiser.UI.Lib.CreateWindow ~= nil
end

local function applyCardBackdrop(frame)
  if flatUi() then
    local Lib = Fundraiser.UI.Lib
    Lib.ApplyPanelStyle(frame, Lib.Theme.CARD_BG, Lib.Theme.BORDER)
    return
  end
  if frame.SetBackdrop then
    frame:SetBackdrop({
      bgFile = "Interface\\Buttons\\WHITE8x8",
      edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
      tile = true,
      tileSize = 8,
      edgeSize = 12,
      insets = { left = 3, right = 3, top = 3, bottom = 3 },
    })
    frame:SetBackdropColor(0.08, 0.08, 0.1, 0.85)
    frame:SetBackdropBorderColor(0.4, 0.4, 0.45, 0.9)
  else
    local bg = frame:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints()
    bg:SetColorTexture(0.08, 0.08, 0.1, 0.85)
  end
end

local function makeCard(parent, name, width, height)
  local template = BackdropTemplateMixin and "BackdropTemplate" or nil
  local card = CreateFrame("Frame", name, parent, template)
  card:SetSize(width, height)
  applyCardBackdrop(card)
  local title = card:CreateFontString(nil, "ARTWORK", "GameFontNormal")
  title:SetPoint("TOPLEFT", 10, -8)
  title:SetJustifyH("LEFT")
  card.title = title
  return card
end

-- Shared with the ledger page so every page uses the same cards.
Window.MakeCard = makeCard

-- Size of the small icon buttons in the top bar (+, -, refresh).
local CARD_ACTION_BTN_SIZE = 24

-- Flat button (or the Blizzard template when FLAT_UI is off), see UI/Lib/Button.lua.
local function makeButton(parent, opts)
  return Fundraiser.UI.Lib.Button(parent, opts)
end

-- Default placement: top edge ~1/8 down the screen, above action bars / unit frames.
function Window:PlaceDefault(frame)
  frame = frame or self.frame
  if not frame then
    return
  end
  local screenH = 768
  if GetScreenHeight then
    screenH = GetScreenHeight() or screenH
  elseif UIParent and UIParent.GetHeight then
    screenH = UIParent:GetHeight() or screenH
  end
  frame:ClearAllPoints()
  frame:SetPoint("TOP", UIParent, "TOP", 0, -math.floor(screenH * 0.12))
  frame:SetFrameStrata("DIALOG")
  if frame.SetToplevel then
    frame:SetToplevel(true)
  end
  if frame.Raise then
    frame:Raise()
  end
end

function Window:Ensure()
  if self.frame then
    return self.frame
  end

  local flat = flatUi()
  local f
  if flat then
    -- Flat window: registers itself for Escape (UISpecialFrames) and draws its own title bar.
    f = Fundraiser.UI.Lib.CreateWindow({
      name = "FundraiserFrame",
      title = Fundraiser:T("WINDOW_TITLE"),
      width = SHELL_W,
      height = SHELL_H,
    })
  else
    f = CreateFrame("Frame", "FundraiserFrame", UIParent, "BasicFrameTemplateWithInset")
  end
  f:SetSize(SHELL_W, SHELL_H)
  f:SetFrameStrata("DIALOG")
  if f.SetToplevel then
    f:SetToplevel(true)
  end
  self:PlaceDefault(f)
  f:SetMovable(true)
  f:EnableMouse(true)
  f:RegisterForDrag("LeftButton")
  f:SetScript("OnDragStart", function(self)
    self:StartMoving()
  end)
  f:SetScript("OnDragStop", function(self)
    self:StopMovingOrSizing()
    Window.userMoved = true
  end)
  f:Hide()
  if f.TitleText then
    f.TitleText:SetText(Fundraiser:T("WINDOW_TITLE"))
  end
  if not flat then
    tinsert(UISpecialFrames, "FundraiserFrame")
  end

  -- Status dashboard (default).
  self:BuildShell(f)

  local status = CreateFrame("Frame", "FundraiserStatusPanel", f)
  status:SetPoint("TOPLEFT", NAV_W, -HEADER_H)
  status:SetPoint("BOTTOMRIGHT", 0, 0)
  f.statusPanel = status

  local y = -34
  local cardW = CONTENT_WIDTH
  local halfW = math.floor((CONTENT_WIDTH - CARD_GAP) / 2)

  -- Event card (full width).
  local eventCard = makeCard(status, "FundraiserEventCard", cardW, EVENT_CARD_H)
  eventCard:SetPoint("TOPLEFT", MARGIN, y)
  eventCard.title:SetText(Fundraiser:T("CARD_EVENT"))
  f.eventNameFs = eventCard:CreateFontString(nil, "ARTWORK", "GameFontNormalLarge")
  f.eventNameFs:SetPoint("TOPLEFT", 10, -28)
  f.eventNameFs:SetWidth(cardW - 20)
  f.eventNameFs:SetJustifyH("LEFT")
  f.eventDetailFs = eventCard:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
  f.eventDetailFs:SetPoint("TOPLEFT", f.eventNameFs, "BOTTOMLEFT", 0, -4)
  f.eventDetailFs:SetWidth(cardW - 20)
  f.eventDetailFs:SetJustifyH("LEFT")
  f.eventNoteFs = eventCard:CreateFontString(nil, "ARTWORK", "GameFontDisableSmall")
  f.eventNoteFs:SetPoint("TOPLEFT", f.eventDetailFs, "BOTTOMLEFT", 0, -2)
  f.eventNoteFs:SetWidth(cardW - 20)
  f.eventNoteFs:SetJustifyH("LEFT")
  -- Donor title of the current player: gold, under the event info (it is about this event).
  f.playerTitle = eventCard:CreateFontString(nil, "ARTWORK", "GameFontNormal")
  f.playerTitle:SetPoint("TOPLEFT", f.eventNoteFs, "BOTTOMLEFT", 0, -6)
  f.playerTitle:SetWidth(cardW - 20)
  f.playerTitle:SetJustifyH("LEFT")
  f.playerTitle:SetTextColor(1, 0.82, 0)
  f.playerTitleHit = CreateFrame("Frame", nil, eventCard)
  f.playerTitleHit:SetPoint("TOPLEFT", f.playerTitle, "TOPLEFT", 0, 2)
  f.playerTitleHit:SetPoint("BOTTOMRIGHT", f.playerTitle, "BOTTOMRIGHT", 0, -2)
  f.playerTitleHit:EnableMouse(true)
  f.playerTitleHit:SetScript("OnEnter", function(self)
    local Store = Fundraiser.Adapters.Store
    local event = Store:GetEvent()
    local goal = event and tonumber(event.goalCopper) or 0
    local nextTier = Fundraiser.Domain.Titles.Next(Window.playerDonated or 0, goal)
    GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
    GameTooltip:SetText(Fundraiser:T("TIP_PLAYER_TITLE_TITLE"), 1, 1, 1)
    if nextTier then
      GameTooltip:AddLine(
        Fundraiser:T(
          "TIP_PLAYER_TITLE_NEXT_FMT",
          Fundraiser:T("TITLE_" .. nextTier.key),
          nextTier.percent,
          Fundraiser.FormatCopper(nextTier.remainingCopper)
        ),
        0.8, 0.8, 0.8, true
      )
    else
      GameTooltip:AddLine(Fundraiser:T("TIP_PLAYER_TITLE_MAX"), 0.8, 0.8, 0.8, true)
    end
    GameTooltip:Show()
  end)
  f.playerTitleHit:SetScript("OnLeave", hideTooltip)
  -- +/- (new / end event) and refresh live in the top bar; the card body is display-only.
  f.eventCard = eventCard
  y = y - EVENT_CARD_H - CARD_GAP

  -- Row Y for progress/ledger; chart and actions are re-anchored in Refresh.
  f.dashboardMidY = y

  -- Progress card (left) - only shown when the event has a numeric goal.
  local progressCard = makeCard(status, "FundraiserProgressCard", halfW, PROGRESS_CARD_H)
  progressCard:SetPoint("TOPLEFT", MARGIN, y)
  progressCard.title:SetText(Fundraiser:T("CARD_PROGRESS"))
  f.progressText = progressCard:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
  f.progressText:SetPoint("TOPLEFT", 10, -28)
  f.progressText:SetWidth(halfW - 20)
  f.progressText:SetJustifyH("LEFT")
  f.progressPct = progressCard:CreateFontString(nil, "ARTWORK", "GameFontNormalLarge")
  f.progressPct:SetPoint("TOPLEFT", 10, -46)
  f.progressPct:SetJustifyH("LEFT")
  local bar = CreateFrame("StatusBar", "FundraiserProgressBar", progressCard)
  bar:SetSize(halfW - 20, 14)
  bar:SetPoint("BOTTOMLEFT", 10, 14)
  bar:SetMinMaxValues(0, 100)
  bar:SetValue(0)
  if bar.SetStatusBarTexture then
    bar:SetStatusBarTexture("Interface\\TARGETINGFRAME\\UI-StatusBar")
  end
  if bar.SetStatusBarColor then
    bar:SetStatusBarColor(0.2, 0.7, 0.3, 1)
  end
  local barBg = bar:CreateTexture(nil, "BACKGROUND")
  barBg:SetAllPoints()
  barBg:SetColorTexture(0.15, 0.15, 0.15, 0.9)
  f.progressBar = bar
  f.progressCard = progressCard

  -- Ledger card (beside progress when goal exists; full width otherwise).
  local ledgerCard = makeCard(status, "FundraiserLedgerCard", halfW, PROGRESS_CARD_H)
  ledgerCard:SetPoint("TOPLEFT", MARGIN + halfW + CARD_GAP, y)
  ledgerCard.title:SetText(Fundraiser:T("CARD_LEDGER"))
  f.ledgerStatus = ledgerCard:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
  f.ledgerStatus:SetPoint("TOPLEFT", 10, -32)
  f.ledgerStatus:SetWidth(halfW - 20)
  f.ledgerStatus:SetJustifyH("LEFT")
  f.ledgerStatus:SetJustifyV("TOP")
  -- Whole ledger card is clickable (opens the ledger page); refresh is in the top bar.
  ledgerCard:EnableMouse(true)
  ledgerCard:SetScript("OnMouseUp", function(_, button)
    if button == "LeftButton" then
      Fundraiser:ToggleLedgerUi()
    end
  end)
  ledgerCard:SetScript("OnEnter", function(self)
    showTooltip(self, "TIP_OPEN_LEDGER_TITLE", "TIP_OPEN_LEDGER_BODY")
  end)
  ledgerCard:SetScript("OnLeave", hideTooltip)
  f.ledgerCard = ledgerCard

  -- Chart card: bar chart of the amount donated per donor (only when numeric goal exists).
  local chartCard = makeCard(status, "FundraiserChartCard", cardW, CHART_CARD_H)
  chartCard:SetPoint("TOPLEFT", MARGIN, y - PROGRESS_CARD_H - CARD_GAP)
  chartCard:SetPoint("BOTTOMRIGHT", status, "BOTTOMRIGHT", -MARGIN, CHART_CARD_BOTTOM)
  chartCard.title:SetText(Fundraiser:T("CARD_CHART"))
  f.chartEmpty = chartCard:CreateFontString(nil, "ARTWORK", "GameFontDisableSmall")
  f.chartEmpty:SetPoint("CENTER", 0, -6)
  f.chartEmpty:SetText(Fundraiser:T("CHART_EMPTY"))
  -- "+N more" when there are more donors than bars.
  f.chartMore = chartCard:CreateFontString(nil, "ARTWORK", "GameFontDisableSmall")
  f.chartMore:SetPoint("TOPRIGHT", -12, -10)
  f.chartMore:Hide()

  local plot = CreateFrame("Frame", "FundraiserChartPlot", chartCard)
  -- Leave room for Y labels (left) and the initials (below).
  plot:SetPoint("TOPLEFT", 12 + CHART_Y_LABEL_W, -28)
  plot:SetPoint("BOTTOMRIGHT", -12, 12 + CHART_X_LABEL_H)
  f.chartPlot = plot
  plot:SetScript("OnSizeChanged", function()
    if f.chartSeries then
      Window:UpdateChart(f.chartSeries)
    end
  end)

  local plotBg = plot:CreateTexture(nil, "BACKGROUND")
  plotBg:SetAllPoints()
  plotBg:SetColorTexture(0.05, 0.05, 0.06, 0.6)

  -- One frame per bar: the whole column is the mouse target, the fill and the initials sit in it.
  f.chartBars = {}
  for i = 1, CHART_MAX_BARS do
    local bar = CreateFrame("Frame", nil, plot)
    bar:EnableMouse(true)
    bar.fill = bar:CreateTexture(nil, "ARTWORK")
    bar.fill:SetColorTexture(COLOR_BAR[1], COLOR_BAR[2], COLOR_BAR[3], COLOR_BAR[4])
    bar.label = bar:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    bar.label:SetPoint("TOP", bar, "BOTTOM", 0, -6)
    bar:SetScript("OnEnter", function(self)
      self.fill:SetColorTexture(COLOR_BAR_HOVER[1], COLOR_BAR_HOVER[2], COLOR_BAR_HOVER[3], COLOR_BAR_HOVER[4])
      local data = self.data
      if not data or not GameTooltip then
        return
      end
      GameTooltip:SetOwner(self, "ANCHOR_TOP")
      GameTooltip:SetText(data.name ~= "" and data.name or Fundraiser:T("CHART_UNKNOWN_DONOR"), 1, 1, 1)
      GameTooltip:AddLine(money(data.copper), 1, 0.82, 0)
      local total = f.chartTotal or 0
      if total > 0 then
        local pct = math.floor(data.copper / total * 100 + 0.5)
        GameTooltip:AddLine(Fundraiser:T("CHART_SHARE_FMT", pct), 0.8, 0.8, 0.8)
      end
      GameTooltip:Show()
    end)
    bar:SetScript("OnLeave", function(self)
      self.fill:SetColorTexture(COLOR_BAR[1], COLOR_BAR[2], COLOR_BAR[3], COLOR_BAR[4])
      hideTooltip()
    end)
    bar:Hide()
    f.chartBars[i] = bar
  end

  f.chartYLabels = {}
  for i = 1, 3 do
    local fs = chartCard:CreateFontString(nil, "ARTWORK", "GameFontDisableSmall")
    fs:SetWidth(CHART_Y_LABEL_W - 4)
    fs:SetJustifyH("RIGHT")
    f.chartYLabels[i] = fs
  end
  f.chartCard = chartCard

  f.halfW = halfW
  f.cardW = cardW

  -- Create / publish view (hidden by default).
  local create = CreateFrame("Frame", "FundraiserCreatePanel", f)
  create:SetPoint("TOPLEFT", NAV_W, -HEADER_H)
  create:SetPoint("BOTTOMRIGHT", 0, 0)
  create:Hide()
  f.createPanel = create

  local function divider(parent, at)
    local line = parent:CreateTexture(nil, "ARTWORK")
    line:SetColorTexture(1, 1, 1, 0.15)
    line:SetSize(CONTENT_WIDTH, 1)
    line:SetPoint("TOPLEFT", MARGIN, at)
    return line
  end

  local cy = -34
  local formTitle = create:CreateFontString(nil, "ARTWORK", "GameFontNormal")
  formTitle:SetPoint("TOPLEFT", MARGIN, cy)
  formTitle:SetText(Fundraiser:T("SECTION_EVENT_FORM"))
  divider(create, cy - 18)
  cy = cy - 28

  f.createWarn = create:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
  f.createWarn:SetPoint("TOPLEFT", MARGIN, cy)
  f.createWarn:SetWidth(CONTENT_WIDTH)
  f.createWarn:SetJustifyH("LEFT")
  f.createWarn:SetWordWrap(true)
  f.createWarn:SetText(Fundraiser:T("CREATE_ARCHIVE_WARN"))
  cy = cy - 32

  local function field(labelKey, name, width)
    local fs = create:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
    fs:SetPoint("TOPLEFT", MARGIN, cy - 3)
    fs:SetWidth(LABEL_WIDTH)
    fs:SetJustifyH("LEFT")
    fs:SetText(Fundraiser:T(labelKey))
    local eb = CreateFrame("EditBox", name, create, "InputBoxTemplate")
    eb:SetSize(width, 20)
    eb:SetPoint("TOPLEFT", FIELD_X, cy)
    eb:SetAutoFocus(false)
    cy = cy - ROW_HEIGHT
    return eb
  end

  f.eventName = field("LABEL_EVENT_NAME", "FundraiserEventName", 240)
  f.goalGold = field("LABEL_GOAL_GOLD", "FundraiserGoalGold", 80)
  f.goal = field("LABEL_GOAL_NOTE", "FundraiserGoalNote", 240)

  local publish = makeButton(create, {
    name = "FundraiserPublishButton",
    text = Fundraiser:T("BTN_PUBLISH"),
    width = 140,
    height = 24,
    kind = "primary",
  })
  publish:SetPoint("TOPLEFT", MARGIN, cy - 4)
  publish:SetScript("OnClick", function()
    Window:Publish()
  end)

  local cancel = makeButton(create, {
    name = "FundraiserCreateCancelButton",
    text = Fundraiser:T("BTN_CANCEL"),
    width = 100,
    height = 24,
  })
  cancel:SetPoint("LEFT", publish, "RIGHT", 8, 0)
  cancel:SetScript("OnClick", function()
    Window:ShowStatus()
  end)

  if Fundraiser.UI.Ledger and Fundraiser.UI.Ledger.Attach then
    Fundraiser.UI.Ledger:Attach(f)
  end
  if Fundraiser.UI.Audit and Fundraiser.UI.Audit.Attach then
    Fundraiser.UI.Audit:Attach(f)
  end

  f:SetScript("OnShow", function()
    if not Window.userMoved then
      Window:PlaceDefault(f)
    else
      f:SetFrameStrata("DIALOG")
      if f.Raise then
        f:Raise()
      end
    end
    local page = Window.pendingPage or "status"
    Window.pendingPage = nil
    Window:ShowPage(page)
  end)

  self.view = "status"
  self.userMoved = false
  self.frame = f
  return f
end

-- Logo band + left menu (built once; pages are the panels anchored beside the menu).
local NAV_ITEMS = {
  { page = "status", key = "NAV_STATUS", needs = "officer", tip = "TIP_NAV_STATUS" },
  { page = "ledger", key = "NAV_LEDGER", needs = "ledger", tip = "TIP_NAV_LEDGER" },
  { page = "audit", key = "NAV_AUDIT", needs = "audit", tip = "TIP_NAV_AUDIT" },
  { page = "advanced", key = "NAV_ADVANCED", needs = "donation", tip = "TIP_NAV_ADVANCED" },
  -- Actions pinned to the menu bottom (not pages): Set MOTD, Settings.
  { page = "motd", key = "BTN_SET_MOTD", needs = "motd", action = "motd", tip = "TIP_SET_MOTD" },
  { page = "settings", key = "NAV_SETTINGS", needs = "officer", action = "settings", tip = "TIP_NAV_SETTINGS" },
}

function Window:BuildShell(f)
  local bandTop = -TITLE_BAR_H
  local logo = f:CreateTexture(nil, "ARTWORK")
  logo:SetTexture(LOGO_TEXTURE)
  logo:SetSize(LOGO_SIZE, LOGO_SIZE)
  logo:SetPoint("TOPLEFT", 14, bandTop - 6)
  f.logo = logo

  f.brand = f:CreateFontString(nil, "ARTWORK", "GameFontNormalLarge")
  f.brand:SetPoint("TOPLEFT", logo, "TOPRIGHT", 10, -4)
  f.brand:SetText(Fundraiser:T("WINDOW_TITLE"))
  f.pageTitle = f:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
  f.pageTitle:SetPoint("TOPLEFT", f.brand, "BOTTOMLEFT", 0, -3)

  local function line(horizontal)
    local t = f:CreateTexture(nil, "ARTWORK")
    t:SetColorTexture(1, 1, 1, 0.15)
    if horizontal then
      t:SetHeight(1)
      t:SetPoint("TOPLEFT", 8, bandTop - HEADER_H)
      t:SetPoint("TOPRIGHT", -8, bandTop - HEADER_H)
    else
      t:SetWidth(1)
      t:SetPoint("TOPLEFT", NAV_W, bandTop - HEADER_H)
      t:SetPoint("BOTTOMLEFT", NAV_W, 8)
    end
    return t
  end
  line(true)
  line(false)

  f.navButtons = {}
  for _, item in ipairs(NAV_ITEMS) do
    local b = makeButton(f, {
      name = "FundraiserNav_" .. item.page,
      text = Fundraiser:T(item.key),
      width = NAV_W - 20,
      height = 26,
    })
    b:SetScript("OnClick", function()
      if item.action == "motd" then
        Fundraiser.UI.Ledger:ConfirmSetMotd()
        return
      end
      if item.action == "settings" then
        if Fundraiser.Options and Fundraiser.Options.Open then
          Fundraiser.Options:Open()
        end
        return
      end
      Window:ShowPage(item.page)
    end)
    b.item = item
    -- Every menu entry describes what it does: <tip>_TITLE / <tip>_BODY in the locale.
    b:SetScript("OnEnter", function(self)
      showTooltip(self, item.tip .. "_TITLE", item.tip .. "_BODY")
    end)
    b:SetScript("OnLeave", hideTooltip)
    f.navButtons[#f.navButtons + 1] = b
  end

  -- Top bar actions, right-aligned, left to right: [refresh] current page, [-] end event, [+] new event.
  local refresh = makeButton(f, {
    name = "FundraiserRefreshButton",
    width = CARD_ACTION_BTN_SIZE,
    height = CARD_ACTION_BTN_SIZE,
    icon = "Interface\\Buttons\\UI-RefreshButton",
  })
  refresh:ClearAllPoints()
  refresh:SetPoint("TOPRIGHT", -16, bandTop - 18)
  refresh:SetScript("OnClick", function()
    Window:RefreshCurrent()
  end)
  refresh:SetScript("OnEnter", function(self)
    showTooltip(self, "TIP_REFRESH_TITLE", "TIP_REFRESH_BODY")
  end)
  refresh:SetScript("OnLeave", hideTooltip)
  f.refreshBtn = refresh

  -- New event: primary "+" button.
  local newEvent = makeButton(f, {
    name = "FundraiserNewEventButton",
    width = CARD_ACTION_BTN_SIZE,
    height = CARD_ACTION_BTN_SIZE,
    glyph = "+",
    kind = "primary",
  })
  newEvent:ClearAllPoints()
  newEvent:SetPoint("RIGHT", refresh, "LEFT", -6, 0)
  newEvent:SetScript("OnClick", function()
    Window:ShowCreate()
  end)
  newEvent:SetScript("OnEnter", function(self)
    showTooltip(self, "TIP_NEW_EVENT_TITLE", "TIP_NEW_EVENT_BODY")
  end)
  newEvent:SetScript("OnLeave", hideTooltip)
  f.newEventBtn = newEvent

  -- End event: red "-" button (archive + guild campaign wipe).
  local endEvent = makeButton(f, {
    name = "FundraiserEndEventButton",
    width = CARD_ACTION_BTN_SIZE,
    height = CARD_ACTION_BTN_SIZE,
    glyph = "-",
    kind = "danger",
  })
  endEvent:ClearAllPoints()
  endEvent:SetPoint("RIGHT", newEvent, "LEFT", -4, 0)
  endEvent:SetScript("OnClick", function()
    Window:ConfirmEndEvent()
  end)
  endEvent:SetScript("OnEnter", function(self)
    showTooltip(self, "TIP_END_EVENT_TITLE", "TIP_END_EVENT_BODY")
  end)
  endEvent:SetScript("OnLeave", hideTooltip)
  endEvent:Hide()
  f.endEventBtn = endEvent

  newEvent:ClearAllPoints()
  newEvent:SetPoint("TOPRIGHT", -16, bandTop - 18)
  endEvent:ClearAllPoints()
  endEvent:SetPoint("RIGHT", newEvent, "LEFT", -4, 0)
  refresh:ClearAllPoints()
  refresh:SetPoint("RIGHT", endEvent, "LEFT", -6, 0)
end

local function isOfficer()
  return Fundraiser:CanOpenAdminUi()
end

local function canSeeLedger()
  return Fundraiser:CanOpenLedgerUi()
end

local ShellPages = Fundraiser.Domain.ShellPages

-- What the current player may use; ShellPages decides pages and menu entries from it.
function Window:Access()
  local ledger = canSeeLedger()
  return {
    officer = isOfficer(),
    ledger = ledger,
    donation = Fundraiser.UI.Ledger:CanAddDonation() and true or false,
    motd = ledger and Fundraiser.UI.Ledger:CanSetMotd() and true or false,
    audit = isOfficer() and Fundraiser.Config.AUDIT == true,
  }
end

-- Show only the menu entries the player may use; mark the current page.
function Window:UpdateNav()
  local f = self.frame
  if not f or not f.navButtons then
    return
  end
  local access = self:Access()
  local y = -(TITLE_BAR_H + HEADER_H + 12)
  local bottomY = 14
  -- Bottom entries are listed top-to-bottom in NAV_ITEMS, so stack them upward from the end.
  for i = #f.navButtons, 1, -1 do
    local b = f.navButtons[i]
    if b.item.action then
      if ShellPages.Allowed(b.item.needs, access) then
        b:ClearAllPoints()
        b:SetPoint("BOTTOMLEFT", 10, bottomY)
        bottomY = bottomY + 30
        b:Show()
        if b.item.page == self.view then
          b:LockHighlight()
        else
          b:UnlockHighlight()
        end
      else
        b:Hide()
      end
    end
  end
  for _, b in ipairs(f.navButtons) do
    if not b.item.action then
      if ShellPages.Allowed(b.item.needs, access) then
        b:ClearAllPoints()
        b:SetPoint("TOPLEFT", 10, y)
        y = y - 30
        b:Show()
        if b.item.page == self.view then
          b:LockHighlight()
        else
          b:UnlockHighlight()
        end
      else
        b:Hide()
      end
    end
  end
  self:UpdateHeaderButtons()
end

local function setShown(frame, shown)
  if shown then
    frame:Show()
  else
    frame:Hide()
  end
end

-- Donor title of the current player for the active event (hidden without an event).
function Window:UpdatePlayerTitle()
  local f = self.frame
  if not f or not f.playerTitle then
    return
  end
  local Store = Fundraiser.Adapters.Store
  local event = Store:GetEvent()
  if not event then
    f.playerTitle:SetText("")
    f.playerTitleHit:Hide()
    return
  end
  local donated = Fundraiser.Domain.Reminder.DonorTotal(
    Store:GetContributions(),
    Fundraiser.Adapters.Roster:GetPlayerName(),
    event.id
  )
  self.playerDonated = donated
  local key = Fundraiser.Domain.Titles.KeyFor(donated, tonumber(event.goalCopper) or 0)
  f.playerTitle:SetText(
    Fundraiser:T("WINDOW_PLAYER_TITLE_FMT", Fundraiser:T("TITLE_" .. key), Fundraiser.FormatCopper(donated))
  )
  f.playerTitleHit:Show()
end

-- Top bar buttons: officers get +/-; refresh needs a page that can refresh (not the form).
function Window:UpdateHeaderButtons()
  local f = self.frame
  if not f or not f.refreshBtn then
    return
  end
  local officer = isOfficer()
  local onForm = self.view == "create" or self.view == "donation" or self.view == "advanced"
  local Store = Fundraiser.Adapters and Fundraiser.Adapters.Store
  local hasEvent = Store and Store:GetEvent() ~= nil
  setShown(f.refreshBtn, not onForm and (officer or canSeeLedger()))
  setShown(f.newEventBtn, officer and not onForm)
  setShown(
    f.endEventBtn,
    officer and not onForm and hasEvent and (Fundraiser.Config and Fundraiser.Config.END_EVENT) and true or false
  )
end

-- Refresh whichever page is showing.
function Window:RefreshCurrent()
  if self.view == "ledger" then
    Fundraiser.UI.Ledger:Refresh()
  elseif self.view == "audit" then
    Fundraiser.UI.Audit:Refresh()
  else
    self:Refresh()
  end
end

local function showOnly(f, which)
  setShown(f.statusPanel, which == "status")
  setShown(f.createPanel, which == "create")
  local Ledger = Fundraiser.UI.Ledger
  if Ledger and Ledger.frame then
    setShown(Ledger.frame, which == "ledger")
  end
  if Ledger and Ledger.donationFrame then
    setShown(Ledger.donationFrame, which == "donation")
  end
  if Ledger and Ledger.advancedFrame then
    setShown(Ledger.advancedFrame, which == "advanced")
  end
  local Audit = Fundraiser.UI.Audit
  if Audit and Audit.frame then
    setShown(Audit.frame, which == "audit")
  end
end

-- Open a page by name; officers get status/create, ledger viewers get the ledger.
function Window:ShowPage(page)
  local shown = ShellPages.Resolve(page, self:Access())
  if shown == "donation" then
    self:ShowDonation()
  elseif shown == "ledger" then
    self:ShowLedger()
  elseif shown == "create" then
    self:ShowCreate()
  elseif shown == "audit" then
    self:ShowAudit()
  elseif shown == "advanced" then
    self:ShowAdvanced()
  elseif shown == "status" then
    self:ShowStatus()
  else
    self:Hide()
  end
end

function Window:ShowStatus()
  local f = self:Ensure()
  self.view = "status"
  showOnly(f, "status")
  f.pageTitle:SetText(Fundraiser:T("NAV_STATUS"))
  self:UpdateNav()
  self:Refresh()
end

function Window:ShowLedger()
  local f = self:Ensure()
  local Ledger = Fundraiser.UI.Ledger
  self.view = "ledger"
  showOnly(f, "ledger")
  f.pageTitle:SetText(Fundraiser:T("NAV_LEDGER"))
  self:UpdateNav()
  Ledger:Refresh()
end

function Window:ShowAdvanced()
  local f = self:Ensure()
  self.view = "advanced"
  showOnly(f, "advanced")
  f.pageTitle:SetText(Fundraiser:T("NAV_ADVANCED"))
  self:UpdateNav()
end

function Window:ShowAudit()
  local f = self:Ensure()
  self.view = "audit"
  showOnly(f, "audit")
  f.pageTitle:SetText(Fundraiser:T("NAV_AUDIT"))
  self:UpdateNav()
  Fundraiser.UI.Audit:Refresh()
end

-- Manual donation form (officers).
-- With `row`, the same form edits that ledger row.
function Window:ShowDonation(row)
  local f = self:Ensure()
  self.view = "donation"
  showOnly(f, "donation")
  f.pageTitle:SetText(Fundraiser:T(row and "NAV_EDIT" or "NAV_DONATION"))
  Fundraiser.UI.Ledger:ResetDonationForm()
  if row then
    Fundraiser.UI.Ledger:LoadEditForm(row)
  end
  self:UpdateNav()
end

-- Open the shell on the ledger page (or close it when the ledger is already showing).
function Window:ToggleLedger()
  local f = self:Ensure()
  if f:IsShown() and self.view == "ledger" then
    f:Hide()
    return
  end
  if f:IsShown() then
    self:ShowLedger()
  else
    self.pendingPage = "ledger"
    f:Show()
  end
end

function Window:ShowCreate()
  local f = self:Ensure()
  self.view = "create"
  showOnly(f, "create")
  f.pageTitle:SetText(Fundraiser:T("NAV_CREATE"))
  self:UpdateNav()

  f.eventName:SetText("")
  f.goal:SetText("")
  f.goalGold:SetText("")

  local Store = Fundraiser.Adapters and Fundraiser.Adapters.Store
  local hasEvent = Store and Store.GetEvent and Store:GetEvent() ~= nil
  if hasEvent then
    f.createWarn:SetText(Fundraiser:T("CREATE_ARCHIVE_WARN"))
  else
    f.createWarn:SetText(Fundraiser:T("CREATE_HELP"))
  end
  f.createWarn:Show()
end

function Window:ConfirmEndEvent()
  if not (Fundraiser.Config and Fundraiser.Config.END_EVENT) then
    return
  end
  local Store = Fundraiser.Adapters and Fundraiser.Adapters.Store
  if not (Store and Store.GetEvent and Store:GetEvent()) then
    return
  end
  confirmAction("FUNDRAISER_END_EVENT", "CONFIRM_END_EVENT", function()
    Window:EndEvent()
  end)
end

function Window:EndEvent()
  local Store = Fundraiser.Adapters.Store
  local Roster = Fundraiser.Adapters.Roster
  local UC = Fundraiser.Application.UseCases
  local Sync = Fundraiser.Adapters.ThinGuildSync
  local now = (GetServerTime and GetServerTime()) or (time and time()) or 0
  local ok, mode = UC.EndActiveEvent({
    getEvent = function()
      return Store:GetEvent()
    end,
    getContributions = function()
      return Store:GetContributions()
    end,
    getArchives = function()
      return Store:GetArchives()
    end,
    archiveEvent = function(event, contributions, archivedAt)
      Store:ArchiveEvent(event, contributions, archivedAt)
    end,
    applyResetScope = function(scope)
      return Store:ApplyResetScope(scope)
    end,
    clearContributions = function()
      Store:ClearLedger()
    end,
    clearReminder = function()
      Store:SetReminderState({})
    end,
    clearEvent = function()
      Store:ClearEvent()
    end,
    bumpResetEpoch = function()
      return Store:BumpResetEpoch()
    end,
    broadcastReset = function(scope)
      return Sync and Sync.BroadcastReset and Sync:BroadcastReset(scope)
    end,
  }, {
    rankIndex = Roster:GetPlayerRankIndex(),
    name = Roster:GetPlayerName(),
    now = now,
  })
  if not ok then
    if DEFAULT_CHAT_FRAME then
      DEFAULT_CHAT_FRAME:AddMessage(
        Fundraiser:T("CHAT_PREFIX") .. Fundraiser:T("CHAT_END_EVENT_FAILED", tostring(mode or "?"))
      )
    end
    return
  end
  if DEFAULT_CHAT_FRAME then
    if mode == "guild" then
      DEFAULT_CHAT_FRAME:AddMessage(Fundraiser:T("CHAT_PREFIX") .. Fundraiser:T("CHAT_END_EVENT_OK"))
    else
      DEFAULT_CHAT_FRAME:AddMessage(Fundraiser:T("CHAT_PREFIX") .. Fundraiser:T("CHAT_END_EVENT_LOCAL_ONLY"))
    end
  end
  self:ShowStatus()
end

function Window:Publish()
  local f = self:Ensure()
  local Store = Fundraiser.Adapters.Store
  local Roster = Fundraiser.Adapters.Roster
  local UC = Fundraiser.Application.UseCases
  local gold = tonumber(f.goalGold:GetText())
  local goalCopper = 0
  if gold and gold > 0 then
    goalCopper = math.floor(gold * COPPER_PER_GOLD)
  end
  local fields = {
    name = f.eventName:GetText(),
    goal = f.goal:GetText(),
    goalCopper = goalCopper,
  }
  local deps = {
    getEvent = function()
      return Store:GetEvent()
    end,
    setEvent = function(e)
      Store:SetEvent(e)
    end,
    getContributions = function()
      return Store:GetContributions()
    end,
    archiveEvent = function(event, contributions, archivedAt)
      Store:ArchiveEvent(event, contributions, archivedAt)
    end,
    clearContributions = function()
      Store:ClearLedger()
    end,
    clearReminder = function()
      Store:SetReminderState({})
    end,
    broadcastEvent = function(e)
      Fundraiser.Adapters.ThinGuildSync:BroadcastEvent(e)
    end,
  }
  local actor = {
    rankIndex = Roster:GetPlayerRankIndex(),
    name = Roster:GetPlayerName(),
    now = (GetServerTime and GetServerTime()) or (time and time()) or 0,
  }
  local event, err = UC.PublishEvent(deps, fields, actor)
  if not event then
    if DEFAULT_CHAT_FRAME then
      local msg = err == "not_admin" and Fundraiser:T("CHAT_NOT_ADMIN")
        or err == "bad_goal" and Fundraiser:T("CHAT_BAD_GOAL")
        or tostring(err)
      DEFAULT_CHAT_FRAME:AddMessage(Fundraiser:T("CHAT_PREFIX") .. msg)
    end
    return
  end
  if DEFAULT_CHAT_FRAME then
    DEFAULT_CHAT_FRAME:AddMessage(Fundraiser:T("CHAT_PREFIX") .. Fundraiser:T("CHAT_EVENT_PUBLISHED", event.name))
  end
  self:ShowStatus()
end

local function formatAxisGold(copper)
  local g = math.floor((tonumber(copper) or 0) / COPPER_PER_GOLD)
  -- Gold-only axis tick with coin icon (compact chart label).
  if Fundraiser.FormatCopper then
    return Fundraiser.FormatCopper(g * COPPER_PER_GOLD, 10)
  end
  return g .. "g"
end

-- Show/hide progress + chart; ledger goes full width when goal widgets are hidden.
function Window:LayoutGoalWidgets(showGoal)
  local f = self.frame
  if not f then
    return
  end
  local midY = f.dashboardMidY
  local halfW = f.halfW
  local cardW = f.cardW

  f.ledgerCard:ClearAllPoints()
  if showGoal then
    f.progressCard:Show()
    f.chartCard:Show()
    f.progressCard:ClearAllPoints()
    f.progressCard:SetPoint("TOPLEFT", MARGIN, midY)
    f.progressCard:SetSize(halfW, PROGRESS_CARD_H)
    f.ledgerCard:SetPoint("TOPLEFT", MARGIN + halfW + CARD_GAP, midY)
    f.ledgerCard:SetSize(halfW, PROGRESS_CARD_H)
    f.ledgerStatus:SetWidth(halfW - 20)
    f.chartCard:ClearAllPoints()
    f.chartCard:SetPoint("TOPLEFT", MARGIN, midY - PROGRESS_CARD_H - CARD_GAP)
    f.chartCard:SetPoint("BOTTOMRIGHT", f.statusPanel, "BOTTOMRIGHT", -MARGIN, CHART_CARD_BOTTOM)
  else
    f.progressCard:Hide()
    f.chartCard:Hide()
    f.ledgerCard:SetPoint("TOPLEFT", MARGIN, midY)
    f.ledgerCard:SetSize(cardW, PROGRESS_CARD_H)
    f.ledgerStatus:SetWidth(cardW - 20)
  end
end

function Window:UpdateChart(series)
  local f = self.frame
  if not f or not f.chartBars or not f.chartCard:IsShown() then
    return
  end
  f.chartSeries = series
  local bars = series and series.bars or {}
  local maxY = math.max(tonumber(series and series.maxY) or 1, 1)
  f.chartTotal = (series and series.total) or 0
  local plot = f.chartPlot
  local width = plot:GetWidth()
  local height = plot:GetHeight()
  if not width or width < 1 then
    width = CONTENT_WIDTH - CHART_Y_LABEL_W - 24
  end
  if not height or height < 1 then
    height = CHART_CARD_H - 26 - 8 - CHART_X_LABEL_H
  end

  for i = 1, CHART_MAX_BARS do
    f.chartBars[i]:Hide()
  end

  if #bars == 0 then
    f.chartEmpty:Show()
    f.chartMore:Hide()
    for i = 1, 3 do
      f.chartYLabels[i]:Hide()
    end
    return
  end
  f.chartEmpty:Hide()

  -- Inner padding so bars and labels are not clipped on the plot edges.
  local padX = 8
  local padY = 6
  local innerW = math.max(1, width - padX * 2)
  local innerH = math.max(1, height - padY * 2)

  local n = math.min(#bars, CHART_MAX_BARS)
  local slot = innerW / n
  local barW = math.min(slot * 0.7, CHART_BAR_MAX_W)
  for i = 1, n do
    local bar = f.chartBars[i]
    bar.data = bars[i]
    bar:ClearAllPoints()
    bar:SetPoint("BOTTOMLEFT", plot, "BOTTOMLEFT", padX + (i - 1) * slot, 0)
    bar:SetSize(slot, height)
    bar.fill:ClearAllPoints()
    bar.fill:SetPoint("BOTTOM", bar, "BOTTOM", 0, padY)
    bar.fill:SetSize(barW, math.max(2, (bars[i].copper / maxY) * innerH))
    bar.label:SetText(bars[i].initials)
    bar:Show()
  end

  -- Y axis: max / mid / 0.
  local yVals = { maxY, maxY / 2, 0 }
  local yFracs = { 1, 0.5, 0 }
  for i = 1, 3 do
    local fs = f.chartYLabels[i]
    fs:ClearAllPoints()
    fs:SetPoint("RIGHT", plot, "BOTTOMLEFT", -8, padY + yFracs[i] * innerH)
    fs:SetText(formatAxisGold(yVals[i]))
    fs:Show()
  end

  local hidden = (series and series.hiddenCount) or 0
  if hidden > 0 then
    f.chartMore:SetText(Fundraiser:T("CHART_MORE_FMT", hidden))
    f.chartMore:Show()
  else
    f.chartMore:Hide()
  end
end

function Window:Refresh()
  local f = self:Ensure()
  if self.view ~= "status" then
    return
  end

  local Store = Fundraiser.Adapters.Store
  local Roster = Fundraiser.Adapters.Roster
  local UC = Fundraiser.Application.UseCases
  local Summary = Fundraiser.Domain.AdminSummary
  local Roles = Fundraiser.Domain.Roles
  local event = Store:GetEvent()

  local status = Summary.EventStatus(event)
  if status.hasEvent then
    f.eventNameFs:SetText(status.name)
    if status.startedAt > 0 and date then
      f.eventDetailFs:SetText(
        Fundraiser:T("STATUS_EVENT_STARTED_FMT", date("%d %b %Y", status.startedAt), status.revision)
      )
    else
      f.eventDetailFs:SetText(Fundraiser:T("STATUS_EVENT_DETAIL_FMT", status.revision))
    end
    if status.goalNote ~= "" then
      f.eventNoteFs:SetText(Fundraiser:T("STATUS_GOAL_NOTE_FMT", status.goalNote))
    else
      f.eventNoteFs:SetText("")
    end
  else
    f.eventNameFs:SetText(Fundraiser:T("SECTION_EVENT"))
    f.eventDetailFs:SetText(Fundraiser:T("STATUS_NO_EVENT"))
    f.eventNoteFs:SetText("")
  end
  self:UpdatePlayerTitle()
  self:UpdateHeaderButtons()

  local rows, total = {}, 0
  local canLedger = Fundraiser.Config.LEDGER
    and event
    and Roles.CanViewLedger(event, Roster:GetPlayerRankIndex(), Roster:GetPlayerName())
  if canLedger then
    rows, total = UC.GetLedger({
      getEvent = function()
        return Store:GetEvent()
      end,
      getContributions = function()
        return Store:GetContributions()
      end,
      getPlayerName = function()
        return Roster:GetPlayerName()
      end,
      getPlayerRankIndex = function()
        return Roster:GetPlayerRankIndex()
      end,
    }, event.id)
    local ledger = Summary.Ledger(rows, total)
    -- "Remaining" only when the event has a numeric goal.
    local remaining = Summary.Progress(ledger.total, status.goalCopper or 0)
    local lines = {}
    if ledger.count == 0 then
      lines[1] = Fundraiser:T("LEDGER_EMPTY")
    else
      lines[1] = Fundraiser:T("LEDGER_TOTAL_FMT", money(ledger.total))
    end
    if remaining.hasGoal then
      lines[#lines + 1] = Fundraiser:T("LEDGER_REMAINING_FMT", money(remaining.remaining))
    end
    if ledger.count > 0 then
      lines[#lines + 1] = Fundraiser:T("LEDGER_COUNT_FMT", ledger.count)
    end
    f.ledgerStatus:SetText(table.concat(lines, "\n"))
  else
    f.ledgerStatus:SetText(Fundraiser:T("LEDGER_OFFICER_ONLY"))
  end

  local goalCopper = status.goalCopper or 0
  local progress = Summary.Progress(canLedger and total or 0, goalCopper)
  -- Progress + chart only when the active event has a numeric goal.
  local showGoalWidgets = status.hasEvent and progress.hasGoal
  self:LayoutGoalWidgets(showGoalWidgets)
  if showGoalWidgets then
    if canLedger then
      f.progressText:SetText(Fundraiser:T("PROGRESS_FMT", money(progress.total), money(progress.goal)))
      f.progressPct:SetText(Fundraiser:T("PROGRESS_PCT_FMT", string.format("%.0f", progress.percent)))
      f.progressBar:SetValue(progress.cappedPercent)
      self:UpdateChart(Summary.DonorBars(rows, CHART_MAX_BARS))
    else
      f.progressText:SetText(Fundraiser:T("LEDGER_OFFICER_ONLY"))
      f.progressPct:SetText("")
      f.progressBar:SetValue(0)
      self:UpdateChart({ bars = {}, maxY = 1 })
    end
  end
end

function Window:Hide()
  if self.frame then
    self.frame:Hide()
  end
end

function Window:Toggle()
  local f = self:Ensure()
  if f:IsShown() then
    f:Hide()
  else
    f:Show()
  end
end

-- Ledger page: scrollable donation rows of the active event, then one summary line per
-- archived event. Data and gating come from UseCases.GetLedgerView (Domain/LedgerView.lua).
-- "Set MOTD" (shell menu) publishes today's status + top contributor to the guild message (always confirmed).
Fundraiser = Fundraiser or {}
Fundraiser.UI = Fundraiser.UI or {}

local Ledger = {}
Fundraiser.UI.Ledger = Ledger

-- Ledger is a page inside the shell window (UI/Window.lua): a panel under the logo band, right of the menu.
local PANEL_W = 620
-- Same outer margin, card gap and inner padding as the Home page (UI/Window.lua).
local MARGIN = 16
local CARD_GAP = 10
local CARD_PAD = 10
local CARD_W = PANEL_W - 2 * MARGIN
local SUMMARY_H = 96
-- Rows that fit the table card inside the fixed shell height (see SHELL_H in UI/Window.lua).
local ROWS = 15
local ROW_H = 18
local HEADER_Y = -28
local LIST_TOP = -46
local LIST_X = CARD_PAD
local TABLE_CARD_H = -LIST_TOP + ROWS * ROW_H + 12
local COL_TIME_X, COL_TIME_W = 4, 134
local COL_NAME_X, COL_NAME_W = 138, 128
local COL_DETAIL_X, COL_DETAIL_W = 270, 124
local COL_AMOUNT_W = 130
-- Leaves room for the scroll bar inside the card.
local TABLE_W = CARD_W - CARD_PAD - 34
-- Grid lines sit at the left edge of each column (and the table edges).
local GRID_X = { 0, COL_NAME_X - 4, COL_DETAIL_X - 4, TABLE_W - COL_AMOUNT_W - 8, TABLE_W - 1 }
local GRID_COLOR = { 0.55, 0.50, 0.35, 0.55 }
local COLOR_ARCHIVE = { 0.75, 0.75, 0.55 }
local COLOR_HEADER = { 1, 0.82, 0 }

local function money(copper, height)
  if Fundraiser.FormatCopper then
    return Fundraiser.FormatCopper(copper, height)
  end
  return tostring(copper or 0) .. "c"
end

local function formatDate(at)
  at = tonumber(at) or 0
  if at <= 0 then
    return "-"
  end
  return date("%y-%m-%d %H:%M", at)
end

local function kindLabel(kind)
  if kind == "ah" then
    return Fundraiser:T("LEDGER_KIND_AH")
  end
  if kind == "manual" then
    return Fundraiser:T("LEDGER_KIND_MANUAL")
  end
  if kind == "guildbank" then
    return Fundraiser:T("LEDGER_KIND_GUILDBANK")
  end
  return Fundraiser:T("LEDGER_KIND_MAIL")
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

-- Chat line with the addon prefix. Defined before the pages that use it: a local is only visible
-- to code written after it.
local function chat(text)
  if DEFAULT_CHAT_FRAME then
    DEFAULT_CHAT_FRAME:AddMessage(Fundraiser:T("CHAT_PREFIX") .. text)
  end
end

-- Ports for the use cases (store + roster + MOTD adapter).
function Ledger:Deps()
  local Store = Fundraiser.Adapters.Store
  local Roster = Fundraiser.Adapters.Roster
  return {
    getEvent = function()
      return Store:GetEvent()
    end,
    getContributions = function()
      return Store:GetContributions()
    end,
    getArchives = function()
      return Store:GetArchives()
    end,
    getPlayerName = function()
      return Roster:GetPlayerName()
    end,
    getPlayerRankIndex = function()
      return Roster:GetPlayerRankIndex()
    end,
    getDonorRankIndex = function(name)
      return Roster:RankIndexOfName(name)
    end,
    setContributions = function(list)
      Store:SetContributions(list)
    end,
    broadcastLedgerEntry = function(entry)
      Fundraiser.Adapters.ThinGuildSync:BroadcastLedgerEntry(entry)
    end,
    audit = function(action, detail)
      Fundraiser.Adapters.Audit.Log(action, detail)
    end,
    canEditMotd = function()
      return Roster:CanEditMotd()
    end,
    setMotd = function(text)
      return Roster:SetMotd(text)
    end,
  }
end

-- "Set MOTD" lives in the shell menu: needs ledger access, an active event and MOTD permission.
function Ledger:CanSetMotd()
  local Store = Fundraiser.Adapters.Store
  local Roster = Fundraiser.Adapters.Roster
  return self:CanView() and Store:GetEvent() ~= nil and Roster:CanEditMotd()
end

-- Menu entries depend on the data (event, permissions), so refresh them with the page.
function Ledger:UpdateMenu()
  local Window = Fundraiser.UI.Window
  if Window and Window.UpdateNav then
    Window:UpdateNav()
  end
end

-- Manual donations: officers only.
function Ledger:CanAddDonation()
  if not (Fundraiser.Config and Fundraiser.Config.LEDGER) then
    return false
  end
  local Store = Fundraiser.Adapters.Store
  local Roster = Fundraiser.Adapters.Roster
  local event = Store:GetEvent()
  return event ~= nil
    and Fundraiser.Domain.Roles.CanAddManualDonation(event, Roster:GetPlayerRankIndex(), Roster:GetPlayerName())
end

function Ledger:CanView()
  local UC = Fundraiser.Application.UseCases
  return UC.GetLedgerView(self:Deps()) ~= nil
end

-- Flat list the scroll frame renders: donation rows, then archived summaries.
local function buildItems(view)
  local items = {}
  for _, row in ipairs(view.active.rows) do
    items[#items + 1] = { type = "row", row = row }
  end
  if #view.archived > 0 then
    items[#items + 1] = { type = "header", text = Fundraiser:T("LEDGER_PREVIOUS_HEADER") }
    for _, a in ipairs(view.archived) do
      items[#items + 1] = { type = "archive", archive = a }
    end
  end
  return items
end

local function makeCell(parent, template, x, width, justify)
  local fs = parent:CreateFontString(nil, "ARTWORK", template)
  fs:SetPoint("LEFT", x + 2, 0)
  fs:SetWidth(width - 6)
  fs:SetJustifyH(justify or "LEFT")
  fs:SetWordWrap(false)
  return fs
end

-- Cell backdrop, bottom hairline and vertical column lines for one table row.
local function addGrid(frame, withBottom)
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
  if withBottom then
    local b = frame:CreateTexture(nil, "BORDER")
    b:SetColorTexture(GRID_COLOR[1], GRID_COLOR[2], GRID_COLOR[3], GRID_COLOR[4])
    b:SetHeight(1)
    b:SetPoint("BOTTOMLEFT", 0, 0)
    b:SetPoint("BOTTOMRIGHT", 0, 0)
  end
end

-- Builds the ledger panel inside the shell window (called once from Window:Ensure).
-- Same margins/padding as the Home page: cards at MARGIN, CARD_GAP between them, CARD_PAD inside.
function Ledger:Attach(shell)
  if self.frame then
    return self.frame
  end
  local Window = Fundraiser.UI.Window
  local f = CreateFrame("Frame", "FundraiserLedgerPanel", shell)
  f:SetPoint("TOPLEFT", shell, "TOPLEFT", Window.NAV_W, -Window.HEADER_H)
  f:SetPoint("BOTTOMRIGHT", 0, 0)
  f:Hide()

  -- Summary card: total (prominent), event + count, empty-state hint.
  local summary = Window.MakeCard(f, "FundraiserLedgerSummaryCard", CARD_W, SUMMARY_H)
  summary:SetPoint("TOPLEFT", MARGIN, -34)
  summary.title:SetText(Fundraiser:T("CARD_LEDGER"))

  f.total = summary:CreateFontString(nil, "ARTWORK", "GameFontHighlightLarge")
  f.total:SetPoint("TOPLEFT", CARD_PAD, -26)

  f.summary = summary:CreateFontString(nil, "ARTWORK", "GameFontNormal")
  f.summary:SetPoint("TOPLEFT", CARD_PAD, -50)

  f.hint = summary:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
  f.hint:SetPoint("TOPLEFT", CARD_PAD, -68)
  f.hint:SetWidth(CARD_W - 2 * CARD_PAD)
  f.hint:SetJustifyH("LEFT")

  -- Table card: column headers + scrolling rows.
  local card = Window.MakeCard(f, "FundraiserLedgerTableCard", CARD_W, TABLE_CARD_H)
  card:SetPoint("TOPLEFT", MARGIN, -(34 + SUMMARY_H + CARD_GAP))
  card.title:SetText(Fundraiser:T("CARD_DONATIONS"))

  local header = CreateFrame("Frame", nil, card)
  header:SetPoint("TOPLEFT", LIST_X, HEADER_Y)
  header:SetSize(TABLE_W, ROW_H)
  addGrid(header, true)
  header.bg:SetColorTexture(1, 0.82, 0, 0.18)
  local top = header:CreateTexture(nil, "BORDER")
  top:SetColorTexture(GRID_COLOR[1], GRID_COLOR[2], GRID_COLOR[3], GRID_COLOR[4])
  top:SetHeight(1)
  top:SetPoint("TOPLEFT", 0, 0)
  top:SetPoint("TOPRIGHT", 0, 0)
  makeCell(header, "GameFontNormalSmall", COL_TIME_X, COL_TIME_W):SetText(Fundraiser:T("LEDGER_COL_TIME"))
  makeCell(header, "GameFontNormalSmall", COL_NAME_X, COL_NAME_W):SetText(Fundraiser:T("LEDGER_COL_NAME"))
  makeCell(header, "GameFontNormalSmall", COL_DETAIL_X, COL_DETAIL_W):SetText(Fundraiser:T("LEDGER_COL_DETAIL"))
  local amountHead = header:CreateFontString(nil, "ARTWORK", "GameFontNormalSmall")
  amountHead:SetPoint("RIGHT", -4, 0)
  amountHead:SetWidth(COL_AMOUNT_W)
  amountHead:SetJustifyH("RIGHT")
  amountHead:SetText(Fundraiser:T("LEDGER_COL_AMOUNT"))
  f.header = header

  local scroll = CreateFrame("ScrollFrame", "FundraiserLedgerScroll", card, "FauxScrollFrameTemplate")
  scroll:SetPoint("TOPLEFT", LIST_X, LIST_TOP)
  scroll:SetPoint("BOTTOMRIGHT", -34, 12)
  scroll:SetScript("OnVerticalScroll", function(self, offset)
    FauxScrollFrame_OnVerticalScroll(self, offset, ROW_H, function()
      Ledger:UpdateRows()
    end)
  end)
  f.scroll = scroll

  f.rows = {}
  for i = 1, ROWS do
    local r = CreateFrame("Frame", nil, card)
    r:SetSize(TABLE_W, ROW_H)
    addGrid(r, true)
    r:SetPoint("TOPLEFT", LIST_X, LIST_TOP - (i - 1) * ROW_H)
    r.time = makeCell(r, "GameFontHighlightSmall", COL_TIME_X, COL_TIME_W)
    r.name = makeCell(r, "GameFontHighlightSmall", COL_NAME_X, COL_NAME_W)
    r.detail = makeCell(r, "GameFontHighlightSmall", COL_DETAIL_X, COL_DETAIL_W)
    r.amount = r:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    r.amount:SetPoint("RIGHT", -4, 0)
    r.amount:SetWidth(COL_AMOUNT_W)
    r.amount:SetJustifyH("RIGHT")
    -- Click selects the row (Edit / Delete act on the selection).
    r:EnableMouse(true)
    r:SetScript("OnMouseUp", function(self)
      Ledger:SelectItem(self.item)
    end)
    f.rows[i] = r
  end

  -- Top bar of the table card (officers), left to right: Delete, Edit, Add. Edit and Delete act on
  -- the selected row.
  local function actionButton(name, textKey, tipKey, kind, anchor, relPoint, dx)
    local b = Fundraiser.UI.Lib.Button(card, {
      name = name,
      text = Fundraiser:T(textKey),
      width = 70,
      height = 20,
      kind = kind,
    })
    b:SetPoint(anchor, card, relPoint, dx, -4)
    b:SetScript("OnEnter", function(self)
      showTooltip(self, tipKey .. "_TITLE", tipKey .. "_BODY")
    end)
    b:SetScript("OnLeave", hideTooltip)
    b:Hide()
    return b
  end
  f.addBtn = actionButton("FundraiserLedgerAddButton", "BTN_ADD_ROW", "TIP_ADD_ROW", "primary", "TOPRIGHT", "TOPRIGHT", -CARD_PAD)
  f.addBtn:SetScript("OnClick", function()
    Fundraiser.UI.Window:ShowDonation()
  end)
  if Fundraiser.Config.LEDGER_CRUD then
    f.deleteBtn = actionButton("FundraiserLedgerDeleteButton", "BTN_DELETE_ROW", "TIP_DELETE_ROW", "danger", "TOPRIGHT", "TOPRIGHT", -CARD_PAD - 152)
    f.deleteBtn:SetScript("OnClick", function()
      Ledger:ConfirmDeleteSelected()
    end)
    f.editBtn = actionButton("FundraiserLedgerEditButton", "BTN_EDIT_ROW", "TIP_EDIT_ROW", "default", "TOPRIGHT", "TOPRIGHT", -CARD_PAD - 76)
    f.editBtn:SetScript("OnClick", function()
      Ledger:EditSelected()
    end)
  end

  self.frame = f
  Fundraiser.Adapters.Store:OnContributionsChanged(function()
    Ledger:RefreshIfVisible()
  end)
  self:AttachDonation(shell)
  self:AttachAdvanced(shell)
  return f
end

-- "Add donation" page: donor, amount in gold/silver/copper, optional note. Reachable for officers.
function Ledger:AttachDonation(shell)
  local p = CreateFrame("Frame", "FundraiserDonationPanel", shell)
  p:SetPoint("TOPLEFT", shell, "TOPLEFT", Fundraiser.UI.Window.NAV_W, -Fundraiser.UI.Window.HEADER_H)
  p:SetPoint("BOTTOMRIGHT", 0, 0)
  p:Hide()

  local y = -34
  local title = p:CreateFontString(nil, "ARTWORK", "GameFontNormal")
  title:SetPoint("TOPLEFT", MARGIN, y)
  title:SetText(Fundraiser:T("SECTION_DONATION"))
  local line = p:CreateTexture(nil, "ARTWORK")
  line:SetColorTexture(1, 1, 1, 0.15)
  line:SetSize(PANEL_W - 2 * MARGIN, 1)
  line:SetPoint("TOPLEFT", MARGIN, y - 18)
  y = y - 28

  local help = p:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
  help:SetPoint("TOPLEFT", MARGIN, y)
  help:SetWidth(PANEL_W - 2 * MARGIN)
  help:SetJustifyH("LEFT")
  help:SetWordWrap(true)
  help:SetText(Fundraiser:T("DONATION_HELP"))
  y = y - 44

  local function field(labelKey, name, width)
    local fs = p:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
    fs:SetPoint("TOPLEFT", MARGIN, y - 3)
    fs:SetWidth(190)
    fs:SetJustifyH("LEFT")
    fs:SetText(Fundraiser:T(labelKey))
    local eb = CreateFrame("EditBox", name, p, "InputBoxTemplate")
    eb:SetSize(width, 20)
    eb:SetPoint("TOPLEFT", 214, y)
    eb:SetAutoFocus(false)
    y = y - 30
    return eb
  end

  p.donor = field("LABEL_DONOR", "FundraiserDonationDonor", 240)
  -- Amount: gold / silver / copper boxes on one row.
  local amountLabel = p:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
  amountLabel:SetPoint("TOPLEFT", MARGIN, y - 3)
  amountLabel:SetWidth(190)
  amountLabel:SetJustifyH("LEFT")
  amountLabel:SetText(Fundraiser:T("LABEL_DONATION_AMOUNT"))
  local prev
  local function unitBox(name, width, unitKey)
    local eb = CreateFrame("EditBox", name, p, "InputBoxTemplate")
    eb:SetSize(width, 20)
    if prev then
      eb:SetPoint("LEFT", prev, "RIGHT", 22, 0)
    else
      eb:SetPoint("TOPLEFT", 214, y)
    end
    eb:SetAutoFocus(false)
    eb:SetNumeric(true)
    eb:SetMaxLetters(7)
    local unit = p:CreateFontString(nil, "ARTWORK", "GameFontNormal")
    unit:SetPoint("LEFT", eb, "RIGHT", 6, 0)
    unit:SetText(Fundraiser:T(unitKey))
    prev = eb
    return eb
  end
  p.gold = unitBox("FundraiserDonationGold", 70, "UNIT_GOLD")
  p.silver = unitBox("FundraiserDonationSilver", 40, "UNIT_SILVER")
  p.copper = unitBox("FundraiserDonationCopper", 40, "UNIT_COPPER")
  p.silver:SetMaxLetters(2)
  p.copper:SetMaxLetters(2)
  y = y - 30
  p.note = field("LABEL_DONATION_NOTE", "FundraiserDonationNote", 240)

  local add = Fundraiser.UI.Lib.Button(p, {
    name = "FundraiserDonationAddButton",
    text = Fundraiser:T("BTN_ADD_DONATION"),
    width = 140,
    height = 24,
    kind = "primary",
  })
  add:SetPoint("TOPLEFT", MARGIN, y - 4)
  p.addBtn = add
  add:SetScript("OnClick", function()
    Ledger:SubmitDonation()
  end)

  local cancel = Fundraiser.UI.Lib.Button(p, {
    name = "FundraiserDonationCancelButton",
    text = Fundraiser:T("BTN_CANCEL"),
    width = 100,
    height = 24,
  })
  cancel:SetPoint("LEFT", add, "RIGHT", 8, 0)
  cancel:SetScript("OnClick", function()
    Fundraiser.UI.Window:ShowLedger()
  end)

  self.donationFrame = p
end

-- "Advanced" page (officers): guild money log import and duplicate removal, moved off the add form.
function Ledger:AttachAdvanced(shell)
  local p = CreateFrame("Frame", "FundraiserAdvancedPanel", shell)
  p:SetPoint("TOPLEFT", shell, "TOPLEFT", Fundraiser.UI.Window.NAV_W, -Fundraiser.UI.Window.HEADER_H)
  p:SetPoint("BOTTOMRIGHT", 0, 0)
  p:Hide()

  local title = p:CreateFontString(nil, "ARTWORK", "GameFontNormal")
  title:SetPoint("TOPLEFT", MARGIN, -34)
  title:SetText(Fundraiser:T("SECTION_ADVANCED"))
  local line = p:CreateTexture(nil, "ARTWORK")
  line:SetColorTexture(1, 1, 1, 0.15)
  line:SetSize(PANEL_W - 2 * MARGIN, 1)
  line:SetPoint("TOPLEFT", MARGIN, -52)

  local add = CreateFrame("Frame", nil, p)
  add:SetSize(1, 1)
  add:SetPoint("TOPLEFT", MARGIN, -62)

  -- Officers: import the guild money log (needs the guild bank open).
  local importHelp = p:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
  importHelp:SetPoint("TOPLEFT", add, "BOTTOMLEFT", 0, -4)
  importHelp:SetWidth(PANEL_W - 2 * MARGIN)
  importHelp:SetJustifyH("LEFT")
  importHelp:SetWordWrap(true)
  importHelp:SetText(Fundraiser:T("DONATION_IMPORT_HELP"))
  local import = Fundraiser.UI.Lib.Button(p, {
    name = "FundraiserDonationImportButton",
    text = Fundraiser:T("BTN_IMPORT_BANK_LOG"),
    width = 160,
    height = 24,
  })
  import:SetPoint("TOPLEFT", importHelp, "BOTTOMLEFT", 0, -8)
  import:SetScript("OnClick", function()
    local GuildBank = Fundraiser.Adapters.GuildBank
    if GuildBank and GuildBank.RequestImport then
      GuildBank:RequestImport()
    end
  end)

  local lastAnchor = import

  -- Officers: remove duplicate guild bank rows left by earlier imports.
  if Fundraiser.Config.CLEANUP_ENABLED then
    local cleanupHelp = p:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    cleanupHelp:SetPoint("TOPLEFT", import, "BOTTOMLEFT", 0, -20)
    cleanupHelp:SetWidth(PANEL_W - 2 * MARGIN)
    cleanupHelp:SetJustifyH("LEFT")
    cleanupHelp:SetWordWrap(true)
    cleanupHelp:SetText(Fundraiser:T("DONATION_CLEANUP_HELP"))
    local cleanup = Fundraiser.UI.Lib.Button(p, {
      name = "FundraiserDonationCleanupButton",
      text = Fundraiser:T("BTN_CLEANUP_BANK"),
      width = 160,
      height = 24,
    })
    cleanup:SetPoint("TOPLEFT", cleanupHelp, "BOTTOMLEFT", 0, -8)
    cleanup:SetScript("OnClick", function()
      local GuildBank = Fundraiser.Adapters.GuildBank
      if GuildBank and GuildBank.RequestCleanup then
        GuildBank:RequestCleanup()
      end
    end)
    lastAnchor = cleanup
  end

  -- Reconcile (read-only): ledger vs money log vs bank balance.
  local recHelp = p:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
  recHelp:SetPoint("TOPLEFT", lastAnchor, "BOTTOMLEFT", 0, -20)
  recHelp:SetWidth(PANEL_W - 2 * MARGIN)
  recHelp:SetJustifyH("LEFT")
  recHelp:SetWordWrap(true)
  recHelp:SetText(Fundraiser:T("RECONCILE_HELP"))
  local rec = Fundraiser.UI.Lib.Button(p, {
    name = "FundraiserAdvancedReconcileButton",
    text = Fundraiser:T("BTN_RECONCILE"),
    width = 160,
    height = 24,
  })
  rec:SetPoint("TOPLEFT", recHelp, "BOTTOMLEFT", 0, -8)
  rec:SetScript("OnClick", function()
    Ledger:RunReconcile()
  end)
  p.reconcileText = p:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
  p.reconcileText:SetPoint("TOPLEFT", rec, "BOTTOMLEFT", 0, -10)
  p.reconcileText:SetWidth(PANEL_W - 2 * MARGIN)
  p.reconcileText:SetJustifyH("LEFT")
  p.reconcileText:SetWordWrap(true)
  self.advancedFrame = p
end

-- Fill the Reconcile text from a Domain/Reconcile report.
function Ledger:RunReconcile()
  local p = self.advancedFrame
  local GuildBank = Fundraiser.Adapters.GuildBank
  if not (p and GuildBank and GuildBank.RequestReconcile) then
    return
  end
  GuildBank:RequestReconcile(function(r, err)
    if not r then
      local keys = { no_bank = "CHAT_BANK_IMPORT_NEED_BANK", no_event = "STATUS_NO_EVENT", no_api = "CHAT_BANK_IMPORT_NO_API" }
      p.reconcileText:SetText(Fundraiser:T(keys[err] or "CHAT_BANK_IMPORT_NO_API"))
      return
    end
    local F = Fundraiser.Domain.Reconcile.Format
    local oldest = r.oldestAt and date("%y-%m-%d %H:%M", r.oldestAt) or "-"
    local lines = {
      r.bankCopper ~= nil and Fundraiser:T("RECONCILE_BANK_FMT", F(r.bankCopper)) or Fundraiser:T("RECONCILE_BANK_UNKNOWN"),
      Fundraiser:T("RECONCILE_LOG_FMT", r.lineCount, oldest, r.depositCount, F(r.depositCopper), r.otherCount, F(r.otherCopper)),
      Fundraiser:T("RECONCILE_LEDGER_FMT", r.rowCount, F(r.totalCopper), F(r.guildbankCopper), F(r.manualCopper)),
      Fundraiser:T("RECONCILE_OLDER_FMT", F(r.olderCopper)),
      Fundraiser:T("RECONCILE_WINDOW_FMT", F(r.windowCopper), F(r.depositCopper), F(r.windowDiffCopper)),
      Fundraiser:T("RECONCILE_EXPECTED_FMT", F(r.expectedBankCopper)),
    }
    if r.bankCopper ~= nil then
      lines[#lines + 1] = Fundraiser:T("RECONCILE_RESULT_FMT", F(r.bankVsExpectedCopper), F(r.bankVsLedgerCopper))
    end
    p.reconcileText:SetText(table.concat(lines, "\n"))
    -- Which rows disagree goes to chat (it can be long): ledger rows the log does not show, and log
    -- deposits the ledger does not have.
    local function listing(headerKey, items, total, kindOf)
      if #items == 0 then
        return
      end
      chat(Fundraiser:T(headerKey, #items, F(total)))
      for i = 1, math.min(#items, 15) do
        local it = items[i]
        chat(Fundraiser:T("RECONCILE_ROW_FMT", date("%y-%m-%d %H:%M", it.at or 0), kindOf(it), it.name or "?", F(it.copper)))
      end
      if #items > 15 then
        chat(Fundraiser:T("RECONCILE_MORE_FMT", #items - 15))
      end
    end
    listing("RECONCILE_UNMATCHED_ROWS_FMT", r.unmatchedRows, r.unmatchedRowCopper, function(it)
      return kindLabel(it.kind)
    end)
    listing("RECONCILE_UNMATCHED_DEPOSITS_FMT", r.unmatchedDeposits, r.unmatchedDepositCopper, function()
      return ""
    end)
  end)
end

function Ledger:ResetDonationForm()
  local p = self.donationFrame
  if not p then
    return
  end
  p.donor:SetText("")
  p.gold:SetText("")
  p.silver:SetText("")
  p.copper:SetText("")
  p.note:SetText("")
  self.editingId = nil
  p.addBtn:SetText(Fundraiser:T("BTN_ADD_DONATION"))
end

-- Fill the donation form with an existing row; Save then edits that row instead of adding one.
function Ledger:LoadEditForm(row)
  local p = self.donationFrame
  if not p then
    return
  end
  local copper = math.floor(tonumber(row.copper) or 0)
  p.donor:SetText(row.name or "")
  p.gold:SetText(tostring(math.floor(copper / 10000)))
  p.silver:SetText(tostring(math.floor(copper / 100) % 100))
  p.copper:SetText(tostring(copper % 100))
  p.note:SetText(row.detail or "")
  self.editingId = row.id
  p.addBtn:SetText(Fundraiser:T("BTN_SAVE_EDIT"))
end

function Ledger:SubmitDonation()
  local p = self.donationFrame
  local UC = Fundraiser.Application.UseCases
  local copper = (tonumber(p.gold:GetText()) or 0) * 10000
    + (tonumber(p.silver:GetText()) or 0) * 100
    + (tonumber(p.copper:GetText()) or 0)
  local donor = p.donor:GetText()
  local actor = self:actor()
  if self.editingId then
    local edited, editErr = UC.EditLedgerEntry(self:Deps(), actor, self.editingId, {
      name = donor,
      copper = copper,
      detail = p.note:GetText(),
    })
    if not edited then
      local editKeys = { bad_copper = "CHAT_DONATION_BAD_AMOUNT", bad_name = "CHAT_DONATION_BAD_NAME", not_editable = "CHAT_ROW_NOT_EDITABLE" }
      chat(Fundraiser:T(editKeys[editErr] or "CHAT_ROW_FAILED"))
      return
    end
    chat(Fundraiser:T("CHAT_ROW_EDITED", edited.name, money(edited.copper, 12)))
    self.editingId = nil
    Fundraiser.UI.Window:ShowLedger()
    return
  end
  local entry, err = UC.AddManualDonation(self:Deps(), { name = donor, copper = copper, detail = p.note:GetText() }, actor)
  if not entry then
    local keys = {
      not_allowed = "CHAT_DONATION_NOT_ALLOWED",
      bad_name = "CHAT_DONATION_BAD_NAME",
      bad_copper = "CHAT_DONATION_BAD_AMOUNT",
      no_event = "STATUS_NO_EVENT",
    }
    chat(Fundraiser:T(keys[err] or "CHAT_DONATION_FAILED"))
    return
  end
  chat(Fundraiser:T("CHAT_DONATION_ADDED", entry.name, money(entry.copper, 12)))
  Fundraiser.UI.Window:ShowLedger()
end

-- The panel exists once the shell window has been built.
function Ledger:Ensure()
  if not self.frame then
    Fundraiser.UI.Window:Ensure()
  end
  return self.frame
end

local function setColor(row, color)
  row.time:SetTextColor(color[1], color[2], color[3])
  row.name:SetTextColor(color[1], color[2], color[3])
  row.detail:SetTextColor(color[1], color[2], color[3])
end

-- FauxScrollFrame_Update hides the bar when everything fits; keep it as a disabled rail instead.
local function keepScrollBarVisible(scroll, scrollable)
  local name = scroll:GetName()
  local bar = name and _G[name .. "ScrollBar"]
  if not bar then
    return
  end
  bar:Show()
  local up = _G[name .. "ScrollBarScrollUpButton"]
  local down = _G[name .. "ScrollBarScrollDownButton"]
  if up and down then
    if scrollable then
      up:Enable()
      down:Enable()
    else
      up:Disable()
      down:Disable()
    end
  end
  local thumb = bar.GetThumbTexture and bar:GetThumbTexture()
  if thumb then
    if scrollable then
      thumb:Show()
    else
      thumb:Hide()
    end
  end
end

function Ledger:UpdateRows()
  local f = self:Ensure()
  local items = self.items or {}
  FauxScrollFrame_Update(f.scroll, #items, ROWS, ROW_H)
  keepScrollBarVisible(f.scroll, #items > ROWS)
  local offset = FauxScrollFrame_GetOffset(f.scroll)
  for i = 1, ROWS do
    local row = f.rows[i]
    local item = items[offset + i]
    row.item = item
    if not item then
      row:Hide()
    else
      row:Show()
      if item.type == "row" then
        -- Zebra stripes follow the item index so they stay put while scrolling.
        if self.selectedId and item.row.id == self.selectedId then
          row.bg:SetColorTexture(1, 0.82, 0, 0.30)
        else
          row.bg:SetColorTexture(1, 1, 1, (offset + i) % 2 == 0 and 0.07 or 0.02)
        end
        local r = item.row
        setColor(row, { 1, 1, 1 })
        row.time:SetText(formatDate(r.at) .. " " .. kindLabel(r.kind))
        row.name:SetText(r.name or "?")
        row.detail:SetText(r.detail or "")
        row.amount:SetText(money(r.copper, 12))
      elseif item.type == "header" then
        row.bg:SetColorTexture(1, 0.82, 0, 0.18)
        setColor(row, COLOR_HEADER)
        row.time:SetText(item.text)
        row.name:SetText("")
        row.detail:SetText("")
        row.amount:SetText("")
      else
        local a = item.archive
        row.bg:SetColorTexture(0.75, 0.75, 0.55, 0.10)
        setColor(row, COLOR_ARCHIVE)
        row.time:SetText(formatDate(a.archivedAt))
        row.name:SetText(Fundraiser:T("LEDGER_PREVIOUS_FMT", a.name ~= "" and a.name or "?"))
        row.detail:SetText(Fundraiser:T("LEDGER_COUNT_FMT", a.count))
        row.amount:SetText(money(a.total, 12))
      end
    end
  end
end

-- Edit / Delete need LEDGER_CRUD, an officer and a selected row that still exists.
function Ledger:CanChangeRows()
  return Fundraiser.Config.LEDGER_CRUD == true and self:CanAddDonation()
end

function Ledger:UpdateRowActions()
  local f = self.frame
  if not f then
    return
  end
  local function setShown(btn, shown)
    if btn then
      if shown then
        btn:Show()
      else
        btn:Hide()
      end
    end
  end
  setShown(f.addBtn, self:CanAddDonation())
  local selected = self:CanChangeRows() and self:SelectedRow() or nil
  -- Only manual rows can be edited; any row can be deleted.
  setShown(f.editBtn, selected ~= nil and selected.kind == "manual")
  setShown(f.deleteBtn, selected ~= nil)
end

-- The selected row, looked up again in the current items so a stale id selects nothing.
function Ledger:SelectedRow()
  if not self.selectedId then
    return nil
  end
  for _, item in ipairs(self.items or {}) do
    if item.type == "row" and item.row.id == self.selectedId then
      return item.row
    end
  end
  return nil
end

function Ledger:SelectItem(item)
  if not (item and item.type == "row" and self:CanChangeRows()) then
    return
  end
  -- Clicking the selected row again clears the selection.
  self.selectedId = (self.selectedId ~= item.row.id) and item.row.id or nil
  self:UpdateRows()
  self:UpdateRowActions()
end

function Ledger:actor()
  local Roster = Fundraiser.Adapters.Roster
  return {
    name = Roster:GetPlayerName(),
    rankIndex = Roster:GetPlayerRankIndex(),
    now = (GetServerTime and GetServerTime()) or time(),
  }
end

function Ledger:EditSelected()
  local row = self:SelectedRow()
  if row and row.kind == "manual" and self:CanChangeRows() then
    Fundraiser.UI.Window:ShowDonation(row)
  end
end

function Ledger:ConfirmDeleteSelected()
  local row = self:SelectedRow()
  if not (row and self:CanChangeRows()) then
    return
  end
  local UC = Fundraiser.Application.UseCases
  local id, name = row.id, row.name or "?"
  local function accept()
    local removed = UC.DeleteLedgerEntry(Ledger:Deps(), Ledger:actor(), id)
    if removed then
      Ledger.selectedId = nil
      chat(Fundraiser:T("CHAT_ROW_DELETED", name))
    else
      chat(Fundraiser:T("CHAT_ROW_FAILED"))
    end
    Ledger:Refresh()
  end
  if StaticPopupDialogs and StaticPopup_Show then
    StaticPopupDialogs["FUNDRAISER_DELETE_ROW"] = {
      text = "%s",
      button1 = YES or ACCEPT or "Yes",
      button2 = NO or CANCEL or "No",
      OnAccept = accept,
      timeout = 0,
      whileDead = 1,
      hideOnEscape = 1,
      preferredIndex = 3,
    }
    StaticPopup_Show("FUNDRAISER_DELETE_ROW", Fundraiser:T("CONFIRM_DELETE_ROW", name, money(row.copper, 12)))
    return
  end
  accept()
end

function Ledger:ShowEmpty(text)
  local f = self:Ensure()
  self.items = {}
  f.total:SetText("")
  f.summary:SetText(text)
  f.hint:SetText("")
  self:UpdateRows()
  self:UpdateRowActions()
  self:UpdateMenu()
end

function Ledger:Refresh()
  local f = self:Ensure()
  local UC = Fundraiser.Application.UseCases
  local Roster = Fundraiser.Adapters.Roster
  if Roster and Roster.Request then
    Roster:Request()
  end
  local view = UC.GetLedgerView(self:Deps())
  if not view then
    self:ShowEmpty(Fundraiser:T("LEDGER_OFFICER_ONLY"))
    return
  end

  self.items = buildItems(view)
  if view.hasEvent then
    f.total:SetText(Fundraiser:T("LEDGER_TOTAL_FMT", money(view.active.total, 16)))
    f.summary:SetText((view.event.name or "") .. " - " .. Fundraiser:T("LEDGER_COUNT_FMT", view.active.count))
    f.hint:SetText(view.active.count == 0 and Fundraiser:T("LEDGER_EMPTY") .. " " .. Fundraiser:T("LEDGER_DEDICATED_HINT") or "")
  else
    f.total:SetText("")
    f.summary:SetText(#view.archived == 0 and Fundraiser:T("LEDGER_NO_EVENT") or "")
    f.hint:SetText("")
  end

  self:UpdateRows()
  self:UpdateRowActions()
  self:UpdateMenu()
end

-- Called whenever ledger rows change. Redraws the page only while it is on screen, and folds a
-- burst of changes (many donations at once) into one refresh on the next frame.
function Ledger:RefreshIfVisible()
  if not (Fundraiser.Config and Fundraiser.Config.LEDGER_AUTO_REFRESH) then
    return
  end
  if self.pendingRefresh or not self.frame or not self.frame:IsVisible() then
    return
  end
  self.pendingRefresh = true
  local function run()
    self.pendingRefresh = nil
    if self.frame and self.frame:IsVisible() then
      self:Refresh()
    end
  end
  if C_Timer and C_Timer.After then
    C_Timer.After(0, run)
  else
    run()
  end
end

function Ledger:ConfirmSetMotd()
  local UC = Fundraiser.Application.UseCases
  local text = UC.PrepareMotd(self:Deps())
  if not text then
    DEFAULT_CHAT_FRAME:AddMessage(Fundraiser:T("CHAT_PREFIX") .. Fundraiser:T("CHAT_MOTD_FAILED"))
    return
  end
  local function accept()
    local set = UC.SetMotd(Ledger:Deps())
    if set then
      Fundraiser.Adapters.Audit.Log("MOTD", tostring(set))
      DEFAULT_CHAT_FRAME:AddMessage(Fundraiser:T("CHAT_PREFIX") .. Fundraiser:T("CHAT_MOTD_SET", set))
    else
      DEFAULT_CHAT_FRAME:AddMessage(Fundraiser:T("CHAT_PREFIX") .. Fundraiser:T("CHAT_MOTD_FAILED"))
    end
  end
  if StaticPopupDialogs and StaticPopup_Show then
    StaticPopupDialogs["FUNDRAISER_SET_MOTD"] = {
      text = Fundraiser:T("MOTD_CONFIRM_FMT"),
      button1 = YES or ACCEPT or "Yes",
      button2 = NO or CANCEL or "No",
      OnAccept = accept,
      timeout = 0,
      whileDead = 1,
      hideOnEscape = 1,
      preferredIndex = 3,
    }
    StaticPopup_Show("FUNDRAISER_SET_MOTD", text)
    return
  end
  accept()
end

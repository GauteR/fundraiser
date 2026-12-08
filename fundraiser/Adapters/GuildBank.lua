-- Record the player's own guild bank gold deposits in the ledger (Config.GUILDBANK).
-- Thin adapter: the Forever guild bank API is unverified, so every client call is guarded and the
-- recording logic lives in UseCases.RecordBankDonation.
Fundraiser = Fundraiser or {}
Fundraiser.Adapters = Fundraiser.Adapters or {}

local GuildBank = {}
Fundraiser.Adapters.GuildBank = GuildBank

local function now()
  return (GetServerTime and GetServerTime()) or (time and time()) or 0
end

-- Hooked deposit amount (copper) to a whole positive number, or nil. Secret values (tainted
-- execution) cannot be read and are skipped.
function GuildBank.ParseAmount(amount)
  if issecretvalue and issecretvalue(amount) then
    return nil
  end
  local n = tonumber(amount)
  if not n then
    return nil
  end
  n = math.floor(n)
  if n <= 0 then
    return nil
  end
  return n
end

local function bankFrameShown()
  return GuildBankFrame ~= nil and GuildBankFrame.IsShown ~= nil and GuildBankFrame:IsShown() == true
end

-- Called after the client was asked to deposit `amount` copper.
function GuildBank:OnDeposit(amount)
  local cfg = Fundraiser.Config or {}
  if not Fundraiser:IsEnabled() or not cfg.LEDGER or not cfg.GUILDBANK then
    return
  end
  -- Only deposits made at the bank window count (the hooked call could come from elsewhere).
  if not bankFrameShown() then
    return
  end
  local copper = GuildBank.ParseAmount(amount)
  if not copper then
    return
  end
  local Sync = Fundraiser.Adapters.ThinGuildSync
  local Roster = Fundraiser.Adapters.Roster
  if not (Sync and Sync.StoreDeps and Roster) then
    return
  end
  local row, changed = Fundraiser.Application.UseCases.RecordBankDonation(
    Sync:StoreDeps(),
    { copper = copper, at = now() },
    { name = Roster:GetPlayerName() }
  )
  if row and changed and DEFAULT_CHAT_FRAME then
    DEFAULT_CHAT_FRAME:AddMessage(
      Fundraiser:T("CHAT_PREFIX") .. Fundraiser:T("CHAT_BANK_LOGGED", Fundraiser.FormatCopper(copper))
    )
  end
end

local function chat(key, ...)
  if DEFAULT_CHAT_FRAME then
    DEFAULT_CHAT_FRAME:AddMessage(Fundraiser:T("CHAT_PREFIX") .. Fundraiser:T(key, ...))
  end
end

-- The money log as lines for Domain/GuildBankLog (what the client has loaded right now), or nil
-- when the client has no such API. Unverified on Forever: GetGuildBankMoneyTransaction returns
-- type, name, amount, years, months, days, hours.
function GuildBank:ReadMoneyLog()
  if type(_G.GetNumGuildBankMoneyTransactions) ~= "function" or type(_G.GetGuildBankMoneyTransaction) ~= "function" then
    return nil
  end
  local lines = {}
  for i = 1, _G.GetNumGuildBankMoneyTransactions() or 0 do
    local kind, name, amount, years, months, days, hours = _G.GetGuildBankMoneyTransaction(i)
    if not (issecretvalue and (issecretvalue(kind) or issecretvalue(name) or issecretvalue(amount))) then
      lines[#lines + 1] = { type = kind, name = name, copper = amount, years = years, months = months, days = days, hours = hours }
    end
  end
  return lines
end

local function runImport()
  local lines = GuildBank:ReadMoneyLog()
  if not lines then
    chat("CHAT_BANK_IMPORT_NO_API")
    return
  end
  local Sync = Fundraiser.Adapters.ThinGuildSync
  local Roster = Fundraiser.Adapters.Roster
  local result, err = Fundraiser.Application.UseCases.ImportBankLog(
    Sync:StoreDeps(),
    lines,
    { name = Roster:GetPlayerName(), rankIndex = Roster:GetPlayerRankIndex() },
    now()
  )
  if not result then
    chat(err == "not_allowed" and "CHAT_DONATION_NOT_ALLOWED" or "STATUS_NO_EVENT")
    return
  end
  Fundraiser.Adapters.Audit.Log(
    "BANK_IMPORT",
    string.format("added=%d known=%d skipped=%d", result.added, result.known, result.skipped)
  )
  chat("CHAT_BANK_IMPORT_DONE_FMT", result.added, result.known, result.skipped)
end

-- Ask the client for the money log and call fn(lines) once it has arrived (fn(nil) when the client
-- has no such API). Needs the guild bank open. Callers queue up instead of replacing each other,
-- an update with an empty log (another tab's log can arrive first) is waited out for a moment, and
-- closing the bank drops what is still waiting.
local pendingLog = {}

local function flushPendingLog(force)
  local lines = GuildBank:ReadMoneyLog()
  if lines and #lines == 0 and not force then
    return false
  end
  local queue = pendingLog
  pendingLog = {}
  for _, fn in ipairs(queue) do
    fn(lines)
  end
  return true
end

local function withMoneyLog(fn)
  if type(_G.QueryGuildBankLog) ~= "function" then
    fn(GuildBank:ReadMoneyLog())
    return
  end
  if not GuildBank.logFrame then
    local frame = CreateFrame("Frame", "FundraiserGuildBankLogFrame")
    frame:RegisterEvent("GUILDBANKLOG_UPDATE")
    frame:RegisterEvent("GUILDBANKFRAME_CLOSED")
    frame:SetScript("OnEvent", function(_, event)
      if event == "GUILDBANKFRAME_CLOSED" then
        pendingLog = {}
      elseif #pendingLog > 0 then
        flushPendingLog(false)
      end
    end)
    GuildBank.logFrame = frame
  end
  pendingLog[#pendingLog + 1] = fn
  if #pendingLog == 1 then
    -- The money log is the tab after the last item tab.
    _G.QueryGuildBankLog((_G.MAX_GUILDBANK_TABS or 6) + 1)
    -- A genuinely empty log never gets a non-empty update: answer anyway after a moment.
    if _G.C_Timer and _G.C_Timer.After then
      _G.C_Timer.After(3, function()
        if #pendingLog > 0 then
          flushPendingLog(true)
        end
      end)
    end
  end
end

-- Read-only report (officers): ledger vs money log vs bank balance, needs the guild bank open.
-- fn(report) on success, fn(nil, err) with err "no_bank", "no_event" or "no_api".
function GuildBank:RequestReconcile(fn)
  local Store = Fundraiser.Adapters.Store
  local event = Store:GetEvent()
  if not event then
    fn(nil, "no_event")
    return
  end
  if not bankFrameShown() then
    fn(nil, "no_bank")
    return
  end
  withMoneyLog(function(lines)
    if not lines then
      fn(nil, "no_api")
      return
    end
    local balance
    if type(_G.GetGuildBankMoney) == "function" then
      local v = _G.GetGuildBankMoney()
      if not (issecretvalue and issecretvalue(v)) then
        balance = tonumber(v)
      end
    end
    fn(Fundraiser.Domain.Reconcile.Build(lines, now(), Store:GetContributions(), event.id, balance))
  end)
end

-- Officer action: ask the client for the money log and import it once it has arrived.
function GuildBank:RequestImport()
  if not bankFrameShown() then
    chat("CHAT_BANK_IMPORT_NEED_BANK")
    return
  end
  withMoneyLog(function()
    runImport()
  end)
end

-- Officer action: remove duplicate guild bank rows. With the guild bank open the money log is the
-- truth for its own window; without it only near-identical rows are collapsed. Asks to confirm.
function GuildBank:RequestCleanup()
  local function run(lines)
    local Sync = Fundraiser.Adapters.ThinGuildSync
    local Roster = Fundraiser.Adapters.Roster
    local UC = Fundraiser.Application.UseCases
    local actor = { name = Roster:GetPlayerName(), rankIndex = Roster:GetPlayerRankIndex() }
    local opts = { lines = lines, now = now(), dryRun = true }
    local plan, err = UC.CleanupGuildBankDuplicates(Sync:StoreDeps(), actor, opts)
    if not plan then
      chat(err == "not_allowed" and "CHAT_DONATION_NOT_ALLOWED" or "STATUS_NO_EVENT")
      return
    end
    if plan.removed == 0 then
      chat("CHAT_CLEANUP_NONE")
      return
    end
    local function apply()
      opts.dryRun = false
      opts.now = now()
      local done = UC.CleanupGuildBankDuplicates(Sync:StoreDeps(), actor, opts)
      Fundraiser.Adapters.Audit.Log("BANK_CLEANUP", string.format("removed=%d", done and done.removed or 0))
      chat("CHAT_CLEANUP_DONE_FMT", done and done.removed or 0)
    end
    if StaticPopupDialogs and StaticPopup_Show then
      StaticPopupDialogs["FUNDRAISER_CLEANUP_BANK"] = {
        text = Fundraiser:T("CLEANUP_CONFIRM_FMT", plan.removed),
        button1 = YES or ACCEPT or "Yes",
        button2 = NO or CANCEL or "No",
        OnAccept = apply,
        timeout = 0,
        whileDead = 1,
        hideOnEscape = 1,
        preferredIndex = 3,
      }
      StaticPopup_Show("FUNDRAISER_CLEANUP_BANK")
      return
    end
    apply()
  end
  if bankFrameShown() then
    withMoneyLog(run)
  else
    run(nil)
  end
end

function GuildBank:Initialize()
  if self.initialized then
    return
  end
  local cfg = Fundraiser.Config or {}
  if not Fundraiser:IsEnabled() or not cfg.LEDGER or not cfg.GUILDBANK then
    return
  end
  if not hooksecurefunc then
    return
  end
  -- Unverified on Forever: the classic global, then the namespaced API if the client has one.
  if type(_G.DepositGuildBankMoney) == "function" then
    hooksecurefunc("DepositGuildBankMoney", function(amount)
      GuildBank:OnDeposit(amount)
    end)
    self.initialized = true
  elseif C_GuildBank and type(C_GuildBank.DepositMoney) == "function" then
    hooksecurefunc(C_GuildBank, "DepositMoney", function(amount)
      GuildBank:OnDeposit(amount)
    end)
    self.initialized = true
  end
end

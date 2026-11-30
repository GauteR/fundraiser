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
  chat("CHAT_BANK_IMPORT_DONE_FMT", result.added, result.known, result.skipped)
end

-- Officer action: ask the client for the money log and import it once it has arrived.
function GuildBank:RequestImport()
  if not bankFrameShown() then
    chat("CHAT_BANK_IMPORT_NEED_BANK")
    return
  end
  if type(_G.QueryGuildBankLog) ~= "function" then
    runImport()
    return
  end
  if not self.logFrame then
    local frame = CreateFrame("Frame", "FundraiserGuildBankLogFrame")
    frame:RegisterEvent("GUILDBANKLOG_UPDATE")
    frame:SetScript("OnEvent", function()
      if GuildBank.importPending then
        GuildBank.importPending = false
        runImport()
      end
    end)
    self.logFrame = frame
  end
  self.importPending = true
  -- The money log is the tab after the last item tab.
  _G.QueryGuildBankLog((_G.MAX_GUILDBANK_TABS or 6) + 1)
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

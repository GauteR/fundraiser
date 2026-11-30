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

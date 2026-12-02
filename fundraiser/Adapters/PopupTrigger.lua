-- Decide when the donation popup shows: once after login and when the guild bank opens.
-- The popup itself is UI/Reminder.lua; whether it is due is UseCases.ShouldShowReminder
-- (fixed base interval, "Only backup", and the donor's share of the goal).
Fundraiser = Fundraiser or {}
Fundraiser.Adapters = Fundraiser.Adapters or {}

local PopupTrigger = {}
Fundraiser.Adapters.PopupTrigger = PopupTrigger

-- Seconds to wait after entering the world so the guild roster and the event have loaded.
local LOGIN_DELAY = 5

local function now()
  return (GetServerTime and GetServerTime()) or (time and time()) or 0
end

local function reminderDeps()
  local Store = Fundraiser.Adapters.Store
  local Roster = Fundraiser.Adapters.Roster
  return {
    getEvent = function()
      return Store:GetEvent()
    end,
    getReminderState = function()
      return Store:GetReminderState()
    end,
    setReminderState = function(state)
      Store:SetReminderState(state)
    end,
    getPlayerName = function()
      return Roster:GetPlayerName()
    end,
    getContributions = function()
      return Store:GetContributions()
    end,
    isBackupOnly = function()
      return Fundraiser.Domain.Settings.IsBackupOnly(Fundraiser.Config)
    end,
  }
end

-- Show the popup when it is due. Returns true when it was shown.
function PopupTrigger:TryShow()
  local UC = Fundraiser.Application.UseCases
  local deps = reminderDeps()
  local t = now()
  local should, event = UC.ShouldShowReminder(deps, t)
  if not should or not event then
    return false
  end
  local UI = Fundraiser.UI and Fundraiser.UI.Reminder
  if not (UI and UI.ShowForEvent) then
    return false
  end
  local Reminder = Fundraiser.Domain.Reminder
  local donated = Reminder.DonorTotal(deps.getContributions(), deps.getPlayerName(), event.id)
  local raised = Fundraiser.Domain.Ledger.TotalCopper(Fundraiser.Domain.Ledger.FilterByEvent(deps.getContributions(), event.id))
  UI:ShowForEvent(event, { donatedCopper = donated, raisedCopper = raised })
  -- The next popup is due one effective interval from now.
  UC.DismissReminder(deps, t, event.id)
  return true
end

function PopupTrigger:Initialize()
  if self.initialized then
    return
  end
  if not Fundraiser:IsEnabled() or not (Fundraiser.Config and Fundraiser.Config.REMINDER) then
    return
  end
  local frame = CreateFrame("Frame", "FundraiserPopupTriggerFrame")
  frame:RegisterEvent("PLAYER_ENTERING_WORLD")
  frame:RegisterEvent("GUILDBANKFRAME_OPENED")
  frame:SetScript("OnEvent", function(_, event, ...)
    if event == "PLAYER_ENTERING_WORLD" then
      local isInitialLogin, isReloadingUi = ...
      -- Only a fresh login or /reload, not every loading screen (zoning, instances).
      if not (isInitialLogin or isReloadingUi) then
        return
      end
      if C_Timer and C_Timer.After then
        C_Timer.After(LOGIN_DELAY, function()
          PopupTrigger:TryShow()
        end)
      end
    else
      PopupTrigger:TryShow()
    end
  end)
  self.frame = frame
  self.initialized = true
end

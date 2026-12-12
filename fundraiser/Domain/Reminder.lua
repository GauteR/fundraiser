-- Domain: when to show the donation reminder.
Fundraiser = Fundraiser or {}
Fundraiser.Domain = Fundraiser.Domain or {}

local Reminder = {}
Fundraiser.Domain.Reminder = Reminder

--[[
  Show reminder when:
  - there is an active event
  - enough time has passed since lastDismissedAt for this event window

  After a dismissal (lastDismissedAt), the next window opens at
  lastDismissedAt + the effective interval (see EffectiveInterval).
]]
-- Fixed base interval in seconds (Config.REMINDER_BASE_INTERVAL; 24h when Config is absent).
function Reminder.BaseInterval()
  local config = Fundraiser.Config
  return tonumber(config and config.REMINDER_BASE_INTERVAL) or 86400
end

-- Donor total as a share of the event goal sets how rare the popup gets:
-- under 1% x1, under 5% x3, under 10% x10, 10% and above no popup. No goal means x1.
-- Returns the interval in seconds, or nil when the popup should not show at all.
function Reminder.EffectiveInterval(baseInterval, donorCopper, goalCopper)
  baseInterval = tonumber(baseInterval) or 0
  local goal = tonumber(goalCopper) or 0
  local donor = tonumber(donorCopper) or 0
  if goal <= 0 then
    return baseInterval
  end
  -- Compare donor * 100 with goal * percent: no floating point percentages.
  local scaled = donor * 100
  if scaled >= goal * 10 then
    return nil
  elseif scaled >= goal * 5 then
    return baseInterval * 10
  elseif scaled >= goal * 1 then
    return baseInterval * 3
  end
  return baseInterval
end

-- What this donor has given to the event (all ledger kinds, name compared like Roles.NamesEqual).
function Reminder.DonorTotal(rows, donorName, eventId)
  local Roles = Fundraiser.Domain.Roles
  local sum = 0
  for _, row in ipairs(rows or {}) do
    if row.eventId == eventId and Roles.NamesEqual(row.name, donorName) then
      sum = sum + (tonumber(row.copper) or 0)
    end
  end
  return sum
end

-- Amounts shown in the popup: this donor's total and the guild total, both for one event.
function Reminder.Info(rows, donorName, eventId)
  local Ledger = Fundraiser.Domain.Ledger
  return {
    donatedCopper = Reminder.DonorTotal(rows, donorName, eventId),
    raisedCopper = Ledger.TotalCopper(Ledger.FilterByEvent(rows or {}, eventId)),
  }
end

-- donorCopper is optional: nil counts as 0 given (the base interval applies).
-- Share of the goal raised, clamped to 0..1; nil when the event has no numeric goal.
function Reminder.Progress(raisedCopper, goalCopper)
  local goal = tonumber(goalCopper) or 0
  if goal <= 0 then
    return nil
  end
  local ratio = (tonumber(raisedCopper) or 0) / goal
  return math.max(0, math.min(1, ratio))
end

function Reminder.ShouldRemind(now, event, state, donorCopper)
  now = tonumber(now) or 0
  if not event then
    return false
  end
  state = state or {}
  local interval = Reminder.EffectiveInterval(Reminder.BaseInterval(), donorCopper, event.goalCopper)
  if not interval or interval <= 0 then
    return false
  end

  local dismissed = tonumber(state.lastDismissedAt) or 0
  local dismissedEventId = state.dismissedEventId
  if dismissed > 0 and dismissedEventId == event.id then
    if now < (dismissed + interval) then
      return false
    end
  end

  return true
end

function Reminder.MarkShown(state, now, eventId)
  state = state or {}
  state.lastShownAt = tonumber(now) or 0
  state.shownEventId = eventId
  return state
end

function Reminder.MarkDismissed(state, now, eventId)
  state = state or {}
  state.lastDismissedAt = tonumber(now) or 0
  state.dismissedEventId = eventId
  return state
end

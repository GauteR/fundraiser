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
  lastDismissedAt + intervalSeconds.
]]
function Reminder.ShouldRemind(now, event, state)
  now = tonumber(now) or 0
  if not event or not event.intervalSeconds then
    return false
  end
  state = state or {}
  local interval = tonumber(event.intervalSeconds) or 0
  if interval <= 0 then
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

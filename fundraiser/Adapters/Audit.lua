-- Adapter: writes audit entries (actor + time from the game) into the local Store.
Fundraiser = Fundraiser or {}
Fundraiser.Adapters = Fundraiser.Adapters or {}

local Audit = {}
Fundraiser.Adapters.Audit = Audit

-- Never raises and is a no-op when Config.AUDIT is off.
function Audit.Log(action, detail)
  local cfg = Fundraiser.Config or {}
  if cfg.AUDIT ~= true then
    return nil
  end
  local Store = Fundraiser.Adapters.Store
  local Roster = Fundraiser.Adapters.Roster
  local actor = Roster and Roster.GetPlayerName and Roster:GetPlayerName() or ""
  local at = (GetServerTime and GetServerTime()) or (time and time()) or 0
  local entry = Fundraiser.Domain.Audit.CreateEntry(action, detail, actor, at)
  if not entry then
    return nil
  end
  Store:AppendAudit(entry)
  return entry
end

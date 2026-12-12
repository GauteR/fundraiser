-- Unit tooltip: shows the donor title (gold) at the end of the guild line of guild members,
-- "<guild> - <rank> - <title>". Titles of other players follow the ledger rank gate
-- (UseCases.TooltipTitleKey): officers see everyone's, everyone sees their own.
Fundraiser = Fundraiser or {}
Fundraiser.Adapters = Fundraiser.Adapters or {}

local UnitTooltip = {}
Fundraiser.Adapters.UnitTooltip = UnitTooltip

local MAX_SCAN_LINE = 4

local function tooltipDeps()
  local Store = Fundraiser.Adapters.Store
  local Roster = Fundraiser.Adapters.Roster
  return {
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
  }
end

local function colorHex(fontString)
  local r, g, b = fontString:GetTextColor()
  return string.format("%02x%02x%02x", math.floor((r or 1) * 255 + 0.5), math.floor((g or 1) * 255 + 0.5), math.floor((b or 1) * 255 + 0.5))
end

local function onUnitTooltip(tooltip)
  if tooltip ~= GameTooltip or not (Fundraiser.Config and Fundraiser.Config.TOOLTIP_TITLE) then
    return
  end
  if not Fundraiser:IsEnabled() or not tooltip.GetUnit then
    return
  end
  -- The stored campaign must belong to this character's guild (same gate as the sync).
  local Sync = Fundraiser.Adapters.ThinGuildSync
  if Sync and Sync.GuildScopeOk and not Sync:GuildScopeOk() then
    return
  end
  local _, unit = tooltip:GetUnit()
  if not unit or not UnitIsPlayer(unit) then
    return
  end
  local guild, rank = GetGuildInfo(unit)
  -- Only members of our own guild: the campaign (and its ledger) is this guild's.
  if not guild or guild ~= (GetGuildInfo("player")) then
    return
  end
  local name = GetUnitName(unit, true) or UnitName(unit)
  local key = Fundraiser.Application.UseCases.TooltipTitleKey(tooltipDeps(), name, UnitIsUnit(unit, "player"))
  if not key then
    return
  end
  -- The guild line sits right under the name; find it instead of assuming the line number.
  for i = 2, MAX_SCAN_LINE do
    local line = _G["GameTooltipTextLeft" .. i]
    local text = line and line:GetText()
    if text and text:find(guild, 1, true) then
      line:SetText(Fundraiser.Domain.Titles.GuildLine(guild, rank, Fundraiser:T("TITLE_" .. key), colorHex(line)))
      tooltip:Show() -- recompute the tooltip width
      return
    end
  end
end

function UnitTooltip:Initialize()
  if self.initialized or not (Fundraiser.Config and Fundraiser.Config.TOOLTIP_TITLE) then
    return
  end
  -- Modern clients use the tooltip data processor; Classic-style ones the OnTooltipSetUnit script.
  if TooltipDataProcessor and TooltipDataProcessor.AddTooltipPostCall and Enum and Enum.TooltipDataType then
    TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Unit, onUnitTooltip)
  elseif GameTooltip and GameTooltip.HookScript then
    GameTooltip:HookScript("OnTooltipSetUnit", onUnitTooltip)
  else
    return
  end
  self.initialized = true
end

-- Unit tooltip: shows the donor title (gold) at the end of the guild line of guild members,
-- "<guild> - <rank> - <title>". Titles of other players follow the ledger rank gate
-- (UseCases.TooltipTitleKey): officers see everyone's, everyone sees their own.
Fundraiser = Fundraiser or {}
Fundraiser.Adapters = Fundraiser.Adapters or {}

local UnitTooltip = {}
Fundraiser.Adapters.UnitTooltip = UnitTooltip

local MAX_SCAN_LINE = 4

-- Secret values (e.g. the unit of a world-cursor tooltip) may not be passed to unit APIs or string
-- functions from addon code; always check before use.
local function isSecret(value)
  return issecretvalue ~= nil and issecretvalue(value)
end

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

-- Text of the first lines, for `/fundraiser debug tooltip`.
local function snapshotLines()
  local out = {}
  for i = 1, MAX_SCAN_LINE do
    local line = _G["GameTooltipTextLeft" .. i]
    local text = line and line:GetText()
    out[#out + 1] = isSecret(text) and "<secret>" or tostring(text)
  end
  return out
end

-- Adds the title to the tooltip. Returns a short reason ("ok" or why it was skipped); it is also
-- kept for the debug command. Safe to run twice for one tooltip (both hooks may fire).
function UnitTooltip:Apply(tooltip)
  local Titles = Fundraiser.Domain.Titles
  if tooltip ~= GameTooltip then
    return "not GameTooltip"
  end
  if not (Fundraiser.Config and Fundraiser.Config.TOOLTIP_TITLE) then
    return "TOOLTIP_TITLE off"
  end
  if not Fundraiser:IsEnabled() then
    return "addon disabled"
  end
  if not tooltip.GetUnit then
    return "tooltip has no GetUnit"
  end
  local _, unit = tooltip:GetUnit()
  if not unit then
    return "no unit"
  end
  if isSecret(unit) then
    return "secret unit"
  end
  if not UnitIsPlayer(unit) then
    return "not a player"
  end
  local guild, rank = GetGuildInfo(unit)
  if not guild then
    return "unit has no guild"
  end
  if guild ~= (GetGuildInfo("player")) then
    return "other guild: " .. tostring(guild)
  end
  -- The stored campaign must belong to this character's guild (same gate as the sync).
  local Sync = Fundraiser.Adapters.ThinGuildSync
  if Sync and Sync.GuildScopeOk and not Sync:GuildScopeOk() then
    return "guild scope not ok"
  end
  local name = GetUnitName(unit, true) or UnitName(unit)
  local isSelf = UnitIsUnit(unit, "player")
  local key = Fundraiser.Application.UseCases.TooltipTitleKey(tooltipDeps(), name, isSelf)
  if not key then
    return isSelf and "no event" or "no event, or not allowed to see others' titles"
  end
  -- The guild line sits right under the name; find it instead of assuming the line number.
  for i = 2, MAX_SCAN_LINE do
    local line = _G["GameTooltipTextLeft" .. i]
    local text = line and line:GetText()
    if text and not isSecret(text) and text:find(guild, 1, true) then
      if text:find(Titles.GOLD_HEX, 1, true) then
        return "ok (already applied)"
      end
      local title = Fundraiser:T("TITLE_" .. key)
      if rank and rank ~= "" and text:find(rank, 1, true) then
        -- Another addon (e.g. Leatrix Plus) already wrote "Guild - Rank": keep its text and colour.
        line:SetText(Titles.GuildLine(text, nil, title))
      else
        line:SetText(Titles.GuildLine(guild, rank, title, colorHex(line)))
      end
      tooltip:Show() -- recompute the tooltip width
      return "ok"
    end
  end
  return "guild line not found in lines 2-" .. MAX_SCAN_LINE
end

local function run(source, tooltip)
  UnitTooltip.applying = true -- our own SetText must not trigger the line hooks again
  local ok, reason = pcall(UnitTooltip.Apply, UnitTooltip, tooltip)
  UnitTooltip.applying = false
  if not ok then
    reason = "error: " .. tostring(reason)
  end
  UnitTooltip.calls = (UnitTooltip.calls or 0) + 1
  UnitTooltip.lastSource, UnitTooltip.lastReason = source, reason
  UnitTooltip.lastLines = snapshotLines()
end

local function onUnitTooltip(source)
  return function(tooltip)
    run(source, tooltip)
    -- Safety net for anything the line hooks below miss: look again one frame later.
    -- Apply is idempotent, so this does nothing when the title is already there.
    if C_Timer and C_Timer.After then
      C_Timer.After(0, function()
        run(source .. "+1 frame", tooltip)
      end)
    end
  end
end

-- Other addons hook the same tooltip and rewrite the guild line after us (Leatrix Plus does).
-- Re-adding the title one frame later makes the line flash between the two texts, so hook the
-- line's SetText instead: whenever anyone sets it, the title is added again at once.
local function hookGuildLines()
  if not hooksecurefunc then
    return
  end
  for i = 2, MAX_SCAN_LINE do
    local line = _G["GameTooltipTextLeft" .. i]
    if line and line.SetText then
      hooksecurefunc(line, "SetText", function()
        if UnitTooltip.applying then
          return
        end
        UnitTooltip.applying = true
        local ok, reason = pcall(UnitTooltip.Apply, UnitTooltip, GameTooltip)
        UnitTooltip.applying = false
        UnitTooltip.lastSource = "line " .. i
        UnitTooltip.lastReason = ok and reason or ("error: " .. tostring(reason))
        UnitTooltip.lastLines = snapshotLines()
      end)
      UnitTooltip.hooks[#UnitTooltip.hooks + 1] = "SetText line " .. i
    end
  end
end

function UnitTooltip:Initialize()
  if self.initialized or not (Fundraiser.Config and Fundraiser.Config.TOOLTIP_TITLE) then
    return
  end
  self.hooks = {}
  -- Install every hook the client offers; Apply is idempotent, so a double fire is harmless.
  if TooltipDataProcessor and TooltipDataProcessor.AddTooltipPostCall and Enum and Enum.TooltipDataType then
    TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Unit, onUnitTooltip("data"))
    self.hooks[#self.hooks + 1] = "TooltipDataProcessor"
  end
  if GameTooltip and GameTooltip.HookScript and GameTooltip:HasScript("OnTooltipSetUnit") then
    GameTooltip:HookScript("OnTooltipSetUnit", onUnitTooltip("script"))
    self.hooks[#self.hooks + 1] = "OnTooltipSetUnit"
  end
  hookGuildLines()
  self.initialized = #self.hooks > 0
end

-- Lines for `/fundraiser debug tooltip`.
function UnitTooltip:Report()
  local Store = Fundraiser.Adapters.Store
  local Sync = Fundraiser.Adapters.ThinGuildSync
  local lines = {}
  lines[#lines + 1] = "hooks: " .. (self.hooks and #self.hooks > 0 and table.concat(self.hooks, ", ") or "none installed")
  lines[#lines + 1] = "TOOLTIP_TITLE: " .. tostring(Fundraiser.Config and Fundraiser.Config.TOOLTIP_TITLE)
  lines[#lines + 1] = "event: " .. tostring(Store:GetEvent() and Store:GetEvent().id or nil)
    .. ", guild scope ok: " .. tostring(Sync and Sync.GuildScopeOk and Sync:GuildScopeOk())
  lines[#lines + 1] = string.format("hook calls so far: %d (hover a player, then run this again)", self.calls or 0)
  if self.lastReason then
    lines[#lines + 1] = string.format("last: via %s -> %s", tostring(self.lastSource), tostring(self.lastReason))
    lines[#lines + 1] = "tooltip lines 1-" .. MAX_SCAN_LINE .. ": " .. table.concat(self.lastLines or {}, " | ")
  end
  return lines
end

-- Domain: turn guild bank money log lines into deposits (pure; the client API is read in the adapter).
-- A log line is { type, name, copper, years, months, days, hours } with a relative age.
Fundraiser = Fundraiser or {}
Fundraiser.Domain = Fundraiser.Domain or {}

local GuildBankLog = {}
Fundraiser.Domain.GuildBankLog = GuildBankLog

local HOUR = 3600
local DAY = 24 * HOUR

-- Age in seconds from the log's years / months / days / hours (30-day months, 365-day years).
function GuildBankLog.AgeSeconds(years, months, days, hours)
  return (tonumber(years) or 0) * 365 * DAY
    + (tonumber(months) or 0) * 30 * DAY
    + (tonumber(days) or 0) * DAY
    + (tonumber(hours) or 0) * HOUR
end

-- When a line happened: now minus its age, floored to the hour (the log only knows the hour).
function GuildBankLog.TimeOf(now, years, months, days, hours)
  local t = (tonumber(now) or 0) - GuildBankLog.AgeSeconds(years, months, days, hours)
  return t - (t % HOUR)
end

-- Keep deposits that have a donor and a positive amount. Returns { { name, copper, at } }.
function GuildBankLog.ToDeposits(lines, now)
  local out = {}
  for _, line in ipairs(lines or {}) do
    local copper = math.floor(tonumber(line.copper) or 0)
    local name = type(line.name) == "string" and line.name:gsub("^%s+", ""):gsub("%s+$", "") or ""
    if line.type == "deposit" and name ~= "" and copper > 0 then
      out[#out + 1] = {
        name = name,
        copper = copper,
        at = GuildBankLog.TimeOf(now, line.years, line.months, line.days, line.hours),
      }
    end
  end
  return out
end

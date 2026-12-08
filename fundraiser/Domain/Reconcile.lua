-- Domain: compare the ledger with the guild bank money log and the bank balance (pure, read-only).
-- Answers "where does the difference come from": rows older than the log can no longer be checked,
-- rows inside the log's window should equal the log's deposits, and the bank should hold
-- (older rows + log deposits - other log lines).
Fundraiser = Fundraiser or {}
Fundraiser.Domain = Fundraiser.Domain or {}

local Reconcile = {}
Fundraiser.Domain.Reconcile = Reconcile

local function num(v)
  return math.floor(tonumber(v) or 0)
end

-- lines: money log lines (Domain/GuildBankLog.lua shape). rows: ledger rows. eventId: active event.
-- bankCopper: bank balance in copper, or nil when unknown. now: current time.
-- Returns a table of copper totals and counts; `oldestAt` is nil without log lines.
function Reconcile.Build(lines, now, rows, eventId, bankCopper)
  local Log = Fundraiser.Domain.GuildBankLog
  local Ledger = Fundraiser.Domain.Ledger
  local r = {
    lineCount = 0,
    depositCount = 0,
    depositCopper = 0,
    otherCount = 0,
    otherCopper = 0,
    oldestAt = nil,
    rowCount = 0,
    totalCopper = 0,
    guildbankCopper = 0,
    manualCopper = 0,
    olderCopper = 0, -- ledger rows from before the log's oldest line
    windowCopper = 0, -- ledger rows inside the log's window
    bankCopper = bankCopper ~= nil and num(bankCopper) or nil,
  }
  for _, line in ipairs(lines or {}) do
    r.lineCount = r.lineCount + 1
    local copper = num(line.copper)
    local at = Log.TimeOf(now, line.years, line.months, line.days, line.hours)
    if not r.oldestAt or at < r.oldestAt then
      r.oldestAt = at
    end
    -- "depositSummary" is gold added without a donor name; it adds to the bank like a deposit.
    if line.type == "deposit" or line.type == "depositSummary" then
      r.depositCount = r.depositCount + 1
      r.depositCopper = r.depositCopper + copper
    else
      r.otherCount = r.otherCount + 1
      r.otherCopper = r.otherCopper + copper
    end
  end
  for _, row in ipairs(rows or {}) do
    if row.eventId == eventId and not Ledger.IsTombstone(row) then
      local copper = num(row.copper)
      r.rowCount = r.rowCount + 1
      r.totalCopper = r.totalCopper + copper
      if row.kind == "guildbank" then
        r.guildbankCopper = r.guildbankCopper + copper
      elseif row.kind == "manual" then
        r.manualCopper = r.manualCopper + copper
      end
      if r.oldestAt and (tonumber(row.at) or 0) < r.oldestAt then
        r.olderCopper = r.olderCopper + copper
      else
        r.windowCopper = r.windowCopper + copper
      end
    end
  end
  -- Pair every log deposit with at most one ledger row (as the import does); what is left over on
  -- either side is what the two disagree about.
  local deposits = Log.ToDeposits(lines, now)
  table.sort(deposits, function(a, b)
    return a.at < b.at
  end)
  local claimed = {}
  r.unmatchedDeposits = {}
  r.unmatchedDepositCopper = 0
  for _, d in ipairs(deposits) do
    local idx = Ledger.MatchDeposit(rows or {}, d, { claimed = claimed, eventId = eventId })
    if idx then
      claimed[idx] = true
    else
      r.unmatchedDeposits[#r.unmatchedDeposits + 1] = d
      r.unmatchedDepositCopper = r.unmatchedDepositCopper + d.copper
    end
  end
  r.unmatchedRows = {}
  r.unmatchedRowCopper = 0
  for i, row in ipairs(rows or {}) do
    -- Rows older than the log's oldest line cannot be checked against it, so they are not listed.
    local inWindow = not r.oldestAt or (tonumber(row.at) or 0) >= r.oldestAt
    if inWindow and row.eventId == eventId and not Ledger.IsTombstone(row) and (row.kind == "guildbank" or row.kind == "manual") and not claimed[i] then
      r.unmatchedRows[#r.unmatchedRows + 1] = row
      r.unmatchedRowCopper = r.unmatchedRowCopper + num(row.copper)
    end
  end
  -- What the bank should hold if the ledger rows older than the log are right.
  r.expectedBankCopper = r.olderCopper + r.depositCopper - r.otherCopper
  -- Ledger rows inside the window minus the log's deposits: 0 when they agree.
  r.windowDiffCopper = r.windowCopper - r.depositCopper
  if r.bankCopper ~= nil then
    r.bankVsExpectedCopper = r.bankCopper - r.expectedBankCopper
    r.bankVsLedgerCopper = r.bankCopper - r.totalCopper
  end
  return r
end

-- Plain ASCII amount, e.g. "51g 93s 41c" (sign kept for differences).
function Reconcile.Format(copper)
  copper = num(copper)
  local sign = copper < 0 and "-" or ""
  copper = math.abs(copper)
  return string.format("%s%dg %ds %dc", sign, math.floor(copper / 10000), math.floor(copper / 100) % 100, copper % 100)
end

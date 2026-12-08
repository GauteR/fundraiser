-- Domain: local audit log entries (pure). Covers everything except ledger rows.
Fundraiser = Fundraiser or {}
Fundraiser.Domain = Fundraiser.Domain or {}

local Audit = {}
Fundraiser.Domain.Audit = Audit

Audit.DEFAULT_MAX = 500

-- Known actions (the UI shows the key through the locale).
Audit.ACTIONS = {
  EVENT_SET = true, -- campaign published locally or accepted from an officer (new id or revision)
  EVENT_ENDED = true, -- campaign archived (ended or replaced)
  RESET = true,
  SETTINGS = true,
  FORCE_SYNC = true,
  RESYNC_LOGIN = true, -- login handshake (HELLO + DIGEST) sent
  SNAPSHOT_SENT = true, -- full ledger snapshot pushed to the guild (answer to a peer or digest)
  SYNC_RECEIVED = true, -- ledger rows from peers that changed this client (one line per burst)
  MOTD = true,
  LEDGER_EDIT = true, -- a ledger row was edited (adding a row is visible in the ledger itself)
  LEDGER_DELETE = true, -- a ledger row was deleted
  BANK_IMPORT = true, -- officer imported the guild bank money log (one summary line, not per row)
  BANK_CLEANUP = true, -- officer removed duplicate guild bank rows (one summary line)
  AUDIT_CLEARED = true,
}

-- High-volume sync lines: when the log is full these are dropped first.
Audit.NOISE = { RESYNC_LOGIN = true, SNAPSHOT_SENT = true, SYNC_RECEIVED = true }

local function str(v)
  if v == nil then
    return ""
  end
  return tostring(v)
end

-- Build an entry; nil, "bad_action" for an unknown action.
function Audit.CreateEntry(action, detail, actor, at)
  action = str(action)
  if not Audit.ACTIONS[action] then
    return nil, "bad_action"
  end
  return {
    at = tonumber(at) or 0,
    actor = str(actor),
    action = action,
    detail = str(detail),
  }
end

-- Append and keep only the newest `max` entries (oldest dropped). Returns the same list.
function Audit.Append(list, entry, max)
  list = list or {}
  if not entry then
    return list
  end
  list[#list + 1] = entry
  max = tonumber(max) or Audit.DEFAULT_MAX
  if max < 1 then
    max = 1
  end
  while #list > max do
    local drop = 1
    for i = 1, #list do
      if Audit.NOISE[list[i].action] then
        drop = i
        break
      end
    end
    table.remove(list, drop)
  end
  return list
end

-- Plain ASCII amount, e.g. "5g 0s 0c".
function Audit.Money(copper)
  copper = math.floor(tonumber(copper) or 0)
  return string.format("%dg %ds %dc", math.floor(copper / 10000), math.floor(copper / 100) % 100, copper % 100)
end

-- One line about a ledger row: donor, amount, kind and note.
function Audit.DescribeRow(row)
  row = row or {}
  local text = string.format("%s %s (%s)", str(row.name), Audit.Money(row.copper), str(row.kind))
  if str(row.detail) ~= "" then
    text = text .. " " .. str(row.detail)
  end
  return text
end

-- What changed between two versions of a row, e.g. "amount 5g 0s 0c -> 2g 0s 0c; name A -> B".
function Audit.DescribeChange(before, after)
  before, after = before or {}, after or {}
  local parts = {}
  if str(before.name) ~= str(after.name) then
    parts[#parts + 1] = string.format("name %s -> %s", str(before.name), str(after.name))
  end
  if (tonumber(before.copper) or 0) ~= (tonumber(after.copper) or 0) then
    parts[#parts + 1] = string.format("amount %s -> %s", Audit.Money(before.copper), Audit.Money(after.copper))
  end
  if str(before.detail) ~= str(after.detail) then
    parts[#parts + 1] = string.format("note '%s' -> '%s'", str(before.detail), str(after.detail))
  end
  local head = string.format("%s (%s)", str(before.name), str(before.kind))
  if #parts == 0 then
    return head .. ": no change"
  end
  return head .. ": " .. table.concat(parts, "; ")
end

-- Newest first copy of the list, for display.
function Audit.NewestFirst(list)
  local out = {}
  for i = #(list or {}), 1, -1 do
    out[#out + 1] = list[i]
  end
  return out
end

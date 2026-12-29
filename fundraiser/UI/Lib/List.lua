-- Scrolling table body: a Blazon.Scroll with a pool of fixed-height rows inside its content.
-- Rows are built on demand by opts.makeRow(content, index) and stacked from the top; the scroll
-- area shows its own thin scroll bar when the rows do not fit (mouse wheel to scroll).
Fundraiser = Fundraiser or {}
Fundraiser.UI = Fundraiser.UI or {}

local Lib = Fundraiser.UI.Lib or {}
Fundraiser.UI.Lib = Lib

--- Create the list. opts: name, rowHeight, left, top (offsets from the parent's TOPLEFT, top is
--- negative) and either right, bottom (insets from the parent's BOTTOMRIGHT, positive numbers)
--- or a fixed width and height,
--- makeRow(content, index) -> row frame (the list sizes and places it).
--- Returns the scroll box with list.rows and :SetRowCount(n): builds missing rows, shows rows
--- 1..n, hides the rest and sets the scroll height. The caller fills the rows afterwards.
function Lib.CreateList(parent, opts)
  local list = Blazon.Scroll(parent, "bg-transparent", { name = opts.name, step = opts.rowHeight * 3 })
  list:SetPoint("TOPLEFT", parent, "TOPLEFT", opts.left, opts.top)
  if opts.width then
    list:SetSize(opts.width, opts.height)
  else
    list:SetPoint("BOTTOMRIGHT", parent, "BOTTOMRIGHT", -opts.right, opts.bottom)
  end
  list.rows = {}

  function list:SetRowCount(count)
    for i = #self.rows + 1, count do
      local row = opts.makeRow(self.content, i)
      row:SetPoint("TOPLEFT", self.content, "TOPLEFT", 0, -(i - 1) * opts.rowHeight)
      self.rows[i] = row
    end
    for i, row in ipairs(self.rows) do
      if i <= count then
        row:Show()
      else
        row:Hide()
      end
    end
    self:SetContentHeight(count * opts.rowHeight)
  end

  return list
end

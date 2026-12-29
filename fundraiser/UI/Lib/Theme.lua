-- Fundraiser look as Blazon classes. The palette is added to Blazon's theme (bg-fundraiser-panel, ...).
-- Blazon is a required dependency (## Dependencies: blazon in the TOC).
-- UI text is ASCII only: the Forever fonts show empty boxes for Unicode arrows and dashes.
Fundraiser = Fundraiser or {}
Fundraiser.UI = Fundraiser.UI or {}

local Lib = Fundraiser.UI.Lib or {}
Fundraiser.UI.Lib = Lib

if not Blazon or not Blazon.Theme then
  error("Fundraiser requires the blazon addon (## Dependencies: blazon)", 0)
end

local Theme = {}
Lib.Theme = Theme

-- Text colours for FontStrings (r, g, b).
Theme.GOOD = { 0.12, 1.00, 0.00 }
Theme.GOLD = { 1.00, 0.82, 0.00 }
Theme.DISABLED = { 0.45, 0.45, 0.45 }

Blazon.Theme.Extend({
  colors = {
    fundraiser = {
      panel = "rgba(18,18,23,0.96)",
      card = "rgba(28,28,36,0.85)",
      row = "rgba(255,255,255,0.04)",
      border = "#383845",
      gold = "#ffd100",
      disabled = "#737373",
      btn = "#262630",
      ["btn-hover"] = "#343440",
      ["btn-pressed"] = "#1a1a21",
      ["btn-active"] = "#33290f",
      ["btn-off"] = "#1a1a1f",
      ["border-off"] = "#2e2e38",
      primary = "#382e0f",
      ["primary-hover"] = "#473b17",
      danger = "#331a1c",
      ["danger-hover"] = "#42242a",
      ["danger-edge"] = "#d94040",
      muted = "#8c8ca3",
    },
  },
})

Theme.PANEL = "bg-fundraiser-panel border border-fundraiser-border"
Theme.CARD = "bg-fundraiser-card border border-fundraiser-border"

--- Plain styled frame (a Blazon Box). `classes` adds to the panel look; `fill` is optional extra classes.
function Lib.CreatePanel(parent, name, classes)
  return Blazon.Box(parent, Theme.PANEL .. (classes and (" " .. classes) or ""), { name = name })
end

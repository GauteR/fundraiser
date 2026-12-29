-- Buttons as Blazon.Button: dark fill, 1 px border that takes an accent on hover, gold for the
-- current menu page (LockHighlight), gold accent for primary actions and red for destructive ones.
-- UI text is ASCII only: icon buttons use "+" / "-" glyphs or a texture, never Unicode symbols.
Fundraiser = Fundraiser or {}
Fundraiser.UI = Fundraiser.UI or {}

local Lib = Fundraiser.UI.Lib or {}
Fundraiser.UI.Lib = Lib

local KIND_CLASSES = {
  default = "bg-fundraiser-btn border border-fundraiser-border text-neutral-200"
    .. " hover:bg-fundraiser-btn-hover hover:border-neutral-400 hover:text-white"
    .. " active:bg-fundraiser-btn-active active:border-fundraiser-gold active:text-fundraiser-gold"
    .. " disabled:bg-fundraiser-btn-off disabled:border-fundraiser-border-off disabled:text-fundraiser-disabled",
  primary = "bg-fundraiser-primary border border-fundraiser-border text-neutral-200"
    .. " hover:bg-fundraiser-primary-hover hover:border-fundraiser-gold hover:text-white"
    .. " active:bg-fundraiser-btn-active active:border-fundraiser-gold active:text-fundraiser-gold"
    .. " disabled:bg-fundraiser-btn-off disabled:border-fundraiser-border-off disabled:text-fundraiser-disabled",
  danger = "bg-fundraiser-danger border border-fundraiser-border text-neutral-200"
    .. " hover:bg-fundraiser-danger-hover hover:border-fundraiser-danger-edge hover:text-white"
    .. " active:bg-fundraiser-btn-active active:border-fundraiser-gold active:text-fundraiser-gold"
    .. " disabled:bg-fundraiser-btn-off disabled:border-fundraiser-border-off disabled:text-fundraiser-disabled",
}

--- Classes for a button kind ("default" | "primary" | "danger") and size. Pure.
function Lib.ButtonClasses(kind, width, height)
  return string.format("%s w-[%gpx] h-[%gpx]", KIND_CLASSES[kind] or KIND_CLASSES.default, width or 100, height or 24)
end

--- Button. opts: name, text, width, height, kind ("default" | "primary" | "danger"),
--- icon (texture path), glyph (short ASCII text drawn large, e.g. "+").
--- Keeps the Button API the windows use: SetText, Enable/Disable/SetEnabled,
--- LockHighlight/UnlockHighlight (marks the current menu page) and SetScript("OnClick").
function Lib.Button(parent, opts)
  opts = opts or {}
  local width, height = opts.width or 100, opts.height or 24
  local btn = Blazon.Button(parent, Lib.ButtonClasses(opts.kind, width, height), {
    name = opts.name,
    text = opts.glyph or opts.text or "",
  })
  if opts.glyph then
    btn.label:SetFontObject("GameFontNormalLarge")
    btn.label:ClearAllPoints()
    btn.label:SetPoint("CENTER", 0, 1)
  end
  if opts.icon then
    btn:SetText("")
    local icon = btn:CreateTexture(nil, "OVERLAY")
    local size = math.max(12, math.min(width, height) - 8)
    icon:SetSize(size, size)
    icon:SetPoint("CENTER", 0, 0)
    icon:SetTexture(opts.icon)
    btn.icon = icon
    local enable, disable = btn.Enable, btn.Disable
    function btn:Enable()
      enable(self)
      icon:SetVertexColor(1, 1, 1, 1)
    end
    function btn:Disable()
      disable(self)
      icon:SetVertexColor(0.45, 0.45, 0.45, 1)
    end
  end
  return btn
end

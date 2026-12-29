-- Flat, modern window: a Blazon.Window (title bar, close button, movable, Escape closes) in the
-- Fundraiser panel look.
Fundraiser = Fundraiser or {}
Fundraiser.UI = Fundraiser.UI or {}

local Lib = Fundraiser.UI.Lib or {}
Fundraiser.UI.Lib = Lib

Lib.TITLE_HEIGHT = Blazon.Window.TITLE_HEIGHT

--- Create a window. opts: name (global frame name, required for Escape), title, width, height.
--- Returns a hidden frame with :SetWindowTitle(text). Content starts Lib.TITLE_HEIGHT below the top.
function Lib.CreateWindow(opts)
  return Blazon.Window({
    name = opts.name,
    title = opts.title,
    width = opts.width,
    height = opts.height,
    classes = Lib.Theme.PANEL,
  })
end

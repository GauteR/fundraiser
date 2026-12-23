---
name: wow-addon-ui
description: >-
  Builds World of Warcraft Forever addon UI with BasicFrameTemplateWithInset,
  UISpecialFrames, BackdropTemplate fallback, editable panels and an Options
  page via Settings canvas in Blizzard Settings style (sections, rows, scroll,
  tooltips). Use for a main window, an Options panel, CreateFrame, a slash
  toggle or UI bugs in Forever addons.
---

# WoW Forever addon UI

Self-contained patterns for Forever (Interface `16001`, Retail-like API on a Classic-based client).

Before hooking Blizzard frames (Professions window, bank, guild bank), read [`forever-api-notes.md`](forever-api-notes.md): the verified frame names, events and layout traps for Forever.

## Main window

1. `CreateFrame("Frame", "AddonNameFrame", UIParent, "BasicFrameTemplateWithInset")`
2. Set `TitleText`, size, `SetMovable(true)` + `RegisterForDrag` drag region
3. Register the frame name in `UISpecialFrames` so Escape closes it
4. Close via the frame X / Escape; avoid a redundant Close button unless the UX needs it
5. Show/hide via `Show`/`Hide` or a dedicated `ToggleWindow` called from slash and Options

Visual hierarchy:

- Contrast panels: `BackdropTemplate` when available (`Mixin(frame, BackdropTemplateMixin)` fallback); otherwise a solid texture
- Fonts: `GameFontNormal`, `GameFontHighlight`, `GameFontNormalLarge`, `GameFontNormalSmall`
- List + detail layout: scroll list -> preview/detail -> primary action

## Input and state

- Multiline preview: `EditBox` with `SetMultiLine(true)`
- The primary action must act on **what the user sees** (the preview), never silently on raw data
- Disable the action / show a clear message under `InCombatLockdown()` when it is not secure-safe

## Options (Settings -> AddOns)

Use a Blizzard Settings-style page, not a minimal "about" panel:

```lua
local category = Settings.RegisterCanvasLayoutCategory(panel, name)
Settings.RegisterAddOnCategory(category)
```

### Layout

1. Outer `panel` with `OnCommit` / `OnDefault` / `OnRefresh`
2. Inner `ScrollFrame` (`UIPanelScrollFrameTemplate`) + a `content` child for the whole page
3. Title (`GameFontNormalLarge`) + version (`GameFontHighlightSmall`; TOC metadata, strip `@...@`)
4. Short help blurb
5. **Sections** with `GameFontNormal` headings
6. **Rows**:
   - Full width, light background (`SetColorTexture(1, 1, 1, 0.04)`)
   - Label on the left (`GameFontHighlight`)
   - Value / control on the right in a fixed X column
7. Tables/lists: column headers + inner scroll; optional zebra striping
8. Action buttons (`UIPanelButtonTemplate`) under the relevant sections
9. **Tooltips** on rows: `GameTooltip` OnEnter/OnLeave (title white, body gold)

### Behavior

- Metadata: `C_AddOns.GetAddOnMetadata`, falling back to `GetAddOnMetadata`
- An "Open window" button (if relevant) closes `SettingsPanel`, then calls `ToggleWindow`; respect access gates
- Opening the category: store `categoryID = category:GetID()` and the category name separately — do **not** overwrite `category.ID = panel.name` (it breaks the numeric ID). Try `Settings.OpenToCategory` with the **name first**, then the ID / category object. `GetCurrentCategory() == category` is unreliable; treat it as success if `SettingsPanel` is visible after an OK `pcall`.
- Locale via a lookup function (`T("KEY")`); no hardcoded user-facing strings
- SavedVariables may hold Options values; validate on load and fall back to `Config` defaults

### Avoid

- Just an icon + long help text + one button, without sections/rows
- Duplicating Settings controls in the main window (add a shortcut button to Options instead)
- Retail-only Settings APIs without `pcall` / a canvas fallback
- Unicode in UI text (`→`, `—`, ...): Forever fonts often render an empty box — use ASCII (`->`, `-`)
- Existence checks with a colon: `Addon:Fn and ...` is a syntax error; use `Addon.Fn and ...`
- Appending text to a Blizzard row label: fixed-width labels truncate and clip it; draw your own `FontString`
- Anchoring your own text under a frame that other addons also anchor to (for example Auctionator under the Professions reagents) without joining their layout list; see the notes
- Hooking OnHide of sub-frames that fire on tab switches when you only mean "window closed"

## Slash

- Register only when `Config.ENABLED`
- Use the same entry point as the Options "Open" button when a main window exists

## Checklist

- [ ] Escape closes the window (`UISpecialFrames`)
- [ ] `ENABLED = false` removes slash/UI after `/reload`
- [ ] Combat-blocked actions give a clear status/error
- [ ] Locale lookup everywhere, no hardcoded UI strings in Window/Options
- [ ] Frame names unique and predictable (`AddonNameFrame`, ...)
- [ ] Options use the Settings row style (scroll, sections, rows, tooltips where needed)
- [ ] ASCII-only UI text, including separators (` | `, not a middle dot)
- [ ] Added text checked on a truncated/long label and next to other addons' frames (Auctionator)

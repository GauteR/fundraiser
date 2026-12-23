# Forever API notes (verified in game, 2026-12-21)

Facts found while building WhatCraft: Enchanting. Check a fact against the client before relying on it for a new area; add new findings here and in `MEMORIES.md`.

## Professions window

- Forever uses the **modern** `ProfessionsFrame` + `C_TradeSkillUI`. The classic `GetTradeSkillLine`, `GetTradeSkillNumReagents`, `TradeSkillFrame`, `TradeSkillFrame_Update` and `CraftFrame` do **not** exist.
- Open profession: `C_TradeSkillUI.GetBaseProfessionInfo().professionName` (English client name, for example `"Enchanting"`).
- Reagents: `C_TradeSkillUI.GetRecipeSchematic(recipeID, false).reagentSlotSchematics`. A required reagent has `reagentType == Enum.CraftingReagentType.Basic` (1), `quantityRequired`, and `reagents[i].itemID` (several ids = interchangeable quality variants).
- Recipe list: `ProfessionsFrame.CraftingPage.RecipeList.ScrollBox` (`ForEachFrame`, `RegisterCallback`). A row is a header (`row.ButtonText`, no recipe) or a recipe (`row.Label`); recipe id is `row:GetElementData():GetData().recipeInfo.recipeID`. Row frames are recycled: re-apply on `OnDataRangeChanged` and per-row `hooksecurefunc(row, "Init", ...)`.
- **Never append to a row label.** Labels have a fixed width and truncate ("Name - Spi..."), which clips the suffix. Draw a separate right-aligned `FontString` on the row.
- Native `[N]` (bag count) is appended to the label on hover/selection. A second count must say something different (for example "extra beyond bags") or it duplicates.
- Recipe pane: `ProfessionsFrame.CraftingPage.SchematicForm` has `Reagents` (container frame, its bottom is the last reagent slot), `reagentSlots[type][i]` (slot frames with `reagentSlotSchematic`, `Text`), `OptionalReagents`, `extraSlotFrames`.
- **Third-party addons anchor under the form.** Auctionator's "To Craft / Profit" block anchors below the lowest of `Reagents`, `OptionalReagents` and every shown frame in `form.extraSlotFrames`. To add a line below the reagents without overlap, put it in its own sized frame under `form.Reagents` and `table.insert(form.extraSlotFrames, frame)`. Read the other addon's source under `Interface\AddOns` before guessing an anchor.

## Containers, bank, guild bank

- `C_Container` exists (`GetContainerNumSlots`, `GetContainerItemInfo` returns a table with `itemID`, `stackCount`). Bank = container `-1` plus `NUM_BAG_SLOTS + 1 .. NUM_BAG_SLOTS + NUM_BANKBAGSLOTS`. The bank is unreadable while closed: keep the last snapshot.
- Bank/bag changes fire `BAG_UPDATE`, `BAG_UPDATE_DELAYED`, `PLAYERBANKSLOTS_CHANGED`, `PLAYERBANKBAGSLOTS_CHANGED` in a burst. Coalesce into one delayed rescan (0.2 s) and one later rescan (1 s). `BAG_UPDATE_DELAYED` alone misses bank moves.
- **Bags read as empty at `PLAYER_LOGOUT`** (and possibly early at login): the client reports no slots. Never snapshot at logout; keep the old snapshot when a read reports 0 slots.
- Guild bank events: `GUILDBANKFRAME_OPENED`, `GUILDBANKBAGSLOTS_CHANGED`. Retail's `GUILD_BANK_UPDATE` does **not** exist. Query each viewable tab (`QueryGuildBankTab`), read all tabs on each event, and never let an unloaded (empty) background tab overwrite stored data.
- `Frame:RegisterEvent` with an unknown event name raises a Lua error: register through `pcall(f.RegisterEvent, f, name)` when the event name is not verified.

## SavedVariables

- Declare in the TOC and **assign the global yourself**: `MyDB = Ensure(MyDB)`. Building a table without assigning it saves `MyDB = nil` at logout.
- Account-wide SV is shared by all characters: key per-character data by `Name-Realm`. An alt's data can only be written by that alt (nothing is readable across characters; mail contents are not in bags).
- The SV file is `WTF\Account\<account>\SavedVariables\<addon-folder>.lua`; read it directly to debug what was actually saved.

## Debugging an unknown UI structure

Add a temporary `debug` slash subcommand that prints the keys of the frames involved (names, types, anchors). Ask the owner to paste the output, then build on the real field names. Remove the subcommand and all trace code before merge.

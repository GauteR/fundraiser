---
name: wow-forever-macros
description: >-
  Authors and validates World of Warcraft Forever macros: one press = one GCD,
  the verified off-GCD list, #showtooltip, conditionals, stance/form + ability
  = two presses, race-conditional expansion and macro-template data files. Use
  for macros, macro templates, off-GCD questions or macro documentation.
---

# WoW Forever macros

Self-contained rules for writing and validating macros on **Forever** (not Classic Era or Retail).

## Forever rules (always)

1. **One press = one GCD.** Only stack extra `/cast` or `/use` lines when the earlier ones are **off-GCD**.
2. **Stance/form change + ability = two presses** — not the Classic one-press myth.
3. Prefer **highest-rank** spell names; Forever downranking behaves differently from Classic habits.
4. Use **`#showtooltip`** and the **`?` icon** (`INV_Misc_QuestionMark`) when creating macros with `CreateMacro`.
5. Spell names are the **English Forever client** names (e.g. Bane of Agony, Victory Rush, Eureka!). Do not paste Classic-only names blindly.
6. Sources: Forever-specific macro guides/databases; Classic dumps are not authoritative.

## Off-GCD

**High** (verified; safe to prefix): trinkets (`/use 13`, `/use 14`), Blood Fury, Berserking, Eureka!, Bloodrage, Presence of Mind, Inner Focus, Nature's Swiftness, Fel Domination, pet commands.

**Elune's Light** (Night Elf, +10% crit for damage and heals) is commonly included in burst prefixes because the crit window matters; its GCD is **Unverified**.

Everything else: **Unverified** until checked in game on Forever. Document uncertainty; never present it as fact.

"Free cooldown first" pattern:

```
#showtooltip MAIN_SPELL
/use 13
/use 14
/cast Blood Fury
/cast MAIN_SPELL
```

## `#showtooltip`

- Plain `/cast`: `#showtooltip SPELL`
- `/castsequence`, mod-switched or multi-spell macros: bare `#showtooltip`
- Skip off-GCD prefix casts when deriving the tooltip spell

## Common conditionals

```
/cast [@mouseover,harm,nodead][] SPELL
/cast [@mouseover,help,nodead][help,nodead][@player] SPELL
/cast [@player] SPELL
/cast [@targettarget,harm,nodead][] SPELL
/cast [mod:shift] SECOND; FIRST
```

Helper commands: `/stopcasting`, `/startattack`, `/cancelaura`, `/targetenemy [noharm][dead]`.

## Castsequence

- Options: `reset=target`, `combat`, seconds, or `target/combat`
- Do not put long cooldowns mid-sequence (a resist strands the sequence)

## Macro-template data (registry pattern)

If the addon ships macro templates, keep them in Lua data files keyed by class file (`UnitClass` second return, e.g. `MAGE`) — no spec filtering. Example shape:

```lua
Registry:Register("MAGE", {
  id = "mage_frostbolt",       -- unique within the class file
  name = "Frostbolt",          -- max 16 chars
  icon = "Spell_Frost_FrostBolt02",
  body = "/cast Frostbolt",    -- max 255 chars
  category = "general",        -- e.g. general | pve | pvp
  note = "Author note",
})
```

Multiline bodies: Lua long string `[[...]]` or `\n`. Shared fragments (burst prefix, racial conditionals, trinkets) belong in one shared data file.

### Race conditionals

A template syntax like `{IF:RACE=line|RACE=line}` expanded at create time:

```lua
body = [[
/cast Charge
{IF:DWARF=/cast Stoneform|GNOME=/cast Escape Artist|ORC=/cast Blood Fury}
]]
```

- Tokens = uppercased `UnitRace` file values (`Scourge` = Undead).
- No match for the player's race: the whole `{IF:...}` is removed.
- One `{IF:...}` block matches only the **first** hit per race; a race with two actives needs two blocks.
- Skyborne race tokens are **unverified** — check with `/dump UnitRace("player")`.

## Racial classification (Forever, patch 1.60)

- Burst (off-GCD prefix candidates): Blood Fury (Orc), Berserking (Troll), Eureka! (Gnome), Elune's Light (Night Elf)
- Defensive/utility (not burst): Will to Survive, Perception, Shatter Curse, Stoneform, Escape Artist, Will of the Forsaken, Shadowmeld, War Stomp, Walk on Air, Skysight
- Never in a cast macro: abilities with cast time or that are interrupted by action/damage (e.g. Troll Rapid Regeneration, Read Ley Line)

## CreateMacro checklist

- [ ] Body <= 255 chars; name <= 16 chars; unique name (numeric suffix on collision)
- [ ] `InCombatLockdown()` -> refuse with a clear message
- [ ] `#showtooltip` present (add it if missing)
- [ ] Icon `INV_Misc_QuestionMark` when the tooltip should drive the bar icon
- [ ] When created from a UI, the editable preview text is the source, not the raw template
- [ ] Character vs account macro slot chosen deliberately

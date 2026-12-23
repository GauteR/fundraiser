---
name: wow-addon-code-review
description: >-
  Code review for World of Warcraft Forever addons. Writes a short markdown
  report with severity, file references and a re-review loop, and checks
  Forever-specific pitfalls (TOC order, SavedVariables, combat lockdown,
  macros, packaging). Use for code review, PR review or after commits in an
  addon project.
---

# WoW Forever addon code review

Self-contained: needs only the addon repo being reviewed.

## Output

1. Write the report to a `reports/` folder in the addon repo being reviewed. Make sure `reports/` is gitignored; never commit reports.
2. File name: `code-review-YYYY-MM-DD-<topic>.md`
3. Re-review: same topic with `-r2`, `-r3`, ...
4. Keep it **short** (about one page). No nice-to-have list.

## Report template

```markdown
# Code review — <topic>

- **Branch:** ...
- **Scope:** files/changes reviewed
- **Date:** YYYY-MM-DD

## Findings

### Critical
- `path/File.lua:42` — ...

### Major
- ...

### Minor
- ...

## Notes
- Short context (optional)

## Verdict
- ... (required from r2 onwards)
```

Severity:

- **Critical** — load failure, data loss, combat taint, broken `CreateMacro`, security (tokens/secrets in the repo)
- **Major** — wrong filter/locale/config wiring, missing feature flag where the project requires one, TOC order that breaks init
- **Minor** — naming, small UI glitches, doc drift

## Forever checklist

- [ ] `## Interface:` matches the Forever build line (e.g. `16001`), not a Classic `115xx` value
- [ ] TOC load order: Config -> Locale -> data -> Core -> UI
- [ ] SavedVariables hold user values only, validated on load; flags and constants live in `Config`; critical logic has a Lua fallback when SV is missing
- [ ] Feature flag (`Config.ENABLED` or similar) is respected; disabling removes slash/UI after `/reload`
- [ ] `InCombatLockdown()` checked wherever macros or secure UI change
- [ ] User-facing strings go through locale lookup, not hardcoded
- [ ] ASCII-only UI text (Forever fonts often lack Unicode glyphs such as arrows or em dashes)
- [ ] Macro body/name limits (255 / 16) where relevant
- [ ] `#showtooltip` and the `?` icon (`INV_Misc_QuestionMark`) used with `CreateMacro`
- [ ] Method existence checks use `.`, not `:` (`Addon.Fn and ...`)
- [ ] No Classic-only or Retail-only API assumptions without a guard
- [ ] `.pkgmeta` ignores docs/tests/reports/scripts; `LICENSE` and the changelog are handled as intended
- [ ] No secrets (`.env`, API tokens) in the diff
- [ ] Pure Lua tests updated when logic changes
- [ ] SavedVariables global is **assigned** (`MyDB = Ensure(MyDB)`), not only built; read the saved `WTF` file once to confirm it is not `nil`
- [ ] Event names verified for Forever (Retail names such as `GUILD_BANK_UPDATE` raise a Lua error); unverified names go through `pcall(frame.RegisterEvent, ...)`
- [ ] No snapshot of bags/bank at logout or on an unreadable read (0 slots keeps the old data)
- [ ] Hooks on Blizzard frames use the Forever structure, not retail/classic assumptions; text is not appended to truncating labels; coordination with other addons' anchors (see `wow-addon-ui/forever-api-notes.md`)
- [ ] No debug/trace subcommands or print-on-load left behind

## After findings

1. Address Critical/Major/Minor findings.
2. Update affected documentation (README / docs) after the review round.
3. Re-review until no Critical/Major/Minor findings remain.
4. Do not commit the report file.

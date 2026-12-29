---
name: wow-addon-scaffold
description: >-
  Scaffolds a new World of Warcraft Forever addon (Interface 16001) with a
  nested repo layout, TOC, Config feature flag, Core, Locale, .pkgmeta,
  .luarc.json, pure Lua tests, publish/release scripts and required project
  docs. Use for a new addon, a new module structure, or when asked to
  create/start a Forever addon.
---

# WoW Forever addon scaffold

Self-contained: everything needed to create a new addon is below. Existing addons (e.g. `snippets`) are examples, not templates: scaffold what this addon needs, not everything the first one had.

## Choose a profile

| Profile | For | Includes | Drops |
| --- | --- | --- | --- |
| **Full** | An addon players use directly (slash command, window, options) | Everything below | Nothing |
| **Library** | A shared dependency with no user-facing surface (e.g. a UI toolkit) | Nested folder + TOC, `Config.lua` (`ENABLED`, `VERSION`, feature flags), a namespace file, modules, `.pkgmeta`, `.luarc.json`, `tests/`, `scripts/publish-local.*`, `README.md`, `docs/GLOSSARY.md`, `CHANGELOG.md`, `LICENSE`, and an API doc (e.g. `docs/API.md`) | Slash command, `Locale/`, Options page, `docs/CURSEFORGE.md` and the release scripts until the first release |

Fixed for every profile: MIT `LICENSE`, `README.md`, `CHANGELOG.md`, `docs/GLOSSARY.md`, the nested addon folder with a TOC, `.pkgmeta`, pure-Lua tests and `publish-local`. Sections below marked *(full)* apply to the full profile only. Ask for the profile when it is not obvious; state it in the PR.

## Before you start

1. Confirm the addon name (lowercase folder, e.g. `myaddon`), display title, profile, copyright holder and (full profile) slash command.
2. Create the work in an isolated git worktree/branch if the workspace uses that convention.

## Target structure (full profile; see "Choose a profile" for what a library drops)

```
<addon>/                      # VCS root of the project
  <addon>/                    # Copied to Interface\AddOns
    <addon>.toc
    Config.lua
    Locale/enUS.lua
    Core.lua
    UI/                       # as needed
  docs/
    RELEASE.md                # packager / dry-run / tokens
    CURSEFORGE.md             # store description (text below ---)
    GLOSSARY.md               # addon-specific terms
  scripts/publish-local.sh    # + .ps1 mirror
  scripts/release.sh          # + .ps1 mirror (tests + packager)
  .release/release.sh         # vendored BigWigsMods/packager (pin a version)
  .release/.env.example       # CF/Wago tokens (never commit .env)
  tests/
  .pkgmeta
  .luarc.json
  README.md                   # purpose, install, usage, config, release, tests
  LICENSE                     # MIT, Copyright (c) <year> <holder>
  CHANGELOG.md                # Keep a Changelog; starts with ## [Unreleased]
  reports/                    # gitignored; code reviews
```

## TOC

```
## Interface: 16001
## Title: Display Name
## Notes: ...
## Author: ...
## Version: @project-version@
## DefaultState: enabled

Config.lua
Locale/enUS.lua
Core.lua
```

- Load order: **Config -> Locale -> (DB/Data) -> Core -> UI**.
- `## SavedVariables` is allowed for user settings and state; flags and constants stay in `Config`, and critical logic gets a Lua fallback for missing SV. **Assign the global** in the init code (`MyDB = Ensure(MyDB)`); a table that is built but not assigned saves as `nil`. Account-wide SV: key per-character data `Name-Realm`.
- Add `X-Curse-Project-ID` / `X-Wago-ID` only once the projects exist.

## Config

```lua
MyAddon = MyAddon or {}

MyAddon.Config = {
  ENABLED = true,  -- feature flag: false = no slash/UI
  ADDON_NAME = "MyAddon",
  VERSION = "0.1.0",
  SLASH_COMMAND = "/myaddon",  -- full profile only
}
```

Flags and constants live in Lua; user values may live in SavedVariables. Put new functionality behind its own flag where natural.

## Core minimum

- `MyAddon = MyAddon or {}` (a library exposes its public API on this global and documents it)
- *(full)* Slash: `SLASH_MYADDON1 = Config.SLASH_COMMAND` + `SlashCmdList`; register only when `Config.ENABLED`
- `PLAYER_LOGIN` (or equivalent) for init that needs units/API
- Chat output via `DEFAULT_CHAT_FRAME:AddMessage` with a locale prefix
- Respect `InCombatLockdown()` before touching macros or secure UI

## Locale *(full)*

A library with no user-facing text skips this. If it ever shows text, add it then.

- Strings in `Locale/enUS.lua` (`MyAddon.L = { ... }`), keys `UPPER_SNAKE`
- `function MyAddon:T(key, ...)` with `string.format` when arguments are given
- ASCII only in UI text (`->`, `-`); Forever fonts often lack Unicode glyphs

## Options (Settings -> AddOns) *(full)*

Build the Options page with the `wow-addon-ui` skill: a Blizzard-Settings-style canvas page (scroll, sections, rows, tooltips), not a bare "about" panel. Load that skill when you reach this step.

## .pkgmeta

```yaml
package-as: <addon>

move-folders:
  <addon>/<addon>: <addon>

manual-changelog: CHANGELOG.md

ignore:
  - docs
  - tests
  - reports
  - scripts
  - README.md
  - .luarc.json
  - .github
  - CHANGELOG.md

enable-nolib-creation: no
```

## .luarc.json

- Runtime Lua 5.1
- Whitelist the WoW globals the project uses (`CreateFrame`, `DEFAULT_CHAT_FRAME`, ...) plus the addon global

## Tests

- Pure Lua: `dofile` Config/logic without the WoW client, run with `lua tests/<file>.lua`
- Isolate client API behind an injectable adapter/stub so logic is testable
- Round floats explicitly (`math.floor`) before `string.format("%x"/"%d", ...)` — works in WoW's Lua 5.1 but fails in newer local Lua
- Hook tests into publish and release unless a skip flag is passed

## Required project docs

- `README.md` — purpose, install, usage, config, docs table, publish/release, tests; ends with `## License` pointing at `LICENSE`
- `docs/CURSEFORGE.md` — only when published to CurseForge/Wago: HTML comment with paste instructions, then `---`, then the store markdown
- `docs/GLOSSARY.md` — addon-specific terms only (see below); linked from the README docs table
- `LICENSE` — standard MIT text, `Copyright (c) <year> <holder>`; never put it in `.pkgmeta` `ignore`
- `CHANGELOG.md` — Keep a Changelog with `## [Unreleased]`; the CurseForge webhook reads it from the repo root
- Addon-facing docs in English

## Glossary (`docs/GLOSSARY.md`)

Create it at scaffold time and keep it current as the addon grows (add terms in the same change that introduces them).

- Title `# Glossary — <Addon Name>`, one scope line (Forever, `Interface: 16001`), then `---` separated sections, each a `| Term | Meaning |` table
- Addon-specific terms only; skip generic WoW/Forever terms unless the addon uses them in a specific way
- Suggested sections (drop the ones that don't apply): Domain concepts, Modules and files, Config feature flags, Slash commands, UI windows, Saved data / persistence, Data files and how they are generated, Sync/message protocol, Tests and scripts
- Derive entries from the source (Config flags, module header comments, slash handlers, data files); mark anything not confirmed in game as **Unverified**
- Use synthetic names in examples (no real player, guild or patron data)
- Add a row for it in the README docs table

## Publish and release scripts

Behavior of `publish-local`, the release wrappers, tagging and tokens is defined in the `wow-addon-publish-release` skill; load it and create the scripts to that spec. A library profile creates only `publish-local` at scaffold time and adds the release scripts, `.release/`, `docs/RELEASE.md` and `docs/CURSEFORGE.md` before its first release. Scaffold-only requirements:

- Create both `.sh` and `.ps1` for publish-local and release (Git Bash is the primary Windows shell; `.sh` is not optional).
- Vendor `.release/release.sh` from BigWigsMods/packager (pin a version, e.g. v2.7.0) + `.env.example`.
- Set the execute bit: `git update-index --chmod=+x scripts/publish-local.sh scripts/release.sh`.
- Write `docs/RELEASE.md`: dry-run, tagging, `gh` GitHub Release, token setup.

## After scaffold

- Verify the docs required by the profile exist (README, GLOSSARY, LICENSE, CHANGELOG; CURSEFORGE when published)
- Add the new repo to any parent index/README that lists addons
- Run the tests (and a dry-run release once release scripts exist)

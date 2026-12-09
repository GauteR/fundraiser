# Fundraiser

A fundraiser addon to help your guild fund its in-game events on **World of Warcraft: Forever**.

Officers publish a shared campaign (name, goal). Members see a centered popup at login and at the guild bank asking them to donate gold to the **guild vault**. The **ledger** records guild vault gold deposits and meshes across every installed client; officers view it in the UI (not encrypted).

| | |
| --- | --- |
| Interface | `16001` (Forever / build line 1.60.x) |
| Slash command | `/fundraiser` |
| Language | English (UI and docs) |
| Version | From git tag via `@project-version@` in TOC (see [`docs/RELEASE.md`](docs/RELEASE.md)) |

## Features

- Feature flags in [`fundraiser/Config.lua`](fundraiser/Config.lua): `ENABLED`, `COMM`, `RESET_SYNC`, `FORCE_SYNC`, `REMINDER`, `BACKUP_ONLY_OPTION`, `ADMIN_UI`, `END_EVENT`, `LEDGER`, `LOGIN_RESYNC`, `AUDIT`, `LEDGER_CRUD`, `LEDGER_AUTO_REFRESH`, `GUILDBANK`, `DEBUG`
- Officer-published event: name, required fundraising goal (gold), optional goal note. Guild only: there is no donation-target character.
- **Guild bank donations**: your own gold deposits to the guild vault are recorded in the ledger automatically (`GUILDBANK`), even with **Only backup** on. Officers can add deposits from players without the addon with **Import money log** (Add donation page, guild bank open), and add other donations by hand.
- **Donation popup**: centered, transparent, with icons and large fonts. Shown after login and when you open the guild bank during an active event, with what remains until the goal and what you have donated, plus a silly title for how much you have given at the bottom; click to dismiss. The more you have given (share of the goal: under 1% every 24 hours, under 5% every 3rd, under 10% every 10th, from 10% never), the rarer it gets. **Only backup** (Options or `/fundraiser backup`) turns it off.
- Thin guild sync (`HELLO` / `EVENT` / `LEDGER` / `DIGEST` / `RESET`), see [`docs/SYNC.md`](docs/SYNC.md)
- Publishing a new event archives the previous event + ledger locally and clears the active ledger
- Ending an event (`END_EVENT`): Minus on the event card archives the campaign, clears active event+ledger, and broadcasts `RESET campaign` to the guild (no replacement event)
- Options -> AddOns -> Fundraiser: status, online installs (name / status / version), global min admin rank; admin **Danger zone** (local clears + **Broadcast reset**)
- One window with a left menu (Home / Ledger / Settings) and top-bar buttons (+ new event, - end event, refresh) and a logo band; `/fundraiser ledger` opens the ledger page: scrollable ledger of the active event with archived campaigns as one summary line each; **Set MOTD** (left menu) posts raised/goal and the top contributor to the guild message (confirmation, needs MOTD permission)
- Pure Lua unit tests (Given / When / Then scenarios)

Rows saved by older versions (mail and auction sales to a donation target) stay readable in the ledger. Mail, auction, vendor and the Target page were removed.

## Install

1. Copy the `fundraiser` folder into your Forever AddOns directory, for example:

   `World of Warcraft\_forever_\Interface\AddOns\fundraiser`

2. Restart the client, or log out and back in.
3. Enable **Fundraiser** on the character addon list if it is disabled.
4. Type `/fundraiser` in chat.

Local publish: `./scripts/publish-local.sh` or `scripts/publish-local.ps1`, then `/reload`.

### Solo debug (no other guild clients)

With `Config.DEBUG = true`:

```
/fundraiser debug help
/fundraiser debug seed
/fundraiser debug hello DebugMember
/fundraiser debug event 0
/fundraiser debug ledger DebugDonor 50000 gift
/fundraiser debug reminder     (preview the popup)
/fundraiser debug dismiss
/fundraiser debug presence
/fundraiser debug access
/fundraiser debug member
/fundraiser debug officer
/fundraiser debug asrank 9
/fundraiser debug asrank clear
```

## Usage

1. Set **Defaults** under Settings -> AddOns -> Fundraiser (or **Settings** in the left menu): the global min admin rank (rank index <= this may manage).
2. Officers: `/fundraiser` opens the admin status dashboard (event, progress toward goal, ledger status, bar chart of the amount donated by each donor, with initials and the full name and amount on hover). Press **New event** (+), fill fields including **Goal (gold)** (required) -> **Publish event**. Press **End event** (-) to archive and clear the active campaign for the guild without a replacement. Members get a chat refusal if they open `/fundraiser`.
3. Members: donate gold to the guild vault. It is recorded for you; the popup shows your total.
4. Officers after a donation drive: open the guild bank, then **Add donation** -> **Import money log** to add deposits from members without the addon.

Close windows with the X in the title bar or Escape (`UISpecialFrames`). The minimap button (drag to move; `MINIMAP_BUTTON`) opens and closes the window.

### Options (Settings -> AddOns -> Fundraiser)

| Control | Meaning |
| --- | --- |
| Help | Short pitch: fund guild events |
| Only backup | Checkbox above Status (saved at once): no popup; shown as Only backup in Online installs. Same switch: `/fundraiser backup [on\|off\|status]` (no argument toggles) |
| Status | Settings-style rows: addon enabled, guild, active event, admin access, installed count |
| Online installs | Scrollable table (name / status / version from HELLO) |
| Defaults | Min admin rank; Apply saves to `FundraiserDB.settings`. Admins only (read-only for others; `Config.DEFAULTS_ADMIN_ONLY`) |
| Danger zone (admin) | Local reset/clear actions; **Broadcast reset** sends guild `RESET\|all` (requires `COMM` + `RESET_SYNC`, rank-gated on receive). Also **Sync campaign** (requires `COMM` + `FORCE_SYNC`). Hidden without admin access |
| Open Fundraiser | Shown only when your rank may manage fundraisers |

Defaults are stored in `FundraiserDB.settings` and overlaid onto `Config` at load. Forever may not restore SavedVariables after a cold start: re-apply in Options if needed; guild peers refill the ledger. `DEBUG` stays in `Config.lua` only.

## Configuration

Edit [`fundraiser/Config.lua`](fundraiser/Config.lua) for feature flags and compile-time defaults (Options can override the rank at runtime via SavedVariables):

| Setting | Default | Meaning |
| --- | --- | --- |
| `ENABLED` | `true` | Master feature flag |
| `COMM` | `true` | Guild addon messages |
| `RESET_SYNC` | `true` | Accept/send officer `RESET` wipe messages |
| `FORCE_SYNC` | `true` | Officer **Sync campaign** button and `/fundraiser sync` (re-send event + ledger to online peers; 30 s cooldown) |
| `REMINDER` | `true` | Donation popup (login and guild bank) |
| `BACKUP_ONLY_OPTION` | `true` | Options **Only backup** row; sends the flag in HELLO (`false` = hidden, ignored) |
| `BACKUP_ONLY_DEFAULT` | `false` | File default for Only backup when SavedVariables are not restored |
| `ADMIN_UI` | `true` | Main window |
| `FLAT_UI` | `true` | Flat dark window with a title bar (`false` = Blizzard frame template) |
| `MINIMAP_BUTTON` | `true` | Minimap button that toggles the window (position saved in SavedVariables) |
| `LEDGER` | `true` | Ledger recording + officer ledger UI |
| `LOGIN_RESYNC` | `true` | Keep asking the guild for the campaign + ledger after login (retries at 15 s / 45 s even with a campaign) |
| `AUDIT` / `AUDIT_MAX` | `true` / `500` | Local audit log page (campaigns, resets, settings, sync, MOTD; not ledger rows) |
| `LEDGER_CRUD` | `true` | Officer **Edit** / **Delete** of a selected ledger row (needs `LEDGER`) |
| `LEDGER_AUTO_REFRESH` | `true` | Redraw the open ledger page when a row arrives |
| `GUILDBANK` | `true` | Record your own guild vault gold deposits (needs `LEDGER`) |
| `LEADERBOARD_EXCLUDED_RANK` | `0` | Donations from this guild rank index (0 = Guild Master) count towards the total but not as top contributor; `nil` counts everyone |
| `DEBUG` | `true` | Solo sim: `/fundraiser debug ...` (not in Options) |
| `REMINDER_BASE_INTERVAL` | `86400` | Base popup interval in seconds (fixed; gets rarer with the donor's share of the goal) |
| `DEFAULT_MIN_ADMIN_RANK` | `99` | Global admin gate: rank <= this (Options overlay). 99 = everyone is admin until an officer lowers it |
| `PRESENCE_STALE` | `600` | HELLO freshness for install presence |
| `SLASH_COMMAND` | `"/fundraiser"` | Slash command |

After changing `Config.lua` flags, `/reload`.

The guild bank API names are unverified on Forever; see [`MEMORIES.md`](../MEMORIES.md) in the parent repo.

## Docs

| Doc | Topic |
| --- | --- |
| [`docs/SYNC.md`](docs/SYNC.md) | Thin sync, ledger merge, trust model |
| [`docs/GLOSSARY.md`](docs/GLOSSARY.md) | Addon terms: domain, modules, flags, protocol |
| [`docs/CURSEFORGE.md`](docs/CURSEFORGE.md) | Store description |
| [`docs/RELEASE.md`](docs/RELEASE.md) | Packager / GitHub Release |

## Tests

Pure Lua scenarios use **Given / When / Then** comments (no WoW client). Run every `tests/test_*.lua`, for example:

```bash
lua tests/test_domain.lua
lua tests/test_guildbank_kind.lua
lua tests/test_guildbank_record.lua
lua tests/test_guildbank_import.lua
lua tests/test_popup_frequency.lua
```

## License

[MIT](LICENSE) © 2026 GauteR

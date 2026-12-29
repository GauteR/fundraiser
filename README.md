ï»¿# Fundraiser

Helps your guild raise gold for its events in **World of Warcraft: Forever**. Officers set a goal, members donate gold to the guild bank, and every install keeps a shared record of who gave what.

## What it does

- **One campaign for the whole guild**: an officer sets a name and a gold goal. Everyone with the addon gets it.
- **Donations count by themselves**: when you deposit gold in the guild bank, it is added to the ledger and shared with the guild.
- **A friendly reminder**: a popup shows how much is left and how much you have given. The more you give, the less often it shows.
- **Donor titles**: you earn a silly title as your share of the goal grows. It shows in the popup and on player tooltips.
- **Officer tools**: a progress dashboard, the full ledger, manual donations, guild bank log import and a one-click guild message.

## Install

1. Copy the `fundraiser` folder into your Forever AddOns folder, for example `World of Warcraft\_forever_\Interface\AddOns\fundraiser`.
2. Restart the game, or log out and back in. After later updates, `/reload` is enough.
3. Enable **Fundraiser** in the character addon list if it is off.

**Blazon** is required: install it from CurseForge (it is a separate addon) before you enable Fundraiser. The more guild members run Fundraiser, the better the ledger stays in sync.

## For members

- **Donate**: put gold in the guild bank. That's it. The addon records your deposit and tells the guild.
- **The popup** appears after you log in and when you open the guild bank, while a campaign is running. It shows what is left of the goal, what you have given and your title. Click it to close it.
- **How often**: by default once a day. Once you have given 1% of the goal it shows every 3 days, from 5% every 10 days, and from 10% not at all.
- **Turn it off**: tick **Disable notifications** under **Esc â†’ Options â†’ AddOns â†’ Fundraiser**, or type `/fundraiser backup`. Your donations still count, and officers see you as a backup install.
- **Your title** shows at the end of the guild line when someone hovers you. You always see your own; officers see everyone's.

| Command | What it does |
| --- | --- |
| `/fundraiser backup` | Turns notifications off or on (toggles). |
| `/fundraiser backup on` / `off` | Turns "only backup" on (no popup) or off. |
| `/fundraiser backup status` | Shows whether notifications are on. |
| `/fundraiser status` | Shows whether the addon is enabled. |

## For officers

Who counts as an officer is set by the **minimum admin rank** (0 = Guild Master, 1 = the rank below, and so on). Out of the box it is 99, so everyone can set the addon up. Lower it in Settings once your officers are in place.

Open the window with `/fundraiser` or the minimap button (drag it to move it). Members who try get a short "your rank cannot manage fundraisers" message.

### The window

The left menu has:

- **Home**: the active campaign, progress towards the goal, and a bar chart of how much each donor gave (hover a bar for the full name and amount).
- **Ledger**: every donation of this campaign, with older campaigns as one summary line each. **Add** records a donation made outside the guild bank (for example gold traded in person). Select a row to **Edit** or **Delete** it; only hand-added rows can be edited. Changes are shared with the guild.
- **Audit log**: a local record of campaigns, resets, settings changes, syncs and MOTD updates on this character. **Clear log** empties it.
- **Advanced**: guild bank tools. Open the guild bank first.
  - **Import money log** adds deposits from members who don't run the addon. Deposits already in the ledger are skipped.
  - **Remove duplicates** cleans up guild bank rows that older versions imported twice. You confirm before anything is removed.
  - **Reconcile** compares the ledger with the money log and the bank balance. It only reads; it changes nothing.
- **Set MOTD**: posts the total raised, the goal and the top donor to the guild message of the day. You confirm first, and you need permission to edit the MOTD.
- **Settings**: opens the Options page.

The buttons in the top bar:

- **+** starts a new campaign: name, goal in gold (required) and an optional note, then **Publish event**. The old campaign and its ledger are archived first.
- **âˆ’** ends the active campaign without starting a new one. It is archived and cleared for the whole guild.
- **Refresh** reloads the current page.

### Options page

**Esc â†’ Options â†’ AddOns â†’ Fundraiser** shows:

- **Disable notifications**: the member switch described above.
- **Status**: addon on or off, your guild, the active campaign, whether you have admin access, and how many online members have the addon.
- **Online installs**: each online guild member with their install status and version.
- **Defaults**: the minimum admin rank. Only admins can change it; **Apply** saves it.
- **Open Fundraiser**: shown when your rank may manage fundraisers.
- **Danger zone** (admins only): local clean-ups (**Reset all data**, **Clear presence**, **Clear ledger**, **Clear event**), **Broadcast reset** to tell online members to wipe their data, and **Sync campaign** to re-send the campaign and ledger to online members.

| Command | What it does |
| --- | --- |
| `/fundraiser` | Opens or closes the window. |
| `/fundraiser ledger` | Opens or closes the Ledger page. |
| `/fundraiser sync` | Re-sends the campaign and ledger to online members (same as **Sync campaign**; short cooldown). |

The guild bank and money-log functions are not confirmed on every Forever build yet. If import says the client does not expose the money log, add those donations by hand.

## Settings

Edit `fundraiser/Config.lua`, then `/reload`. Most are feature switches; leave them on unless you are testing.

| Setting | Default | What it does |
| --- | --- | --- |
| `ENABLED` | `true` | Master switch: commands, window, sync and popup. |
| `COMM` | `true` | Send and receive guild addon messages. |
| `RESET_SYNC` | `true` | Allow officers to broadcast and receive resets. |
| `FORCE_SYNC` | `true` | **Sync campaign** button and `/fundraiser sync`. |
| `REMINDER` | `true` | The donation popup. |
| `TOOLTIP_TITLE` | `true` | Donor titles on guild members' tooltips. |
| `BACKUP_ONLY_OPTION` | `true` | The **Disable notifications** switch. `false` hides it and ignores the saved choice. |
| `BACKUP_ONLY_DEFAULT` | `false` | Starting value of that switch before you change it. |
| `DEFAULTS_ADMIN_ONLY` | `true` | Only admins can change the Defaults in Options. |
| `ADMIN_UI` | `true` | The officer window. |
| `MINIMAP_BUTTON` | `true` | The minimap button. |
| `END_EVENT` | `true` | The **âˆ’** (end campaign) button. |
| `LEDGER` | `true` | Record donations and show the ledger. |
| `LEDGER_CRUD` | `true` | **Edit** and **Delete** on ledger rows. |
| `LEDGER_AUTO_REFRESH` | `true` | Redraw the open Ledger page when a new row arrives. |
| `GUILDBANK` | `true` | Record your own guild bank gold deposits. |
| `CLEANUP_ENABLED` | `true` | The **Remove duplicates** button. |
| `LOGIN_RESYNC` | `true` | Keep asking the guild for the campaign and ledger for a while after login. |
| `AUDIT` | `true` | The Audit log page. |
| `AUDIT_MAX` | `500` | Most audit entries kept. |
| `LEADERBOARD_EXCLUDED_RANK` | `0` | Donations from this rank (0 = Guild Master) count towards the total but not as top donor. `nil` counts everyone. |
| `REMINDER_BASE_INTERVAL` | `86400` | Base popup interval in seconds (one day). |
| `REMINDER_REQUIRE_GUILD_MATCH` | `true` | Only show the popup on characters in the campaign's guild. |
| `SYNC_REQUIRE_GUILD_MATCH` | `true` | Only sync with the guild the stored campaign belongs to. |
| `DEFAULT_MIN_ADMIN_RANK` | `99` | Starting minimum admin rank. Options can change it. |
| `PRESENCE_STALE` | `600` | Seconds before an install counts as stale in Online installs. |
| `DEBUG` | `true` | Solo test commands, see [`docs/DEVELOPMENT.md`](docs/DEVELOPMENT.md). |
| `COMM_PREFIX` | `"Fundraiser"` | Addon message prefix. |
| `SAVED_VARIABLE` | `"FundraiserDB"` | Name of the saved data table. |
| `ADDON_NAME` | `"Fundraiser"` | Name of the Options page. |
| `SLASH_COMMAND` | `"/fundraiser"` | The slash command to register. |
| `VERSION` | `"1.3.1"` | Version shown in Options and sent to the guild. The packaged TOC gets its version from `@project-version@`. |

Your campaign, ledger, settings, audit log and minimap position are saved in the `FundraiserDB` SavedVariables. Settings you change in Options (the admin rank and Disable notifications) override the `Config.lua` defaults.

## Development

### Tests

Pure Lua tests written as Given / When / Then scenarios; no game client needed. You need `lua` on your PATH. From the repo root:

```bash
for f in tests/test_*.lua; do lua "$f"; done
```

The UI tests load [Blazon](https://github.com/GauteR/blazon). They find it next to this repo (`../blazon/blazon`) or through the `BLAZON_PATH` environment variable (the Blazon addon folder).

### Install locally

```bash
./scripts/publish-local.sh
```

```powershell
.\scripts\publish-local.ps1
```

This copies the addon into your Forever AddOns folder (install Blazon there too; the script warns when it is missing). Override the target with `--destination` / `-Destination`, the `FUNDRAISER_FOREVER_ADDONS` environment variable, or `scripts/forever-addons.path`. Then `/reload` in game.

### Debugging alone

With `DEBUG` on, `/fundraiser debug ...` fakes guild messages, ranks and the popup so you can test without other players. The full list is in [`docs/DEVELOPMENT.md`](docs/DEVELOPMENT.md).

### Release

```bash
./scripts/release.sh --dry-run
```

```powershell
.\scripts\release.ps1 -DryRun
```

See [`docs/RELEASE.md`](docs/RELEASE.md).

### Docs

| Doc | Contents |
| --- | --- |
| [`docs/DEVELOPMENT.md`](docs/DEVELOPMENT.md) | Solo debug commands |
| [`docs/SYNC.md`](docs/SYNC.md) | Guild sync, ledger merge and trust model |
| [`docs/GLOSSARY.md`](docs/GLOSSARY.md) | Addon-specific terms |
| [`docs/RELEASE.md`](docs/RELEASE.md) | Packaging and release to CurseForge / GitHub |
| [`docs/CURSEFORGE.md`](docs/CURSEFORGE.md) | Store description for CurseForge / Wago |
| [`CHANGELOG.md`](CHANGELOG.md) | Release history |

## License

[MIT](LICENSE) Â© 2026 GauteR

# Fundraiser — development notes

## Solo debug commands

With `Config.DEBUG = true` (the default in `fundraiser/Config.lua`) you can test sync, the popup and rank gates alone, without other guild members online. The commands fake guild messages locally; nothing is sent to the guild.

| Command | What it does |
| --- | --- |
| `/fundraiser debug` or `debug help` | Lists the debug commands. |
| `/fundraiser debug seed` | Creates a local test campaign ("Debug Tabard Fund", goal 10 gold). |
| `/fundraiser debug hello [Name] [guid]` | Fakes a `HELLO` from another install (default `DebugMember`). |
| `/fundraiser debug event [rank]` | Fakes an `EVENT` from a sender of that rank (default 0), with a bumped revision. Seeds a campaign first if none exists. |
| `/fundraiser debug ledger [Name] [copper] [detail]` | Fakes a `LEDGER` row (manual kind). Defaults: you, 12345 copper, `debug`. Seeds a campaign if needed. |
| `/fundraiser debug donate ...` | Same as `debug ledger`. |
| `/fundraiser debug digest` | Fakes a `DIGEST` that matches your current ledger. |
| `/fundraiser debug reminder` | Shows the donation popup for the active campaign with your real amounts. |
| `/fundraiser debug dismiss` | Dismisses the popup for the active campaign, as a click would. |
| `/fundraiser debug tooltip` | Prints the donor-title tooltip state: installed hooks, the `TOOLTIP_TITLE` flag, the campaign, and the result of the last hovered player. |
| `/fundraiser debug presence` | Lists the installs this client has heard from. |
| `/fundraiser debug asrank <n>` | Pretends your guild rank index is `n`. |
| `/fundraiser debug asrank clear` (or `reset`, or no value) | Removes the rank override. |
| `/fundraiser debug member` | Seeds a campaign, sets rank 9 and tries to open the window (should be refused). |
| `/fundraiser debug officer` | Sets rank 0. |
| `/fundraiser debug access` | Prints your rank and whether you may manage fundraisers and open the window. |

## Sync protocol

The guild messages (`HELLO`, `EVENT`, `LEDGER`, `DIGEST`, `RESET`), ledger merge and trust model are described in [`SYNC.md`](SYNC.md).

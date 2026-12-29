# Glossary â€” Fundraiser

Addon-specific terms for Fundraiser. Scope: **World of Warcraft: Forever** (`Interface: 16001`). Generic WoW/Forever terms live in the parent collection glossary.

Sources: [`README.md`](../README.md), [`docs/SYNC.md`](SYNC.md), `fundraiser/Config.lua`, and the modules under `fundraiser/`.

---

## Domain concepts

| Term | Meaning |
| --- | --- |
| **Event** (campaign) | Officer-authored fundraiser snapshot: name, donation target, goal, optional goal note, per-event reminder interval, revision. `Domain/Event.lua`. |
| **Donation target** | The dedicated alt that receives donation mail and posts auctions. Named **First Last**. Only this character writes mail/AH ledger rows. |
| **Goal** / **goalCopper** | Required fundraising target in gold in the UI, stored and sent in copper. The free-text goal is an optional note. |
| **Officer** | A guild member whose rank index is `<=` the global min admin rank. May publish/end events and see the ledger. |
| **Member** | Any other guild member with the addon. Sees the mailbox reminder; stores and relays the ledger but cannot view it. |
| **Min admin rank** | Global rank gate (`DEFAULT_MIN_ADMIN_RANK`, overlaid from Options). Lower index = more privilege; 0 = Guild Master. `Domain/Rank.lua`. |
| **Reminder** | Mailbox popup asking members to mail the target. Shown again once the event interval has passed since the last dismissal (`Domain/Reminder.lua`). |
| **Reminder interval** | Seconds between reminders. Default `DEFAULT_REMINDER_INTERVAL`; an event may override it. |
| **Only backup** | Personal choice to suppress the reminder while keeping the addon for sync/backup. Shown to officers in Online installs; sent as a trailing `1` on `HELLO`. |
| **Publish** | Officer action that sets a new active event. Archives the previous event and ledger locally and clears the active ledger. |
| **End event** | Officer action (`END_EVENT`): archives the campaign, clears active event and ledger, and broadcasts `RESET campaign`. No replacement event. |
| **Archive** | Capped local history of replaced or ended events (`FundraiserDB.archives`). Ended campaign ids are rejected if an `EVENT` tries to revive them. |
| **Top contributor** | Donor with the highest total, shown in the MOTD text. A donor of rank `LEADERBOARD_EXCLUDED_RANK` counts toward the total but is not named. |
| **Set MOTD** | Left-menu action that posts raised/goal and the top contributor to the guild message of the day. Always confirmed; needs MOTD permission. |

---

## Ledger

| Term | Meaning |
| --- | --- |
| **Ledger** | List of income rows for the active event, kept on the donation target and replicated to all clients. `Domain/Ledger.lua`. |
| **Row** (entry) | One ledger record: `id`, `kind`, name, detail, event id, copper, `at`, plus `resetEpoch` on the wire. |
| **Row kind** | `mail` (incoming mail), `ah` (auction sale) or `manual` (hand-entered donation). |
| **Add donation** | Menu page for a manual donation; officers and the target may use it. |
| **Lot** | One donated item on one mail row, waiting to be sold: `{ id, key, name, qty, sold, copper }`. `Domain/ItemLots.lua`. |
| **Allocation** | A later sale's net proceeds are put on the oldest open row holding that item; sales of items nobody donated are ignored. |
| **Ledger merge** | Union by entry id. Same id: newer `at` wins, then higher copper. |
| **Ledger view** | View model for the Ledger page: active rows newest first, one summary per archive, top contributor, MOTD text. `Domain/LedgerView.lua`. |
| **UI gate** | `Roles.CanViewLedger` (target or officer). Hides data in the UI only; it is not encryption. |

---

## Target page

| Term | Meaning |
| --- | --- |
| **Target page** | Shell page for the donation target only. Scans bags and acts on one selected stack at a time. `UI/Target.lua`. |
| **Stack** | One bag stack row (`bag:slot` key) on the Target page. |
| **Auction / Vendor / Needs price** | The three lists stacks are grouped into, by sale advice (`ah`, `vendor`, anything else). `Domain/TargetView.lua`. |
| **Sale advice** | Per-stack recommendation: vendor total vs AH net (buyout minus `AH_CUT_FRACTION`, optionally minus the weighted deposit). Returns `ah`, `vendor` or `manual`. `Domain/SaleAdvice.lua`. |
| **Price source chain** | TSM, then Auctionator, then manual. `Adapters/Pricing.lua`. |
| **Min stack value** | Stacks worth less than this (`MIN_STACK_VALUE_COPPER`, or the saved personal value) stay listed but are left out of bulk actions. |
| **Skip** | Session-only exclusion of a stack from bulk actions. |
| **Ignored item** | Persistent per-item exclusion, keyed by item id. `Domain/TargetPrefs.lua`. |
| **Shared ignore list** | Guild-shared ignore layer, kept apart from the personal list. Last write wins by `at`; unignore is a tombstone (`removed = true`). `Domain/SharedIgnore.lua`. |
| **Post all / Sell all** | Confirmed bulk actions over a whole list. Run through the action queue. |
| **Action queue** | Steps through stacks one action at a time; a failed step stops it. AH posting runs one step per click. `Domain/ActionQueue.lua`. |
| **Dock** | The Target panel sits beside the auction house window while it is open (`TARGET_AUTO_DOCK`, frames from `TARGET_DOCK_ANCHORS`). |

---

## UI windows

| Term | Meaning |
| --- | --- |
| **Blazon** | Required library addon (`## Dependencies: blazon`) that draws the UI: windows, buttons and boxes styled with Tailwind-like classes. Fundraiser adds its palette in `UI/Lib/Theme.lua`. |
| **Shell window** | Main window: logo band, left menu, page content on the right. `UI/Window.lua`. |
| **Pages** | Status dashboard (default), New event form, Ledger, Target, Add donation, Settings. Access per page comes from `Domain/ShellPages.lua`. |
| **Admin status dashboard** | Home page: event, progress percent, ledger status, daily raised chart. View model in `Domain/AdminSummary.lua`. |
| **Ledger page** | Scrollable rows of the active event, then one summary line per archive. `UI/Ledger.lua`. Reads the local store only. |
| **Reminder panel** | Popup anchored beside the mailbox. `UI/Reminder.lua`. |
| **Options page** | Settings â†’ AddOns â†’ Fundraiser. Status, Online installs, Defaults, Danger zone. `UI/Options.lua`. |
| **Online installs** | Table of peers (name / status / version) built from `HELLO` presence, stale after `PRESENCE_STALE`. |
| **Danger zone** | Admin-only Options section: local clears and **Broadcast reset**. |
| **Auto-open** | Window opens itself on the Target page at a vendor, or on the Ledger beside the mailbox. `UI/WindowAutoOpen.lua`. |

---

## Modules and layering

| Term | Meaning |
| --- | --- |
| **Domain** | Pure Lua (no WoW API) rules and view models in `fundraiser/Domain/`. |
| **Application / UseCases** | Use cases with injected ports. `Application/UseCases.lua`. |
| **Adapters** | WoW API and I/O glue: `Store`, `Codec`, `ThinGuildSync`, `Roster`, `Pricing`, `BagAssist`, `Mail`, `Auction`, `AuctionPost`, `SaleRecorder`, `MailboxReminder`, `Debug`. |
| **Core** | Bootstrap: loads the store, registers the slash command, initialises adapters and UI. `Core.lua`. |
| **Roles** | Gate functions: `IsDonationTarget`, `CanManageFundraiser`, `CanViewLedger`, `CanAddManualDonation`, `CanWriteLedger`, `CanAcceptLedgerFrom`. Names are compared normalised (realm stripped, spaces collapsed). |
| **Codec** | Encodes/decodes pipe-separated, ASCII-safe sync payloads. `Adapters/Codec.lua`. |
| **Store** | Local cache over SavedVariables with cold-start tolerant defaults. `Adapters/Store.lua`. |
| **SaleRecorder** | Records Target-page vendor sales onto the donated item's row. |

---

## Config feature flags

| Term | Meaning |
| --- | --- |
| **ENABLED** | Master switch for slash, UI, sync and reminders. |
| **COMM** | Guild addon messages. |
| **RESET_SYNC** | Send/accept officer `RESET` wipes. |
| **REMINDER** | Mailbox reminder popup and mail dismiss. |
| **BACKUP_ONLY_OPTION** / **BACKUP_ONLY_DEFAULT** | Show the Only backup row (and send the flag) / file default when SavedVariables are not restored. |
| **DEFAULTS_ADMIN_ONLY** | Only admins edit Defaults in Options; others see them read-only. |
| **ADMIN_UI** / **END_EVENT** | Main window / End event action. |
| **LEDGER** / **LEDGER_AUTO_REFRESH** | Target logging and ledger UI / redraw the open page when a row arrives. |
| **LEDGER_AUTO_OPEN_MAILBOX** | Open the ledger beside the mailbox (ledger viewers). |
| **TARGET_UI** / **TARGET_PREFS** | Target page / saved ignore list and min stack value. |
| **TARGET_IGNORE_SYNC** | Share the ignore list over `IGNORE` messages. Default off; needs `TARGET_PREFS` and `COMM`. |
| **TARGET_AUTO_DOCK** / **TARGET_AUTO_OPEN_VENDOR** | Dock beside the AH / open the Target page at a vendor. |
| **AH_ASSIST** | AH and vendor actions from the Target page. |
| **AH_DEPOSIT_IN_ADVICE** / **AH_DEPOSIT_EXPIRY_WEIGHTING** | Subtract the deposit in advice / count only deposit Ã— expiry chance (`1 âˆ’ TSM sale rate`, else `AH_EXPIRY_CHANCE`). |
| **PROFIT_THRESHOLD_ENABLED** | Subtract an optional `row.costBasis` before applying the min stack value. Off by default. |
| **DEBUG** | Solo simulation via `/fundraiser debug â€¦`. Config only, not in Options. |

---

## Slash commands

| Term | Meaning |
| --- | --- |
| **`/fundraiser`** | Toggles the main window (members get a chat refusal). `SLASH_COMMAND`. |
| **`/fundraiser status`** | Prints status to chat. |
| **`/fundraiser ledger`** | Toggles the Ledger page. |
| **`/fundraiser target`** | Toggles the Target page (donation target only). |
| **`/fundraiser backup [on\|off\|status]`** | Sets or shows Only backup; no argument toggles. |
| **`/fundraiser debug â€¦`** | Debug helpers such as `seed`, `hello`, `event`, `ledger`, `reminder`, `member`, `officer`, `asrank`. Needs `DEBUG`. |

---

## Saved data

| Term | Meaning |
| --- | --- |
| **FundraiserDB** | The SavedVariables global (`SAVED_VARIABLE`). Forever may not restore it after a cold start, so it is a cache. |
| **`settings`** | Options overlays (default reminder interval, min admin rank, Only backup, share ignore), applied onto `Config` at load. |
| **`target`** | Personal Target page prefs: ignored items and min stack value. |
| **`sharedIgnore`** | Guild-shared ignore layer; refilled by peers after a cold start. |
| **`archives`** / **`presence`** | Archived events / last `HELLO` per peer. |
| **`resetEpoch`** | Monotonic counter bumped on wipes. |
| **ConfigFileDefaults** | Snapshot of file defaults used by Options reset. |

---

## Sync protocol

| Term | Meaning |
| --- | --- |
| **Thin guild sync** | Hidden guild addon-message channel. Prefix `Fundraiser` (`COMM_PREFIX`), `PROTOCOL = "1"`. `Adapters/ThinGuildSync.lua`. |
| **Ledger mesh** | Every client stores and relays ledger rows, so officers need not be online. |
| **`HELLO`** | Presence; carries version, guid, `resetEpoch`, optional Only backup flag. A peer with rows may reply with a snapshot. |
| **`EVENT`** | Revisioned officer event snapshot; the receiver checks sender rank. |
| **`LEDGER`** | One ledger row, merged by id on receipt. |
| **`DIGEST`** | Event revision plus ledger fingerprint (count, sum, maxAt) to detect lagging peers. |
| **`RESET`** | Officer wipe with scope `all`, `event`, `ledger`, `presence` or `campaign`. |
| **`IGNORE`** | Shared ignore list entry (`add` or `remove`). Unauthenticated, not relayed. |
| **Reset epoch rule** | A higher epoch forces a local wipe, and rows from older epochs are rejected, so stale peers cannot refill the mesh. |
| **Trust model** | Messages are unsigned: guild-trusted, not secret. |

---

## Tests and conventions

| Term | Meaning |
| --- | --- |
| **Pure Lua tests** | `tests/test_*.lua`, run with `lua tests/<file>.lua`, no WoW client. |
| **Given / When / Then** | Scenario comment style, e.g. `-- Scenario: â€¦`. |
| **Synthetic names** | Examples and tests use made-up names (e.g. `Bank Alt`, `DebugDonor`). |
| **publish-local** | `scripts/publish-local.sh` / `.ps1`: copy to the local AddOns folder, then `/reload`. |

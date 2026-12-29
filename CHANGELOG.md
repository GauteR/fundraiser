# Changelog

All notable changes to this project will be documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/),
and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [Unreleased]

### Changed
- **Blazon is now a required addon.** The window and buttons are drawn with Blazon (`UI/Lib` is a thin layer over it) instead of a copied-in library. Install Blazon from CurseForge, or Fundraiser will not load.
- The donation popup, the goal progress bar, the chart background and the form dividers are Blazon boxes. The look stays the same.
- The Ledger and Audit log lists scroll in a Blazon scroll area (mouse wheel, thin scroll bar that hides when everything fits) instead of the Blizzard `FauxScrollFrameTemplate`. The scroll bar cannot be dragged. The shared piece is `UI/Lib/List.lua`.
- The Options page (Esc -> Options -> AddOns -> Fundraiser) scrolls in a Blazon scroll area, its rows and callout are Blazon boxes, the online-installs table is a Blazon list, and all buttons (Apply, Open, the Danger zone) are Blazon buttons. The check box and rank edit box stay native, since Blazon has no input widgets.

### Removed
- `Config.FLAT_UI`: the Blazon look is the only look. The Blizzard-frame window is gone.

### Fixed
- Unit tooltip: no more error spam when hovering world objects or units whose tooltip unit is a secret value; the title is skipped for those.

### Changed
- **Donor titles follow your share of the goal** instead of fixed gold amounts: any donation, 1%, 2.5%, 5%, 10%, 25% and 50% of the goal. The same gold now means the same on a small and a huge campaign. Without a numeric goal only "nothing donated" and "donated" are told apart.
- The Status page shows your donor title and the amount you donated under the event info; hover it to see the next title and how much is missing.
- Popup redesign: a gold bar shows the raised share of the goal, everything sits on one dark, see-through plate with a thin gold frame and clear zones (message, then your donor title, amount and the bar), and your donor title is shown in large gold type with the amount you donated.

### Added
- **Donor title in the unit tooltip** (`Config.TOOLTIP_TITLE`): the guild line of a guild member's tooltip reads "Guild - Rank - Title", with the title in gold. Officers (rank up to the admin rank) see everyone's title, other members see their own, because the titles come from ledger rows. `/fundraiser debug tooltip` shows why a tooltip got no title.
- **Login resync** (`Config.LOGIN_RESYNC`): after login the client keeps asking the guild for the campaign and ledger (HELLO + DIGEST at once and again after 15 s and 45 s), also when a campaign is already known. Before, the retries only ran while there was no campaign. A client now pushes at most one ledger snapshot per 10 s in answer to peer HELLOs.
- **Audit log** (`Config.AUDIT`, `AUDIT_MAX`): a local record on this character of campaign changes, archived campaigns, resets, settings changes, force sync, login resync, ledger snapshots sent and received from peers (one line per burst), MOTD changes, and one summary line per guild bank money-log import or duplicate cleanup, with who and when. Adding a ledger row is not logged (the ledger shows it), but **editing and deleting** a row is, with the row before and after (also when another officer's change arrives). Officers read it on the new **Audit log** page; the log survives a reset and holds the newest 500 entries.
- **Edit and delete ledger rows** (`Config.LEDGER_CRUD`): officers click a row on the Ledger page, then **Edit** (the donation form, pre-filled) or **Delete** (confirmation). Both are shared with the guild through the normal merge, so the newest change wins.
- **Reconcile** on the new **Advanced** page (officers, guild bank open): a read-only comparison of the ledger with the guild bank money log and the bank balance, to show where a difference comes from. It also lists in chat the ledger rows the log does not show and the log deposits the ledger does not have. The money-log import and duplicate removal moved to the same page, and **Add** is now in the Ledger top bar.

### Fixed
- **Guild sync stays inside the campaign's guild** (`Config.SYNC_REQUIRE_GUILD_MATCH`): a character in a different guild than the stored campaign no longer sends it (event, donor names, amounts) on its guild channel, and ignores that guild's messages instead of overwriting the campaign. Before, an alt in another guild answered peers with the main's ledger.
- The donation popup no longer shows on a guildless character, or one in another guild, on an account whose main character has a campaign. The guild is recorded locally when the campaign arrives (`Config.REMINDER_REQUIRE_GUILD_MATCH`); campaigns stored before this update are bound to the first guild that loads them. If the guild name has not loaded yet, the popup waits once.
- **Import money log** no longer adds a second row for a deposit an officer already entered by hand: a `manual` row for the same donor and amount counts as already known (within 3 days of the deposit, since a manual row is stamped when it is entered).

## [1.1.0] - 2026-12-05

### Added
- The "Amount donated by" chart fills the rest of the Home page height instead of a fixed 168 px card.
- The event card on Home shows when the event started (the publish date) next to the revision.
- The Ledger card on Home shows **Remaining** (goal minus raised, never below 0) when the event has a gold goal.
- Flat buttons in the window and the ledger forms: dark fill with a thin border that lights up on hover, a gold border and text on the current menu page, a gold accent on primary actions (Publish, Add donation, +) and red for End event (-). Behind `Config.FLAT_UI`; Options keeps the Blizzard look. The component is `UI/Lib/Button.lua`.
- Flat dark window (title bar, 1 px border, Escape to close) in the style of the PvP Brackets addons, behind `Config.FLAT_UI` (`false` keeps the Blizzard frame). The theme and window helpers are in `UI/Lib/`.
- Minimap button that toggles the window; drag it to move it, the position is saved in `FundraiserDB`. Behind `Config.MINIMAP_BUTTON`.
- Fundraiser logo (leather coin pouch) on the AddOn list, the window header and the minimap button.

### Changed
- Tooltips are shorter: one plain line each instead of a full explanation. The minimap button tooltip is only the name and the version. Confirmation dialogs are unchanged.
- The Home chart "Raised over time" is now **Amount donated by**: a bar chart with one bar per donor (largest first, up to 12), labelled with initials. Hover a bar for the full name, amount and share of all donations; "+N more" shows when more donors donated. The goal line and legend are gone (the progress bar shows the goal).

## [1.0.2] - 2026-12-05

### Added
- **Remove duplicates** button (Ledger, add donation page, officers; `Config.CLEANUP_ENABLED`) removes duplicate guild bank rows left by earlier imports. With the guild bank open the money log is the truth for its window; older rows are collapsed by donor, amount and time. Removals are synced to peers and need a confirmation.
- **Sync campaign** button (Options, Danger zone) and `/fundraiser sync` for officers: re-sends the active campaign and its ledger to online guild members, so members who logged in with no campaign can get it without the original publisher. Behind `Config.FORCE_SYNC`, with a 30 s cooldown.
- A client with no campaign repeats its login handshake after 15 s and 45 s.
- Silly donor titles shown in the popup under your donated total (Window Shopper up to Lord of the Vault, by gold given). Pure bling, no effect on anything else.
- Officers: **Import money log** on the Add donation page adds the guild bank deposits of players without the addon. Open the guild bank first. Only deposits made since the event was published are added, and deposits already in the ledger (including ones donors recorded themselves) are skipped. The money log only has the hour, so check the result after importing near an hour boundary. The money log API names are unverified on Forever. ([#122](https://github.com/GauteR/fundraiser/issues/122))
- A new donation popup: centered on screen with a transparent background, coin and bag icons, large outlined fonts and a fade in and out. It shows once after login or /reload and when you open the guild bank during an active event, shows what remains until the goal and your own donated total at the bottom, and a click dismisses it. It gets rarer the more you have given, by your share of the event goal: under 1% every interval, under 5% every 3rd, under 10% every 10th, and from 10% never. An event without a goal always uses the plain interval. **Only backup** still switches it off. It is not tied to the Blizzard mailbox any more. ([#121](https://github.com/GauteR/fundraiser/issues/121), [#112](https://github.com/GauteR/fundraiser/issues/112))
- Guild bank: your own gold deposits to the guild vault are recorded in the ledger automatically (kind `guildbank`) and shared with the guild, even with **Only backup** on. The same deposit is never recorded twice, and deposits from before the event was published are ignored. `Config.GUILDBANK` turns it off. The bank API names are unverified on Forever. ([#120](https://github.com/GauteR/fundraiser/issues/120))
- `/fundraiser backup` turns **Only backup** on or off from chat: no argument toggles, `on` / `off` set it, `status` shows it. ([#88](https://github.com/GauteR/fundraiser/issues/88))
- **Only backup** option (Settings -> AddOns -> Fundraiser): keep Fundraiser installed to help back up the guild data without taking part. Officers see such members as **Only backup**. `Config.BACKUP_ONLY_OPTION` turns the feature off. ([#84](https://github.com/GauteR/fundraiser/issues/84))
- The Ledger page updates by itself while it is open. `Config.LEDGER_AUTO_REFRESH` turns it off. ([#55](https://github.com/GauteR/fundraiser/issues/55))

### Changed
- `DEFAULT_MIN_ADMIN_RANK` now defaults to 99, so everyone has access to the admin section until an officer lowers the minimum rank in Options.
- A campaign from a different officer only replaces the current one if it was published later, so an officer holding an old campaign can no longer overwrite a newer one.
- The Ledger page says the campaign has not been received yet (instead of telling members to publish one).
- Settings -> AddOns -> Fundraiser: the Defaults (minimum admin rank) can only be changed by guild admins. Other members see them read-only with a hint. `Config.DEFAULTS_ADMIN_ONLY` turns it off. ([#85](https://github.com/GauteR/fundraiser/issues/85))

### Fixed
- Importing the guild money log (or a donor deposit plus an import) no longer adds the same deposit again. The log only gives a whole-hour age, so the reconstructed time changed with each import and defeated the id check; rows are now matched by donor, amount and time closeness. Two real identical deposits in the same hour stay two rows.
- `/fundraiser debug reminder` now shows the real donated / raised amounts (it always showed 0) and prints them to chat; `debug ledger` defaults to your own character so "You've donated" can be tested.

### Removed
- The Target page (auction house dock, vendor and Sell all, per-item ignore list and its guild sharing, TSM and Auctionator pricing) and its `/fundraiser target` command. ([#127](https://github.com/GauteR/fundraiser/issues/127))
- Opening the main window by itself at the mailbox and at vendors (`Config.LEDGER_AUTO_OPEN_MAILBOX`, `Config.TARGET_AUTO_OPEN_VENDOR`).
- Ledger recording from mail and auction sales, and item lots. Rows already saved stay readable.
- The donation target character: events no longer have one, and officers add and view ledger rows. The EVENT message keeps an empty field in its place, so older clients still decode it.
- The mailbox reminder popup. It is replaced by the popup described under Added.
- The reminder interval setting (per event and in Options). The popup already gets rarer the more you give, so the base interval is now fixed at 24 hours (`Config.REMINDER_BASE_INTERVAL`). The EVENT message keeps the interval field so older clients still accept events; it is ignored on receive. Any saved interval is ignored.

# Guild sync

Fundraiser uses a **thin** hidden guild channel (`SendAddonMessage` / `CHAT_MSG_ADDON`, prefix `Fundraiser`).

## Roles

| Who | Data |
| --- | --- |
| All members with the addon | `EVENT`, donation reminder, and a **ledger mesh replica** (store + relay). A donor records their own guild bank deposit (`guildbank` row) |
| Officers (`rank <=` global `DEFAULT_MIN_ADMIN_RANK` from Options/Config) | Publish events, add `manual` and imported guild bank rows, **view** the ledger in UI |

There is no donation-target character any more: donations are gold deposited to the guild vault.

## Ledger mesh

Every installed client keeps the same id-union replica and will push a snapshot when peers say `HELLO` / when `DIGEST` shows they are behind. Officers do **not** all need to be online for the mesh to move data — any online member with rows can relay.

The ledger page (`UI/Ledger.lua`) only reads the local store and `FundraiserDB.archives`; it adds no wire traffic. **Set MOTD** calls the guild MOTD API directly (not part of the mesh).

**UI gate only:** members without view access still store/relay; they do not see ledger totals in the admin window. This is **not** encryption. A modified addon or inspection of local data can read plaintext rows.

## Messages

| Kind | Purpose |
| --- | --- |
| `HELLO` | Presence; any peer holding rows may push a full ledger snapshot |
| `EVENT` | Officer event snapshot (revisioned; receive-side rank check). Wire: `EVENT\|id\|name\|(unused, empty)\|goal\|(legacy interval)\|minAdmin\|rev\|publishedAt\|publisher\|goalCopper` — `goal` is an optional note; `goalCopper` is the numeric fundraising target (copper). Field 6 is a legacy reminder interval: senders put the fixed 24 h base in it (older peers reject events under 60 s) and receivers ignore it. Older peers omit field 11 → treat as `0`. |
| `LEDGER` | Single ledger row (`guildbank`, `manual`, or legacy `mail` / `ah`); all clients merge into local store |
| `DIGEST` | Event revision + ledger fingerprint (count/sum/maxAt) |
| `RESET` | Officer wipe (`all` / `event` / `ledger` / `presence` / `campaign`) + `resetEpoch`; sender rank check; all acceptors wipe locally. `campaign` archives the active event+ledger first, then clears both and bumps epoch. Ended campaign ids stay in local archives and are rejected on `EVENT` re-accept (blocks mesh revival after End event) |
| (force sync) | Officer **Sync campaign** / `/fundraiser sync` sends `EVENT`, then `DIGEST`, then every `LEDGER` row (event first: rows without a local event are dropped). 30 s cooldown. A different-id `EVENT` only replaces the current campaign if its `publishedAt` is newer. Peers that already have the event ignore it (same id, not newer) |
| (epoch) | `HELLO` / `DIGEST` / `LEDGER` include `resetEpoch` (default 0 for older clients) |
| (backup) | `HELLO` may carry a trailing `1` when the sender chose **Only backup**; absent = not backup-only (older clients) |

## Login resync

With `Config.LOGIN_RESYNC` a client sends `HELLO` + `DIGEST` on login and again after 15 s and 45 s, even when it already has a campaign. Peers holding rows answer a same-epoch `HELLO` with a ledger snapshot, at most one per 10 s each, so a burst of logins cannot flood the channel. Without the flag the retries only run while there is no campaign.

## Ledger merge

Replicas merge by **entry id** (union). Same id → newer `at` wins (then higher copper). Stale logins do not wipe peers; they rebase/merge like combining commits.

**Edit and delete** use the same rule, no new message: an edit re-sends the row with the same id and an `at` at least 1 s newer than the old one; a delete sends a tombstone (copper 0, detail `[removed]`). Receivers accept a tombstone only from an officer. The audit log is local and is never sent.

## Guild bank rows

Kind `guildbank`: id `guildbank:<donor normalised>:<copper>:<hour bucket>` (`Ledger.GuildBankId`, with a `:<n>` suffix when two real deposits share the bucket). The money log only knows a whole-hour age, so an import's reconstructed time differs by up to two hours between imports. Rows are therefore matched by donor + amount within two hours (`Ledger.FindGuildBankMatch`), one row per deposit, instead of by id alone: the donor's own row and any number of imports end up as one row. Two officers importing the same deposit independently can still end up with different ids; use `Remove duplicates` in that case. Removed rows become tombstones (same id, copper 0, newer time, detail `[removed]`) so the id-union merge carries the removal to peers and an old copy cannot bring the row back; the ledger view hides them. Peers only accept a removal (a copper 0 row) from an officer; a tombstone relayed by a non-officer is dropped. Cleanup is scoped to the active event, trusts the capped money log only with a 2 h margin after its oldest line, never merges two exact-time (self-reported) rows, and never removes a row the log confirms.

`Roles.CanSelfReport` lets a member report only their own deposit, and `Roles.CanAcceptLedgerFrom(event, sender, rank, entry)` trusts officers for any row and other members only for their own `guildbank` row. The mesh does **not** enforce this yet, because relayed rows cannot be attributed to the original sender (see below, #126).

## Trust model

- Addon messages are not cryptographically signed.
- `EVENT` requires sender guild rank `<=` local global min admin rank (Options/Config); `event.minAdminRank` on the wire is stamped for older clients but ignored for local gates.
- `RESET` (when `Config.RESET_SYNC`) requires the same admin rank gate on the **sender**. **Every** receiving client that accepts applies the wipe (members included). A `resetEpoch` is bumped and carried on `HELLO` / `DIGEST` / `LEDGER` / `RESET` so late peers adopt the wipe and **stale ledger rows from older epochs are rejected** (stops mesh refill after a wipe).
- `LEDGER` rows are accepted from any guild peer for mesh storage (so relays work). A malicious member can forge rows — treat the ledger as guild-trusted, not secret.
- Officers add `manual` rows; donors add their own `guildbank` rows (the mesh does not check the sender, see the trust note above).
- Viewing remains `Roles.CanViewLedger` (rank ≤ global min admin rank).

## Solo debug

`Config.DEBUG = true` → `/fundraiser debug …` (see README). Use `debug member` / `asrank` to confirm UI refusal while mesh store still applies.

## Later

LibGuildSync on CurseForge can replace the thin adapter (issue #6).

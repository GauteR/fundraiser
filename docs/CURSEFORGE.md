<!--
  CurseForge / Wago project description for Fundraiser.

  How to use:
  1. Copy everything below the horizontal rule.
  2. CurseForge â†’ project â†’ Description â†’ Markdown mode â†’ paste â†’ Save.
  Do not ship this file inside the AddOns zip.
-->

---

# Fundraiser

A fundraiser addon to help your **guild** fund its in-game events on **World of Warcraft: Forever**.

Officers publish a shared campaign. Members see a centered popup at login and when they open the guild bank, asking them to donate gold to the guild vault. Gold deposits are logged to a guild ledger (meshed to every installed client; officers can view it).

## Features

- Admin window status dashboard: event card, progress toward goal, ledger status, bar chart of the amount donated by each donor (initials, full name on hover); New event (+) and End event (-) on the event card
- Publish a fundraiser event (name, required goal in gold, optional note); end an active campaign (archive + guild wipe) without publishing a replacement
- **Guild vault donations are recorded automatically** for every member with the addon, even with notifications off. Officers can import the guild money log to add members without the addon, and add donations by hand
- **Donation popup**: centered and transparent, with icons and large fonts, shown after login and at the guild bank, with what remains until the goal and what you have donated, plus a silly title for how much you have given. It gets rarer the more you have given. An **Only backup** option in Settings turns it off for members who just want to help with backup (officers see them as Only backup)
- Requires the **Blazon** library addon (MIT; install it from CurseForge)
- Flat dark window with the Fundraiser logo, plus a draggable minimap button to open it
- One window with a left menu (Home / Ledger / Settings) and top-bar buttons. Ledger page (`/fundraiser ledger`): scrollable donation rows, total, previous campaigns as summary lines, and a **Set MOTD** menu entry for the guild message (raised vs goal + top contributor). It updates by itself as donations arrive. Officers can click a row to **Edit** or **Delete** it; the change is shared with the guild. An **Audit log** page lists campaign changes, resets, settings changes, syncs and MOTD changes on your character
- Settings -> AddOns -> Fundraiser: status, online installs, global min admin rank (admins only; read-only for other members); admin Danger zone for cleanup / broadcast reset
- Best-effort install presence (who is online with the addon)

## Install

1. Install via CurseForge / your preferred client, **or** copy the `fundraiser` folder to:

   `World of Warcraft\_forever_\Interface\AddOns\fundraiser`

2. Restart the client or log out and back in.
3. Enable **Fundraiser** on the character addon list if needed.

**Requires Forever** (`Interface` 16001 / 1.60.x). Not for Classic Era or Retail.

## How to use

1. Officers: Settings -> AddOns -> Fundraiser for the min admin rank, then `/fundraiser` -> **New event** -> set fields (**Goal (gold)** required) -> **Publish event**. Use **End event** to archive and clear the active campaign for the guild without creating a new one.
2. Members keep the addon installed and donate gold to the guild vault; it is recorded for them.
3. Officers: open the guild bank, then **Add donation** -> **Import money log** to add deposits from members without the addon.

## Slash

`/fundraiser` â€” open the admin window Â· `/fundraiser status` â€” enabled flag Â· `/fundraiser ledger` â€” ledger page Â· `/fundraiser backup [on|off|status]` â€” toggle **Only backup** (no argument toggles) Â· `/fundraiser sync` â€” officers: re-send the campaign to online members

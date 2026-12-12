-- Feature flags and shared settings for Forever Fundraiser.
Fundraiser = Fundraiser or {}

Fundraiser.Config = {
  -- Master switch: false disables slash, UI, sync, and reminders.
  ENABLED = true,
  COMM = true,
  -- Allow officers to broadcast RESET over guild addon messages (best-effort wipe).
  RESET_SYNC = true,
  -- Allow officers to re-broadcast the active campaign (event + ledger) to online peers.
  FORCE_SYNC = true,
  -- Donation reminder popup.
  REMINDER = true,
  -- Donor title (gold) in the guild line of guild members' unit tooltips.
  TOOLTIP_TITLE = true,
  -- "Only backup" Options row: members who keep the addon for backup/sync only (no reminder
  -- popup). The choice is also sent in HELLO so officers see "Only backup".
  -- false hides the row, ignores the saved choice, and stops sending the flag.
  BACKUP_ONLY_OPTION = true,
  -- File default for "Only backup" (Forever may not restore SavedVariables after a cold start).
  -- BACKUP_ONLY is the runtime overlay of the saved choice (see Domain/Settings.lua).
  BACKUP_ONLY_DEFAULT = false,
  -- Only admins (CanOpenAdminUi) can change the Defaults in Options (minimum admin
  -- rank); others see them read-only. Personal choices stay open to everyone.
  DEFAULTS_ADMIN_ONLY = true,
  ADMIN_UI = true,
  -- Flat dark window (title bar, 1 px border) instead of the Blizzard BasicFrameTemplateWithInset.
  FLAT_UI = true,
  -- Minimap button that toggles the window (drag to move; position saved in FundraiserDB).
  MINIMAP_BUTTON = true,
  -- Admin window: end active campaign (archive + guild wipe) without publishing a new event.
  END_EVENT = true,
  LEDGER = true,
  -- On login, keep asking the guild for the campaign + ledger (HELLO/DIGEST retries) even when a
  -- campaign is already known, so a stale local ledger converges.
  LOGIN_RESYNC = true,
  -- Local audit log of everything except ledger rows (events, resets, settings, sync, MOTD).
  AUDIT = true,
  AUDIT_MAX = 500,
  -- Officer edit/delete of individual ledger rows (needs LEDGER).
  LEDGER_CRUD = true,
  -- Record the player's own guild bank gold deposits in the ledger (needs LEDGER). Recording is
  -- never suppressed by "Only backup". The bank API names are unverified on Forever.
  GUILDBANK = true,
  -- Officer button to remove duplicate guild bank rows left by the old import (needs LEDGER).
  CLEANUP_ENABLED = true,
  -- Redraw the open Ledger page when a row is recorded (guild bank, guild sync).
  LEDGER_AUTO_REFRESH = true,
  -- Leaderboard (top contributor in the MOTD): donations from characters of this guild rank
  -- index (0 = Guild Master) still count towards the total but not as a contributor.
  -- nil counts everyone.
  LEADERBOARD_EXCLUDED_RANK = 0,
  -- Solo in-game simulation: /fundraiser debug …
  DEBUG = true,

  ADDON_NAME = "Fundraiser",
  VERSION = "1.2.0",
  SLASH_COMMAND = "/fundraiser",

  -- Addon message prefix (max 16 characters on Classic-era clients).
  COMM_PREFIX = "Fundraiser",
  -- Sync only with the guild the stored campaign belongs to (SavedVariables are account-wide).
  SYNC_REQUIRE_GUILD_MATCH = true,
  PROTOCOL = "1",

  -- Base reminder interval in seconds. Fixed: the popup gets rarer with the donor's share of
  -- the goal (Domain/Reminder.lua), so there is no per-event or per-user interval.
  REMINDER_BASE_INTERVAL = 86400,
  -- Popup only for characters in the guild the event belongs to (SavedVariables are account-wide).
  REMINDER_REQUIRE_GUILD_MATCH = true,
  -- Admin UI requires rankIndex <= this (0 = GM). 99 = everyone, so anyone can set the addon up.
  DEFAULT_MIN_ADMIN_RANK = 99,

  -- Presence: HELLO older than this is treated as stale (seconds).
  PRESENCE_STALE = 600,

  -- SavedVariables global name (also listed in TOC).
  SAVED_VARIABLE = "FundraiserDB",
}

-- Snapshot of file defaults for Options "reset" (Config may be overlaid at runtime).
Fundraiser.ConfigFileDefaults = {
  DEFAULT_MIN_ADMIN_RANK = Fundraiser.Config.DEFAULT_MIN_ADMIN_RANK,
  BACKUP_ONLY_DEFAULT = Fundraiser.Config.BACKUP_ONLY_DEFAULT,
}

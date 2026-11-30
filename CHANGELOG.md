# Changelog

All notable changes to this project will be documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/),
and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [Unreleased]

### Removed
- The Target page (auction house dock, vendor and Sell all, per-item ignore list and its guild sharing, TSM and Auctionator pricing) and its `/fundraiser target` command. ([#127](https://github.com/GauteR/fundraiser/issues/127))
- Opening the main window by itself at the mailbox and at vendors (`Config.LEDGER_AUTO_OPEN_MAILBOX`, `Config.TARGET_AUTO_OPEN_VENDOR`).
- Ledger recording from mail and auction sales, and item lots. Rows already saved stay readable.
- The donation target character: events no longer have one, and officers add and view ledger rows. The EVENT message keeps an empty field in its place, so older clients still decode it.
- The mailbox reminder popup. A new centered popup follows in #121.

### Changed
- Settings -> AddOns -> Fundraiser: the Defaults (reminder interval and minimum admin rank) can only be changed by guild admins. Other members see them read-only with a hint. `Config.DEFAULTS_ADMIN_ONLY` turns it off. ([#85](https://github.com/GauteR/fundraiser/issues/85))

### Added
- Guild bank: your own gold deposits to the guild vault are recorded in the ledger automatically (kind `guildbank`) and shared with the guild, even with **Only backup** on. The same deposit is never recorded twice, and deposits from before the event was published are ignored. `Config.GUILDBANK` turns it off. The bank API names are unverified on Forever. ([#120](https://github.com/GauteR/fundraiser/issues/120))
- `/fundraiser backup` turns **Only backup** on or off from chat: no argument toggles, `on` / `off` set it, `status` shows it. ([#88](https://github.com/GauteR/fundraiser/issues/88))
- **Only backup** option (Settings -> AddOns -> Fundraiser): keep Fundraiser installed to help back up the guild data without taking part. Officers see such members as **Only backup**. `Config.BACKUP_ONLY_OPTION` turns the feature off. ([#84](https://github.com/GauteR/fundraiser/issues/84))
- The Ledger page updates by itself while it is open. `Config.LEDGER_AUTO_REFRESH` turns it off. ([#55](https://github.com/GauteR/fundraiser/issues/55))

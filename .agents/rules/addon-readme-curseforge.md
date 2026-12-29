---
description: Every addon repo has README.md, docs/CURSEFORGE.md, docs/GLOSSARY.md, LICENSE and CHANGELOG.md
---

# Addon project files

Every nested addon repo under `addons/<repo>/` has:

| File | Purpose |
| --- | --- |
| `README.md` | Project doc: purpose, install, usage, config, docs table, publish/release, tests |
| `docs/CURSEFORGE.md` | User-facing CurseForge/Wago description: HTML comment with paste instructions, then `---`, then the store markdown |
| `docs/GLOSSARY.md` | Addon-specific terms (domain, modules, Config flags, slash commands, data, tests); updated in the change that introduces a term |
| `LICENSE` | see `addon-mit-license.mdc` |
| `CHANGELOG.md` | [Keep a Changelog](https://keepachangelog.com/); the CurseForge GitHub webhook reads it from the repo root |

- `docs/CURSEFORGE.md` is required only for addons published to CurseForge/Wago; a library or unreleased addon may add it at first release.
- `addons/snippets/README.md` and `addons/snippets/docs/CURSEFORGE.md` are a tone example, not a template to copy section by section.
- Addon docs are English. Replies to the owner are English.
- Release wrappers update `CHANGELOG.md` from conventional commits (Added/Fixed/Changed/...) and commit it before tagging a real release.
- `.pkgmeta` sets `manual-changelog: CHANGELOG.md` and keeps `CHANGELOG.md` in `ignore`.
- Scaffolding a new addon creates all of these files that apply to its profile.
- The parent `README.md` links every active addon repo by its GitHub URL.

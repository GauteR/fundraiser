---
name: wow-addon-publish-release
description: >-
  Local publish and BigWigs packager release for World of Warcraft Forever
  addons: install to the AddOns folder, dry-run zip, Keep a Changelog
  CHANGELOG.md from git, annotated tags, GitHub Release via gh, CurseForge/Wago
  upload and TOC project IDs. Use for install, publish-local, release,
  packager, CurseForge, Wago or GitHub Release.
---

# WoW Forever addon publish & release

Self-contained. Assumes the conventional addon repo layout below; if scripts are missing, create them to the behavior described here.

## Assumed layout

```
<repo>/
  <addon>/<addon>.toc        # the addon folder that ships
  scripts/publish-local.sh   # + .ps1 mirror
  scripts/release.sh         # + .ps1 mirror (wraps the packager)
  .release/release.sh        # vendored BigWigsMods/packager (pin a version, e.g. v2.7.0)
  .release/.env.example      # CF/Wago tokens; real .env is gitignored
  .pkgmeta
  CHANGELOG.md
  tests/
```

## Local install (dev)

```bash
./scripts/publish-local.sh      # PowerShell: .\scripts\publish-local.ps1
```

Expected behavior:

- Copies the addon folder to the Forever `Interface\AddOns` directory
- Destination override: CLI flag, an environment variable, or a git-ignored path file
- Replaces `@project-version@` in the *copied* TOC with `Config.VERSION` (so AddOn List shows a real version); the source TOC keeps the placeholder for the packager
- Runs the pure Lua tests unless a skip flag is passed
- Then `/reload` in game

## Release prerequisites

- `bash` (on Windows: **Git Bash**, not the WSL `bash.exe` launcher)
- Run from the **primary checkout**, not a linked worktree (the packager needs `.git` as a directory)
- `lua` on PATH (or skip tests)
- Real release: `gh` on PATH + `gh auth login`
- CurseForge/Wago upload: `curl`, `jq`, and a real zip tool (`zip`, or Python / `Compress-Archive`)
- **Never** use Windows `tar.exe -a` to make a zip — it often creates a tar with a `.zip` name and CurseForge rejects it ("Failed to verify archive")
- Pinned packager in `.release/release.sh`
- Tokens in `.release/.env` (from `.env.example`) — **never commit**; only CF/Wago tokens, GitHub goes through `gh`

## Versioning

1. Bump `Config.VERSION` before release.
2. Update root `CHANGELOG.md` ([Keep a Changelog](https://keepachangelog.com/)) from commits since the previous `v*` tag (conventional commits -> Added/Fixed/Changed/...). Dry-run writes the file without committing; a real release commits it **before** tagging (the CurseForge webhook reads the root `CHANGELOG.md` at the tag).
3. Real release (not dry-run): create annotated tag `v{Config.VERSION}` on HEAD if missing (fail if it exists on a different commit), **push** it to `origin`, then `gh release create` with notes from the CHANGELOG section and the forever zip (or `gh release upload --clobber` if the release exists). Manual equivalent: `git tag -a v1.1.0 -m "v1.1.0" && git push origin refs/tags/v1.1.0`.
4. TOC `## Version: @project-version@` is replaced at packaging time.
5. Without a tag (e.g. dry-run) the packager treats the build as alpha.
6. Wrappers clear `GH_API_TOKEN` / `GITHUB_API_TOKEN` / `GITHUB_OAUTH` before calling the packager, to avoid a duplicate GitHub upload (the wrapper owns GitHub via `gh`).
7. `.pkgmeta`: `manual-changelog: CHANGELOG.md` (the file also stays in `ignore`).
8. Zip name from the packager: `{package}-v{VERSION}-forever.zip`.

## Commands

Dry-run (tests + zip, no tag push / gh / upload):

```bash
./scripts/release.sh --dry-run      # PowerShell: .\scripts\release.ps1 -DryRun
```

Real release: same without dry-run. Requires `gh`. CurseForge/Wago additionally require:

- `CF_API_TOKEN` / `WAGO_API_TOKEN` in `.release/.env`
- `## X-Curse-Project-ID` / `## X-Wago-ID` in the TOC once the projects exist

## .pkgmeta check

- `package-as` matches the AddOns folder name
- `move-folders` flattens the nested VCS layout into a flat addon folder
- `manual-changelog: CHANGELOG.md`
- `ignore`: docs, tests, reports, scripts, `CHANGELOG.md`, `.luarc.json`, ...
- `LICENSE` is **not** ignored (it ships in the zip)

## CurseForge description

Keep the user-facing store description in `docs/CURSEFORGE.md`: an HTML comment with paste instructions at the top, then `---`, then the markdown pasted into the project page.

## Safety checklist

- [ ] No tokens in git
- [ ] Dry-run before the first upload
- [ ] `Interface` stays correct for Forever (e.g. `16001`) in the packaged TOC
- [ ] Tests pass

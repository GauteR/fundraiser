---
description: Bump Config.VERSION in the first commit of every addon worktree
---

# Bump version on start

- **The bump is the start commit.** When you create the worktree (see `memories-and-worktrees.md`), change `Config.VERSION` in the addon's `Config.lua` and commit only that as `chore: bump version to X.Y.Z`. It replaces the empty start commit in `pr-first.md`; the draft PR opens from it.
- **Pick the level once, up front** (SemVer): feature or behaviour change = minor, fix, docs or tooling only = patch, breaking change = major. For `0.x` libraries a feature is a minor bump too. If the work later turns out bigger, amend the level with a new `chore: bump version` commit, do not rewrite pushed history.
- **Bump only `Config.VERSION`.** The TOC uses `@project-version@` and `release.sh` generates `CHANGELOG.md` from git, so do not hand-edit them for the bump. Add the PR title suffix `(vX.Y.Z)`.
- **Never tag or release** from the worktree; releasing runs from the primary checkout after merge (`wow-addon-publish-release`).
- Done when `Config.VERSION` is the new version on the branch and the PR title shows it.

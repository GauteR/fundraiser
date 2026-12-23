---
description: Save all findings in MEMORIES.md; do all addon work in git worktrees and publish from them
---

# Memories and worktrees

## Memories

- Write every verified or important finding (Forever API, races, macros, off-GCD, pitfalls) to [`MEMORIES.md`](../../MEMORIES.md) in the session you discover it, not only in chat.
- Update the existing entry instead of adding a duplicate. Mark uncertainty as `Unverified` / "check in game".
- When chat memory and `MEMORIES.md` disagree, the file wins.

## Worktrees

- Run **all** feature work in nested addon repos under `addons/` in a **git worktree**; the main checkout stays on a stable branch (typically `main`).
- Location: `addons/<repo>/.worktree/<short-name>` (e.g. `addons/snippets/.worktree/macro-maintain`). Keep worktrees out of the `wow-addons/` root, where they look like separate addons.
- Create: `git -C addons/<repo> worktree add .worktree/<name> -b feature/<name>` (or check out an existing branch).
- Edit, test and commit only inside the worktree path. Run git with `git -C <path>`; `addons/` is gitignored in the parent repo.

## Publish from the worktree

- Publish the addon you are working on from **that worktree's** `scripts/publish-local.sh` / `.ps1`, so Forever runs the worktree's code and not an older install. Do this after every change you want to test in game and before asking for a `/reload` test.
- Publishing is per addon. When the worktree depends on another addon (e.g. `whatcraft-enchanting` on a shared core addon), install that one at the matching version too, from its own worktree or `main`. An old core with a new module fails silently.
- Publish only when the tests pass (the script runs them; use `-SkipTests` only with an explicit reason).
- Report what you published and from which path/branch.

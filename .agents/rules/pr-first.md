---
description: Open a draft PR before starting each PR item, commit atomically on top, keep title and description current
---

# PR first

- **Open the PR before the work.** For every PR item (gh-plan "PR plan"), create the worktree and branch from the default branch, push, and open a **draft PR** first. The branch needs a commit to open a PR: use the version bump from `bump-version-on-start.md` as the start commit (an empty `git commit --allow-empty -m "chore: start <item> (#N)"` only when the addon has no `Config.VERSION`). Link the sub-issue (`Closes #N`). Stacked PRs target the previous PR's branch.
- **Atomic commits on top.** One logical change per commit (a failing test with its fix, a refactor, docs), Conventional Commits style. Do not squash locally and do not rewrite pushed history.
- **Push after each commit or small group** so the PR always shows the current state.
- **Keep the PR current.** After pushing, update the title and description (`gh pr edit --title ... --body ...`) so they describe what the branch now does: summary, TDD, documentation, limitations, QA. Mark ready for review only when tests pass and the description is accurate.
- Write the PR body with the `pr` skill template.
- Retarget a stacked PR to the default branch when its base merges.

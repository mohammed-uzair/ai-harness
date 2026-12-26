---
name: show-status
description: Shows where the work stands - done, running, blocked, next. Use when the user asks for progress, what is done, how much is left, or what is next.
---
Worktrees:
!`git worktree list`

Open pull requests:
!`gh pr list --json number,title,headRefName,mergeable --jq '.[] | "#\(.number) \(.headRefName) \(.title) [\(.mergeable)]"' 2>/dev/null || echo "could not ask GitHub"`

Latest runs:
!`gh run list --limit 5 2>/dev/null || echo "could not ask GitHub"`

A line above that shows a command instead of its output: run it yourself. Then:
1. Last merges: `git fetch -q origin`, then `git log origin/<base> --format='%h %ar %s' -5`, with `BASE_BRANCH` of `.claude/config.sh` as `<base>`.
2. Open tickets: ask the tracker with the queries in `.claude/docs/tickets.md`.

Answer in at most 8 lines: what is in progress, in review and open, anything waiting on the user, and the next thing to ask for. Point out what doesn't fit together: a ticket in progress without a worktree, a merged one that isn't Done, a worktree whose pull request is merged. Report only what these sources show.

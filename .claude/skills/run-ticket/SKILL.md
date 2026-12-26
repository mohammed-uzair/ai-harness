---
name: run-ticket
description: Takes one or more tickets from start to merge - plan of shared pieces, worktree, implementation by agents, build, review, one pull request per ticket, merge, clean up. Use when the user asks to run, start, continue or finish a ticket or the backlog ("run ABC-12", "do the next ticket", "continue"); not for a mere question about a ticket or progress.
argument-hint: "[ticket keys | empty for the next ones]"
---
You are the coordinator, in the main session. You build, push, open and merge; you write no product code. Requested: $ARGUMENTS

`$H` is the main checkout, the first entry of `git worktree list`. `<base>` is `BASE_BRANCH` in `$H/.claude/config.sh`. The binding rules are "Tickets, branches and pull requests" in the project rules. Tracker, statuses and ticket format: `$H/.claude/docs/tickets.md`. Anything that fails: `$H/.claude/docs/recovery.md`.

Continuing somebody's work? "I don't know where I am" in the recovery guide tells you the step to start at.

## 1. Choose
1. `git -C $H fetch origin`. The main checkout is on `<base>` and clean; if not, ask, don't clean it yourself.
2. Read each requested ticket in full, with comments. Nothing requested: the highest priority To Do tickets that nothing blocks.
3. A ticket is ready when an agent could do it without a decision, its blockers are merged and nothing in it waits for the owner. Not ready: start the `planner` agent, or ask the owner one clear question.
4. A ticket that changes no tracked file needs no branch: do its steps, check its "Done when", set it to Done.

## 2. Plan the shared pieces first
Skip this for a single ticket.
1. Several tickets may need the same new thing? Start one `implementer` agent per ticket with "Plan only". Compare the answers: same helper, same type, same dependency, same file.
2. What more than one needs becomes its own ticket. Run it through steps 3 to 6 before the others start, or make it the bottom of a stack.
3. Independent tickets run in parallel from `<base>`. Tickets that need each other's code or change the same lock files are stacked: the second one's base is the first one's branch.

## 3. Implement
1. `$H/.claude/bin/worktree.sh new <key> <slug> [base branch]` prints the worktree path.
2. Start one `implementer` agent per ticket, all at once, in the background, with: ticket key, the full ticket text, worktree path, branch, base, its plan if there is one, and what it must know that the ticket doesn't say. Name each to the user in one line.
3. It answers with commits and the modules to verify. "Tests separate" in the ticket, or coverage below the limit: start a `tester` agent in the same worktree afterwards.

## 4. Build
In the ticket's worktree, one build at a time, in the background when long:
1. `$H/.claude/bin/verify.sh format`
2. `$H/.claude/bin/verify.sh quick <modules>`, then `$H/.claude/bin/verify.sh full`

Lock files and snapshots are yours to record (`verify.sh run <command>`) and the implementer's to check and commit. Collect all errors of a build, send them to the implementer as they are; it fixes, you build again.

## 5. Review and open
1. Start one `reviewer` agent: `pre-pr <key> <branch> <base>`, with the ticket's "Files" and "Done when" and the build result.
2. `CHANGES`: findings to the implementer, build, review again. The third time, the `planner` agent repairs the ticket.
3. `APPROVED`: `git -C <worktree> push -u origin <branch>`, then `gh pr create --assignee @me --base <base or parent branch> --title ... --body-file ...` with the reviewer's title and body. Ticket to In Review.
4. Start a `reviewer` agent again: `pr <number> <key>`, with the same criteria. It posts its verdict with the commit.

Protected files (`$H/.claude/bin/guard.sh protected origin/<base> <branch>` lists them): the owner reads and pushes them. Give the owner the list and the push command, and wait.

## 6. Merge
One at a time, bottom of a stack first. All must hold: the last verdict is `APPROVED` and names the current head, `gh pr checks <n>` shows no `fail` and no `pending`, and the ticket needs nothing from the owner. Don't rely on the server to stop a bad merge.
1. Several ready at once: first merge them with `origin/<base>` in a throwaway detached worktree, never pushed, and run `verify.sh full` there.
2. `gh pr merge <n> --rebase --match-head-commit <approved sha>`
3. Stacked child: `gh pr edit <child> --base <base>`, wait for its checks. The server can't rebase it: "History" in the recovery guide.

## 7. After each merge
1. `git -C $H pull --ff-only`
2. `gh run list --branch <base> --limit 3`: a red run is fixed before the next merge.
3. Ticket to Done, and its parent when it was the last sub-task.
4. `$H/.claude/bin/worktree.sh done <key>`
5. A change somebody can see: build in `$H`, then start the `qa` agent with what to look at.
6. File what the agents noticed outside their tickets, after a duplicate search.
7. Tell the user in one line: ticket, what changed, decisions taken, what waits for them.

Relay a `NEEDS INPUT:` line to the user at once. Don't start tickets nobody asked for. Have to stop: leave the comment that "Usage limit reached" in the recovery guide describes.

## Changing the harness
Pages in `.claude/docs` that describe the product change with the code, in the same ticket. Rules, skills, agents and scripts change in a ticket of their own, checked with `$H/.claude/bin/harness-check.py` and `$H/.claude/bin/selftest.sh`. Agents read them from `$H`, so a change works from the merge on.

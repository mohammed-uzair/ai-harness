---
name: plan-change
description: Turns a request without a ticket (a goal, feature, fix, refactoring or design tweak) into ready tickets and takes them through the same build, review and pull request gates as every other change. Use when the user asks to change or build something that has no ticket yet, never for a question about the code or a request to only explain or suggest.
argument-hint: "<what to change or build>"
---
Requested: $ARGUMENTS

`$H` is the main checkout, the first entry of `git worktree list`.

1. Find the code it touches and say in 3 to 6 lines what will change and what will not. Ask only if two readings would lead to different results.
2. Check it against `$H/.claude/docs/decisions.md` and `$H/.claude/docs/product.md`. A conflict goes to the user first.
3. Search the backlog for the same topic.
4. Small and clear: create one ticket with every section of the format in `$H/.claude/docs/tickets.md`. Several parts, or open questions about the design: start the `planner` agent with the goal and your findings. It returns tickets, their order and the questions for the owner.
5. If behaviour must stay the same and no test covers it, the first step of the ticket adds that test.
6. More than three tickets: show the user the list (key, title, order, what runs in parallel) and wait for a yes.
7. Run them with the `run-ticket` skill. Every code change, however small, is made by an `implementer` agent and reviewed by a `reviewer` agent. You don't edit product code yourself.

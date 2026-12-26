# Skill register

A skill is created only after its row here answers questions 1 to 3 and 5. After writing it, `.claude/bin/harness-check.py` answers question 4, and a trial run on the model that will use it answers whether it works.

1. Right place? Rules that always apply go to the project rules, facts to a page in `.claude/docs`, a single piece of work to a ticket. Only a repeated procedure becomes a skill.
2. Worth it? What goes wrong without it, how often is it used, and could a script or a linter do it instead?
3. Does it scale? It points to compiled code and to checks that fail the build. It doesn't restate what the model already knows.
4. Lean and well formed? The check passes.
5. Precise? Every command, file and API it names exists, and the expected result is stated.

Skills are picked by their description, so one that changes things says there that the user must ask for it.

| Skill | Goes wrong without it | Used |
|---|---|---|
| `plan-change` | A wish goes straight into code: two agents build the same helper, or the gates are skipped | every request without a ticket |
| `run-ticket` | Agents collide, skip the review, or merge unreviewed work | every ticket |
| `pr-review` | Reviews drift into style opinions, miss the ticket, or approve an older commit | twice for each ticket |
| `write-tests` | Tests that check mocks and can't fail | every ticket with code |
| `show-status` | State is guessed from memory | often |
| `update-dependencies` | Updates pile up or break the build | whenever a bot opens them |

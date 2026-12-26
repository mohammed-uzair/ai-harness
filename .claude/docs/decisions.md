# Owner decisions in force

Only the owner changes these. A ticket that conflicts with one stops and asks. A new decision replaces its row here, in the pull request that follows it.

## Product
| Topic | Decision |
|---|---|

## Technology
| Topic | Decision |
|---|---|

## Way of working
The defaults of the harness. The owner can change any of them.

| Topic | Decision |
|---|---|
| Changes | One ticket, one branch, one reviewed pull request. The main session writes no product code, agents do |
| Builds | Only the main session builds, one at a time |
| Agents | They run on the model and effort named in `.claude/config.sh`; `.claude/bin/harness-check.py` checks it |
| Attribution | No assistant appears as author, committer, co-author or in public text. Only `.claude/` may name tools and models |
| Cost | Never add a card, start a trial or accept terms for the owner |
| Progress | One line in chat for each finished ticket, with the decisions taken |
| Only the owner | Types passwords and second factors, accepts terms, force pushes, and publishes changes of hooks, scripts, the guard and permission settings |

# ai-harness

A development harness for AI coding agents: rules, agents, skills, scripts and safety hooks that take a ticket to a merged pull request. Any number of agents work in parallel, nothing reaches the base branch without a review and a green build, and an agent that gets lost finds its way back.

It fits any stack. A project sets its build command, base branch and ticket prefix in one file. It is written for Claude Code; the scripts and git hooks are plain bash and git, and [design.md](.claude/docs/design.md) says what another agent tool needs.

## How work flows

```mermaid
flowchart TD
    request(["Goal or ticket"]) --> plan["Plan: the planner cuts it into tickets"]
    plan --> shared["Shared pieces first: a ticket of their own"]
    shared --> trees["One branch and one worktree per ticket"]
    trees --> a1["Implementer, ticket A"]
    trees --> a2["Implementer, ticket B"]
    trees --> a3["Implementer, ticket C"]
    a1 --> build
    a2 --> build
    a3 --> build
    build["Coordinator builds, one at a time"] -->|errors| fix["Implementer of that ticket fixes"]
    fix --> build
    build -->|green| review{"Review"}
    review -->|CHANGES| fix
    review -->|APPROVED| pr["Pull request, one per ticket"]
    pr --> gate{"Second review and CI, for the last commit"}
    gate -->|CHANGES or red| fix
    gate -->|APPROVED and green| merge["Rebase and merge, clean up, ticket Done"]
```

The main session is the coordinator: it plans, builds, pushes and merges, and writes no product code. Sub-agents write code and tests and review them. They never build, push or merge; a hook refuses it.

## Use it in three steps

1. **Copy it into your project.**
   ```bash
   git clone <address of this repository> ai-harness
   ai-harness/.claude/bin/setup.sh into path/to/your/project
   ```
   Files that exist already are left alone and listed.
2. **Fill it in.** Set ticket prefix and build commands in `.claude/config.sh`, and replace the `{{blanks}}` in `.claude/CLAUDE.md` and `.claude/docs/`. Your agent can do this: "Set up the harness for this project, following `.claude/docs/setup.md`."
3. **Install, check, commit.** In your own terminal, in the project:
   ```bash
   .claude/bin/setup.sh        # installs the git hooks and lists what is missing, until it says "ready"
   git add .claude && git commit -m "Add development harness" && git push
   ```

Then start your agent in the project's root folder and ask for work: "run ABC-12", "build a password reset", "where do we stand?".

Needs git, bash, python3 and the GitHub command line tool. Tickets can live in GitHub issues, Jira, Linear or another tracker your agent can reach.

## What is in it

| Path | What |
|---|---|
| [`.claude/CLAUDE.md`](.claude/CLAUDE.md) | The start page for agents: where to look, and the rules that bind everybody |
| [`.claude/config.sh`](.claude/config.sh) | The one file with settings: base branch, ticket prefix, build commands, what agents may not start |
| [`.claude/skills/`](.claude/skills) | Procedures: `plan-change`, `run-ticket`, `pr-review`, `write-tests`, `show-status`, `update-dependencies` |
| [`.claude/agents/`](.claude/agents) | Roles: planner, implementer, tester, reviewer, qa |
| [`.claude/docs/recovery.md`](.claude/docs/recovery.md) | What to do when lost, blocked, refused or red |
| [`.claude/docs/`](.claude/docs) | Setup, ticket format, decisions, design, and pages for your product and architecture |
| [`.claude/hooks/`](.claude/hooks) | Refuses builds and pushes by sub-agents, force pushes and skipped git hooks |
| [`.claude/bin/`](.claude/bin) | `setup.sh`, `worktree.sh`, `verify.sh` (build queue), `guard.sh` (secrets, private names, home paths, identity), `harness-check.py`, `selftest.sh` |

## What it protects against, and what not

It stops the usual accidents: unreviewed merges, colliding agents, five builds at once, a secret or a client's name in a public history, a gate weakened to get green. It is a guardrail, not a sandbox: the hooks read text and run locally. Protect the base branch on the server as well. The full list is under "Known limits" in [design.md](.claude/docs/design.md).

## For agents reading this repository

- **Setting it up in a project:** follow [setup.md](.claude/docs/setup.md) from step 1.
- **Working in a project that has it:** start at `.claude/CLAUDE.md` there.
- **Changing the harness itself:** read [design.md](.claude/docs/design.md) first, keep it free of any project, then run `.claude/bin/selftest.sh` and `.claude/bin/harness-check.py`. The blanks and the empty settings stay empty here. Don't install the git hooks in this repository: this page names the agent tool, which the guard refuses outside `.claude/`.

## License

[Apache 2.0](LICENSE). Keep the license with the files; `setup.sh into` copies it along.

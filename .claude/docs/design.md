# Why the harness is as it is

For whoever changes it, moves it to another tool, or wants to know how far to trust it. A part may be swapped; its purpose may not be dropped.

## Three promises
1. **Nothing reaches the base branch unreviewed or untested.** One pull request per ticket, merged only with a verdict for its last commit and green checks.
2. **Plan first.** What several tickets need is found on paper and built once, before the parallel work starts.
3. **Any number of agents, one build at a time.** Agents write in parallel and never build. The coordinator builds and sends errors back to the agent that still has the context.

## Why each part exists
| Part | Without it |
|---|---|
| One worktree per ticket | Agents overwrite each other's files; a finished ticket waits for an unfinished one |
| Tickets without open decisions | Each agent invents its own design. With them, a smaller model builds well |
| Shared pieces first | The same helper is written twice and half-finished dependencies are found at the merge |
| Agents don't build, enforced by a hook | Parallel builds overload the machine and give results nobody can compare. A written rule alone was forgotten |
| Build queue | Two sessions or two worktrees build at once |
| Review before and after opening | A public pull request shows unfinished work; a later push slips through on an old approval |
| Verdict names the commit | "Approved" means whatever was pushed last |
| Guard as git hook, in the build and in the review | One missed secret or name in a public history can't be taken back |
| Checks that fail closed | A broken check looks like a passed one |
| Settings read from the main checkout | A branch switches off the check that judges it |
| Protected files | An agent that is stuck repairs the gate instead of the code |
| State in tickets, git and pull requests | A new session starts from memory and repeats or skips work |
| `NEEDS INPUT:` | A blocked agent guesses or finds a way around |

## Known limits
Say these to the owner when setting up. The harness is a strong guardrail, not a sandbox.
1. **The command hook reads text.** A script that calls the build, a program that starts another one, or a connector that opens a pull request gets through. It also refuses harmless commands that only mention a forbidden one. Split such a command or use the Edit tool; don't reword it to get past the hook.
2. **Git hooks are local.** Another clone, or a shell that doesn't say it belongs to an agent, is not restricted. Branch protection on the server is the real lock.
3. **A verdict is a comment.** Any agent that can comment could write one; only the rules forbid it.
4. **The guard finds what it has a pattern for.** It doesn't read images, and it can't know a name nobody listed. It is no replacement for a secret scanner on the server.
5. **Agents write without compiling.** They invent APIs that are newer than their training. A finished reference module and skills that copy from it help most.
6. **One build shows many errors at once**, and a failing lower module hides the rest. The quick build of the shared ticket keeps the rounds few.
7. **Many agents cost many tokens.** Width comes from independent tickets, not from the number of agents.

## Moving it to another agent tool
| Part here | The other tool needs |
|---|---|
| Sub-agents | Parallel workers in the background that can be messaged later |
| `.claude/hooks/pre-bash.sh` | A veto on each shell command. The hook reads JSON from standard input: `tool_input.command`, and `agent_id` only for a sub-agent. Exit 2 refuses. No such hook: give workers no shell |
| `AGENT_SHELL_VARS` in `.claude/config.sh` | A variable the tool sets in its shells, so the git hooks can tell an agent from the owner |
| `CLAUDE.md`, `agents/`, `skills/` | Its own instruction files. The pages are plain Markdown; point its start page at `.claude/CLAUDE.md` |
| Git hooks and scripts | Nothing, they are plain git and bash |

# Setting the harness up

For a person or an agent. `.claude/bin/setup.sh check` prints what is still missing; the harness is ready when it says `ready`.

In the harness's own repository nothing is filled in: its blanks are meant for projects. The README there says how to change it.

Needs: git with a remote `origin`, bash 3.2 or newer, python3 3.8 or newer, the GitHub command line tool `gh`, and an agent tool that has sub-agents and a hook before each shell command. The files are written for Claude Code; `.claude/docs/design.md` says what another tool must offer.

## 1. Copy
From a clone of the harness: `.claude/bin/setup.sh into <project folder>`. It never overwrites. It lists files that exist already: merge those by hand, and get the owner's yes for `settings.json`, because it changes permissions.

## 2. Fill in
An agent can do this part: read the project first, ask only what the files don't say.

| File | What |
|---|---|
| `.claude/config.sh` | `TICKET_KEY`, `TRACKER`, `BASE_BRANCH`, the build functions (examples below), `BUILDERS`, `LOCAL_FILES`, and what the guard refuses or lets pass |
| `.claude/CLAUDE.md` | The project in two sentences and its code rules |
| `.claude/docs/product.md`, `.claude/docs/architecture.md` | What it must do and how it is built. Link existing docs instead of repeating them |
| `.claude/docs/decisions.md` | What the owner has decided |
| `.claude/settings.json` | `"../<project folder>-worktrees"` in `additionalDirectories`; a `Read(...)` line in `deny` for each file that holds real keys |
| `.claude/local/guard-patterns.sh` | Written by the owner, never committed: `PRIVATE_RE='client name\|codename'`, an extended regular expression of names that must never be published. Nothing to hide: `PRIVATE_RE=''` |
| `.claude/local/config.sh` | Optional, this machine only: `GIT_NAME` and `GIT_EMAIL` pin the commit identity, `OTHER_AUTHORS=("Name <address>")` lets a teammate's commits pass, `export` lines set tool paths |

The full build is whatever CI runs: read the CI workflow first. No tests, linter or CI yet? Creating them is the first ticket. The gate is only as good as what it runs.

A project that exists already: run `.claude/bin/guard.sh tree` once. It lists the tracked files it would refuse. Clean them up, or let the owner allow them in `.claude/config.sh` (`MORE_DOT_FOLDERS`, `ASSISTANT_NAMES_OK`).

GitHub issues as the tracker: create the labels once, `gh label create "in progress"` and `gh label create "in review"`.

### Build examples
Examples only; keep what fits. A module is whatever one agent can own without sharing files: a package, a crate, a folder with its tests.

Node:
```bash
build_quick()  { local m; for m in "$@"; do npm run lint -w "$m"; npm test -w "$m"; done; }
build_full()   { npm ci; npm run lint; npm test; npm run build; }
build_format() { npx prettier --write .; }
machine_needs() { command -v node > /dev/null || echo "node"; }
```
Python:
```bash
build_quick()  { pytest "$@"; }
build_full()   { ruff check .; mypy .; pytest; }
build_format() { ruff format .; }
```
Rust:
```bash
build_quick()  { local m; for m in "$@"; do cargo test -p "$m"; done; }
build_full()   { cargo fmt --check; cargo clippy --all-targets -- -D warnings; cargo test --workspace; }
build_format() { cargo fmt; }
```
Go:
```bash
build_quick()  { local m; for m in "$@"; do go test "./$m/..."; done; }
build_full()   { test -z "$(gofmt -l .)"; go vet ./...; go test ./...; }
build_format() { gofmt -w .; }
```
Gradle:
```bash
build_quick()  { local m; for m in "$@"; do ./gradlew "$m:check"; done; }
build_full()   { ./gradlew build; }
build_format() { ./gradlew spotlessApply; }
```

## 3. Install and publish
The owner, in their own terminal, in the main checkout:
```bash
.claude/bin/setup.sh                    # git hooks, then the list of what is missing
git add .claude && git commit -m "Add development harness"
git push origin <base branch>
```
Agents are refused here on purpose: the gates belong to the owner. Git hooks are per clone: every clone runs `setup.sh` once.

Also the owner, on the server: allow only rebase merges, delete merged branches, and protect the base branch (pull request and green checks required) if the plan offers it. That lock holds even where a local hook doesn't run.

### Another hook manager
If git reads its hooks from another folder (`core.hooksPath`, used by Husky and others), the installed hooks never run. Put this line into that folder's `pre-commit`, `commit-msg` and `pre-push`, with the hook's own name:
```bash
"$(git worktree list --porcelain | sed -n '1s/^worktree //p')/.claude/bin/guard.sh" pre-commit "$@" || exit 1
```
`setup.sh check` keeps reporting the other folder; that line is then expected.

## 4. Prove that it works
An untested gate is decoration. Start the agent session in the project's root folder, then:
1. `.claude/bin/selftest.sh`: every line says `ok`.
2. `.claude/bin/harness-check.py`: no line says `FAIL`.
3. Ask a sub-agent to run `.claude/bin/verify.sh full`: refused with the harness's message. If it runs, the session has not loaded the hooks.
4. The main session runs the same: green. Break a test on purpose: red.
5. From an agent's shell, commit on the base branch: refused.

Then ask for the first small ticket and watch it go through every step.

## Project skills
The harness has no skill for your stack. Write one when agents do the same thing repeatedly and differently: build a screen or endpoint, change the database, start the product and look at it. First answer the questions in `.claude/docs/skills-register.md`. Take samples from code that compiles, under the path of their file in backticks: `.claude/bin/harness-check.py` then reports when the code moves on.

## Public repository
Decide now whether the harness is tracked there. Taking it out later means rewriting history. To keep it local, list `.claude/` in `.git/info/exclude`; `setup.sh check` then reports the ignore rule, which is expected.

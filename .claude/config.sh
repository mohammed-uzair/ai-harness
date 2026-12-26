# Settings of the harness: the one file that fits it to a project.
# Every script and hook reads it from the main checkout, so a branch can't change its own checks.
# It is the owner's file. Agents may propose a change, only the owner publishes it. Keep it valid for bash 3.2.

# --- Repository ---
# Every ticket branch starts here and merges into it.
BASE_BRANCH="main"
# Prefix of the ticket keys: "ABC" for ABC-12. Your tracker has bare numbers (GitHub issues)? Choose one, such as "ISSUE".
TICKET_KEY=""
# github, jira, linear or other: which column of .claude/docs/tickets.md applies.
TRACKER="github"

# --- Build ---
# Each function runs at the top of the checkout and stops at the first command that fails.
# Ready examples for several stacks are in .claude/docs/setup.md.
build_quick()  { not_configured build_quick; }     # fast check of the modules given as arguments
build_full()   { not_configured build_full; }      # everything CI runs
build_format() { not_configured build_format; }    # formats the code in place; ":" if there is no formatter
build_env()    { :; }                              # exports the build needs on every machine
# What a machine must have. Print one line for each thing that is missing; setup.sh shows it.
machine_needs() { :; }
# The lines worth showing from the log of a failed build.
ERROR_RE='(^|[^a-z])error([^a-z]|$)|ERROR|FAILED|FAIL |AssertionError|Traceback|panicked|What went wrong'
# Untracked files a new ticket worktree needs a copy of, such as a local settings file. They are copied unread.
LOCAL_FILES=()
# What sub-agents must not start: a program, or a program and words that follow it ("npm run").
# The list covers common tools. Add yours; verify.sh is always refused.
BUILDERS=(
  make cmake ninja bazel gradle gradlew mvn mvnw sbt xcodebuild fastlane
  "npm run" "npm test" "npm t" "npm ci" "npm install" "npm i" "npm exec" yarn pnpm bun tsc vite webpack jest vitest playwright cypress
  "cargo build" "cargo check" "cargo clippy" "cargo test" "cargo run" "go build" "go test" "go vet" "go run" "go install"
  pytest tox nox mypy "python -m pytest" "python -m unittest" "python -m build" "python -m tox" "python -m mypy"
  "swift build" "swift test" "swift run" "dotnet build" "dotnet test" "dotnet run" "dotnet publish"
  "bundle exec" rake "mix test" "mix compile" "docker build" "docker compose" "docker-compose"
)

# --- Guard: what must never be published ---
# More file names that must stay untracked, as an extended regular expression. Keys, key stores and .env files are always refused.
# This value is an example from a mobile app; replace it with your own.
PRIVATE_FILES_RE='keystore\.properties|google-services\.json|local\.properties'
# Top-level dot folders the repository tracks besides .claude and .github, without the dot: (husky vscode).
# Any other one is refused, because it usually holds a tool's local data.
MORE_DOT_FOLDERS=()
# Paths outside .claude/ and CLAUDE.md that may name AI assistants and models, for example a product built on such an API.
ASSISTANT_NAMES_OK=()
# More paths whose changes only the owner may push, such as ".github/workflows". The harness's own gates are always on the list.
MORE_PROTECTED=()

# --- Agents ---
# Variables your agent tool sets in its shells and that the owner's terminal never has. They switch the limits for agents on.
# CLAUDECODE always counts; add the ones of other tools, separated by spaces.
AGENT_SHELL_VARS=""
# Model and effort every agent file must name; harness-check.py compares them. Empty: each file chooses for itself.
AGENT_MODEL="sonnet"
AGENT_EFFORT="medium"

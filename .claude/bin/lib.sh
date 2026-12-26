# Sourced by the scripts in .claude/bin and by the hooks: finds the main checkout and loads the settings.
_lib="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")" && pwd)"
# Always the main checkout, also when a script runs from a ticket worktree or inside a git hook.
HARNESS_ROOT="$(env -u GIT_DIR -u GIT_WORK_TREE -u GIT_COMMON_DIR git -C "$_lib" worktree list --porcelain 2>/dev/null | sed -n '1s/^worktree //p')"
[ -n "$HARNESS_ROOT" ] || HARNESS_ROOT="${_lib%/.claude/bin}"
WORKTREES_DIR="$HARNESS_ROOT-worktrees"
# Untracked, only in the main checkout: config.sh, guard-patterns.sh and the build queue.
LOCAL_DIR="$HARNESS_ROOT/.claude/local"

not_configured() { echo "$1 is not set. Fill it in in .claude/config.sh; examples: .claude/docs/setup.md" >&2; return 64; }

# The only identity allowed to commit. $LOCAL_DIR/config.sh can pin it; without it the configured one counts.
GIT_NAME="$(git -C "$HARNESS_ROOT" config user.name)"
GIT_EMAIL="$(git -C "$HARNESS_ROOT" config user.email)"
# Teammates whose commits may be in a branch, as "Name <address>". Set in $LOCAL_DIR/config.sh.
OTHER_AUTHORS=()
# This machine first, then the tracked settings: a local file can't loosen what the project has set.
for _file in "$LOCAL_DIR/config.sh" "$HARNESS_ROOT/.claude/config.sh"; do
  if [ -f "$_file" ]; then
    # An old bash reports some errors and still exits 0, so any output counts.
    if ! _error="$(bash -n "$_file" 2>&1)" || [ -n "$_error" ]; then echo "$_file has an error: $_error" >&2; return 1; fi
    . "$_file"
  elif [ "$_file" != "$LOCAL_DIR/config.sh" ]; then
    echo "no $_file: the main checkout must be on a commit that has the harness" >&2; return 1
  fi
done

# True in an agent's shell. The owner's own terminal is never restricted to a branch.
agent_shell() {
  local name
  for name in CLAUDECODE ${AGENT_SHELL_VARS:-}; do case "${!name:-0}" in 0) ;; *) return 0 ;; esac; done
  return 1
}

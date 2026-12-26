#!/bin/bash
# Puts the harness into a project and prepares a machine. Safe to run again.
#   setup.sh into <project>   copy the harness into a project; never overwrites a file
#   setup.sh                  install the git hooks of this project, then check
#   setup.sh check            only check: prints what is missing, exit 1 if anything is
# The hooks of every worktree live in the main checkout's .git and call .claude/bin/guard.sh there.
set -euo pipefail
BIN="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

if [ "${1:-}" = into ]; then
  from="${BIN%/bin}"
  to="$(git -C "${2:?name the project folder}" rev-parse --show-toplevel)" || exit 1
  [ "$to/.claude" != "$from" ] || { echo "that is the harness itself" >&2; exit 64; }
  skipped=""
  copy() { # $1 file $2 path in the project
    if [ -e "$to/$2" ]; then skipped="$skipped  $2"$'\n'; else mkdir -p "$(dirname "$to/$2")"; cp -p "$1" "$to/$2"; fi
  }
  while IFS= read -r file; do copy "$file" ".claude/${file#"$from"/}"; done < <(
    find "$from" \( -path "$from/local" -o -path "$from/secrets" -o -name __pycache__ \) -prune -o -type f ! -name .DS_Store ! -name 'settings.local.json' -print)
  # The licence asks for a copy to stay with the files.
  [ ! -f "$from/../LICENSE" ] || [ -e "$to/.claude/LICENSE" ] || cp "$from/../LICENSE" "$to/.claude/LICENSE"
  echo "copied into $to/.claude"
  [ -z "$skipped" ] || printf 'already there, merge by hand:\n%s' "$skipped"
  echo "next: fill in .claude/config.sh and the {{blanks}} (.claude/docs/setup.md), then run .claude/bin/setup.sh in the project"
  exit 0
fi

. "$BIN/lib.sh" || exit 1
GUARD="$HARNESS_ROOT/.claude/bin/guard.sh"
HOOKS="$(cd "$HARNESS_ROOT" && cd "$(git rev-parse --git-common-dir)" && pwd)/hooks"
missing=0
need() { echo "MISSING  $1"; missing=1; }
note() { echo "optional $1"; }

case "${1:-install}" in
  install)
    [ -x "$GUARD" ] || { echo "no $GUARD: the main checkout must be on a commit that has it" >&2; exit 1; }
    mkdir -p "$HOOKS" "$LOCAL_DIR"
    for mode in pre-commit commit-msg pre-push; do
      hook="$HOOKS/$mode"
      if [ -e "$hook" ] && ! grep -q 'guard\.sh' "$hook"; then
        echo "$hook is not ours; not replacing it. Make it also call: \"$GUARD\" $mode \"\$@\"" >&2; exit 1
      fi
      printf '#!/bin/bash\nexec "%s" %s "$@"\n' "$GUARD" "$mode" > "$hook"
      chmod +x "$hook"
    done
    echo "ok       git hooks installed" ;;
  check) ;;
  *) sed -n '2,6p' "$0" >&2; exit 64 ;;
esac

# --- The gates ---
for mode in pre-commit commit-msg pre-push; do
  grep -qF "\"$GUARD\" $mode" "$HOOKS/$mode" 2>/dev/null && [ -x "$HOOKS/$mode" ] || need "git hook $mode that calls $GUARD: run setup.sh"
done
other="$(git -C "$HARNESS_ROOT" config core.hooksPath || true)"
[ -z "$other" ] || need "git reads its hooks from '$other', not from $HOOKS: see 'Another hook manager' in .claude/docs/setup.md"
command -v python3 > /dev/null || need "python3, which the hooks need"
[ -n "$GIT_NAME" ] && [ -n "$GIT_EMAIL" ] || need "commit identity (git user.name and user.email): the owner sets it"
[ -f "$LOCAL_DIR/guard-patterns.sh" ] || need "$LOCAL_DIR/guard-patterns.sh: the owner writes one line, PRIVATE_RE='client|codename' (names that must never be published), or PRIVATE_RE='' if there are none"
! git -C "$HARNESS_ROOT" check-ignore -q .claude/config.sh || need "an ignore rule hides .claude: 'git check-ignore -v .claude/config.sh' names it"

# --- The settings ---
git -C "$HARNESS_ROOT" show-ref -q --verify "refs/remotes/origin/$BASE_BRANCH" || need "origin/$BASE_BRANCH: add the remote 'origin' and push the base branch (BASE_BRANCH in .claude/config.sh)"
[[ "$TICKET_KEY" =~ ^[A-Za-z][A-Za-z0-9]*$ ]] || need "TICKET_KEY in .claude/config.sh"
for f in build_quick build_full build_format; do
  case "$(declare -f $f)" in ''|*not_configured*) need "$f in .claude/config.sh" ;; esac
done
blanks="$(cd "$HARNESS_ROOT" && grep -rlF '{{' .claude --include='*.md' --exclude-dir=local --exclude-dir=skills | sort | tr '\n' ' ')" || true
[ -z "$blanks" ] || need "blanks {{...}} to fill in: $blanks"
grep -qF "\"../$(basename "$WORKTREES_DIR")\"" "$HARNESS_ROOT/.claude/settings.json" ||
  need "\"../$(basename "$WORKTREES_DIR")\" in permissions.additionalDirectories of .claude/settings.json, so agents may work in the worktrees"

# --- This machine ---
while IFS= read -r line; do [ -z "$line" ] || need "$line"; done < <(machine_needs)
command -v gh > /dev/null && gh auth status > /dev/null 2>&1 || need "GitHub CLI, signed in: the owner runs 'gh auth login'"
[ -f "$LOCAL_DIR/config.sh" ] || note "$LOCAL_DIR/config.sh: settings of this machine (GIT_NAME and GIT_EMAIL to pin the identity, OTHER_AUTHORS, exports for the build)"
[ $missing = 0 ] && echo "ok       ready"
exit $missing

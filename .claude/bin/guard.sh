#!/bin/bash
# Blocks anything that must never be published.
# Usage:
#   guard.sh pre-commit                 staged changes + identity
#   guard.sh commit-msg <file>          commit message
#   guard.sh pre-push                   reads git's pre-push stdin
#   guard.sh range <base> [head]        every commit and added line in base..head
#   guard.sh text <file>                pull request title/body, release notes, any text to publish
#   guard.sh tree                       every tracked file in the current checkout
#   guard.sh protected <base> [head]    lists changes that only the owner may publish
set -u
export LC_ALL=C
. "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/lib.sh" || { echo "GUARD BLOCKED: the settings can't be read, so nothing was checked" >&2; exit 1; }

# Names of assistants, vendors and models, and attribution phrases.
AI_RE='claude|anthropic|chatgpt|openai|copilot|gemini|cursor\.(sh|com|ai)|codex|co-authored-by|generated (with|by) .*(ai|agent|assistant|llm)|ai[- ](generated|assisted)|🤖'
MODEL_RE='(^|[^a-z])(sonnet|opus|haiku|llm|subagent)([^a-z]|$)'
# Names of people, clients, projects and former brands. The pattern itself must not be published, so it lives in an untracked file.
PRIVATE_RE=''
PATTERNS="$LOCAL_DIR/guard-patterns.sh"
[ -f "$PATTERNS" ] && . "$PATTERNS"
SECRET_RE='AIza[0-9A-Za-z_-]{30,}|-----BEGIN [A-Z ]*PRIVATE KEY|gh[pousr]_[0-9A-Za-z]{30,}|github_pat_[0-9A-Za-z_]{30,}|glpat-[0-9A-Za-z_-]{20,}|(AKIA|ASIA)[0-9A-Z]{16}|xox[abeoprs]-[0-9A-Za-z-]{10,}|(sk|rk)[-_](live|ant|proj)[-_][0-9A-Za-z_-]{16,}|npm_[0-9A-Za-z]{36}|(store|key)Password *= *"[^"$]+"|(STORE|KEY)_PASSWORD *= *[^ $]+'
# Home folders of macOS, Windows and Linux. "/home/" counts only at the start of a path: web projects have folders of that name.
PATH_RE='/[U]sers/[A-Za-z0-9._-]+/|[A-Za-z]:[\\]+[U]sers[\\]+[A-Za-z0-9]|(^|[^A-Za-z0-9._/-]|file://)/[h]ome/[A-Za-z0-9._-]+/'
# Users that containers and CI machines have, so these paths name nobody.
PUBLIC_HOME_RE='/[h]ome/(runner|node|app|appuser|ubuntu|vscode)/'
FILE_RE='(^|/)([^/]*\.(jks|keystore|p12|pfx|pem|key)|id_(rsa|dsa|ecdsa|ed25519)|\.env[^/]*|AGENTS\.md|\.mcp\.json|settings\.local\.json|\.DS_Store'"${PRIVATE_FILES_RE:+|$PRIVATE_FILES_RE}"')(/|$)|^\.claude/(secrets|local)/|(^([^.]|\.[^c]).*/)CLAUDE[^/]*(/|$)|^CLAUDE\.(local|[^/]*\.local)[^/]*$'
# The only top-level dot folders that may be tracked. Any other one holds a tool's local data.
DOT_FOLDERS='claude|github'
for p in ${MORE_DOT_FOLDERS[@]+"${MORE_DOT_FOLDERS[@]}"}; do DOT_FOLDERS+="|$p"; done
# The harness may name assistants and models; every other check applies to it too.
HARNESS=(':(top).claude' ':(top)CLAUDE.md')
OUTSIDE=(':(top)' ':(top,exclude).claude' ':(top,exclude)CLAUDE.md')
for p in ${ASSISTANT_NAMES_OK[@]+"${ASSISTANT_NAMES_OK[@]}"}; do HARNESS+=(":(top)$p"); OUTSIDE+=(":(top,exclude)$p"); done
BIN=(':(exclude)*.png' ':(exclude)*.webp' ':(exclude)*.jar')
# What protects the repository. Agents may propose a change; the owner reads and pushes it. Any case: the file system may ignore it.
PROTECTED=(':(top,icase).claude/config.sh' ':(top,icase).claude/bin'
  ':(top,icase,glob)**/.claude/settings*.json' ':(top,icase,glob)**/.claude/hooks' ':(top,icase,glob)**/.claude/hooks/**'
  ':(top,icase,glob)**/.githooks/**' ':(top,icase,glob)**/.husky/**')
for p in ${MORE_PROTECTED[@]+"${MORE_PROTECTED[@]}"}; do PROTECTED+=(":(top,icase)$p"); done

# Checks run inside pipelines (subshells), so failures are recorded in a file: a variable would be lost.
FLAG="$(mktemp "${TMPDIR:-/tmp}/guard.XXXXXX")" || exit 1
trap 'rm -f "$FLAG"' EXIT
# $1 message $2 details $3 how many lines of them to show
fail() { echo x >> "$FLAG"; echo "GUARD BLOCKED: $1" >&2; [ -n "${2:-}" ] && printf '%s\n' "$2" | head -n "${3:-5}" | cut -c1-160 | sed 's/^/    /' >&2; return 0; }

# A check that can't run must not look like one that passed.
check_patterns() {
  local re
  for re in "$PRIVATE_RE" "$FILE_RE"; do
    printf 'x\n' | grep -aqE "${re:-x}" 2>/dev/null
    [ $? -lt 2 ] || fail "a pattern in config.sh or guard-patterns.sh is not a valid regular expression, so nothing was checked"
  done
  [ -f "$PATTERNS" ] && return 0
  if agent_shell; then fail "no $PATTERNS: private names can't be checked (recovery guide, 'Guard')"
  else echo "guard: no $PATTERNS, so private names are not checked" >&2; fi
}
# $1 label $2 pattern $3 message, stdin text. An empty pattern checks nothing.
match() { local hit; [ -n "$2" ] || return 0; hit="$(grep -aniE "$2")" && fail "$1: $3" "$hit"; return 0; }
home_paths() { sed -E "s#$PUBLIC_HOME_RE##g" | grep -aE "$PATH_RE"; }
check_text() { # $1 label, stdin text
  local text; text="$(cat)"
  printf '%s\n' "$text" | match "$1" "$AI_RE" "assistant/vendor name or attribution"
  printf '%s\n' "$text" | match "$1" "$MODEL_RE" "model or agent wording"
  printf '%s\n' "$text" | check_code "$1" harness
}
check_code() { # $1 label $2 "harness" allows assistant names, stdin added lines
  local text hit; text="$(cat)"
  [ "${2:-}" = harness ] || printf '%s\n' "$text" | match "$1" "$AI_RE" "assistant/vendor name or attribution"
  printf '%s\n' "$text" | match "$1" "$PRIVATE_RE" "private name"
  printf '%s\n' "$text" | grep -aqE -e "$SECRET_RE" && fail "$1: looks like a secret (value not shown)"
  hit="$(printf '%s\n' "$text" | home_paths)" && fail "$1: absolute home path" "$hit"
  return 0
}
check_files() { # stdin file names that exist after the change
  local names hit; names="$(cat)"
  hit="$(printf '%s\n' "$names" | grep -aiE "$FILE_RE")" && fail "file must not be tracked" "$hit"
  hit="$(printf '%s\n' "$names" | grep -aE '^\.[^/]+/' | grep -avE "^\.($DOT_FOLDERS)/")" && fail "folder must not be tracked" "$hit"
  printf '%s\n' "$names" | match "file name" "$PRIVATE_RE" "private name"
  return 0
}
check_ident() { # $1 label $2 "Name <email>"
  [ "$2" = "$GIT_NAME <$GIT_EMAIL>" ] || fail "$1 is '$2', expected '$GIT_NAME <$GIT_EMAIL>'"
}
check_author() { # like check_ident, and a known teammate passes
  local other
  for other in ${OTHER_AUTHORS[@]+"${OTHER_AUTHORS[@]}"}; do [ "$2" != "$other" ] || return 0; done
  check_ident "$1" "$2"
}
# Prints the commits of $1..$2 as "<base id>..<head id>". An end that names no commit would leave nothing
# to check, and nothing to check looks like a pass.
span() {
  local base head
  base="$([ -n "$1" ] && git rev-parse -q --verify "$1^{commit}" 2>/dev/null)" || { fail "base '$1' is not a commit, so nothing was checked"; return 1; }
  head="$([ -n "$2" ] && git rev-parse -q --verify "$2^{commit}" 2>/dev/null)" || { fail "head '$2' is not a commit, so nothing was checked"; return 1; }
  echo "$base..$head"
}
check_protected() { # $1 base $2 head. Every commit counts, also one that a later commit undoes.
  local range hit; range="$(span "$1" "$2")" || return 0
  hit="$(git log -m --full-history --no-renames --format= --name-only "$range" -- "${PROTECTED[@]}")" || { fail "can't read the commits $1..$2"; return 0; }
  [ -z "$hit" ] || fail "protected files changed; the owner reads and pushes these" "$(printf '%s\n' "$hit" | sort -u)" 1000
}
# Only the added lines of a diff. The file header (up to @@) also has lines that start with a plus.
added() { awk '/^diff /{head=1} /^@@/{head=0; next} !head && /^\+/{print substr($0, 2)}'; }
DIFF=(--no-ext-diff --no-textconv --no-color --text -U0)
names() { git -c core.quotePath=false "$@"; }

check_commits() { # $* commit ids
  local sha short committer
  for sha in "$@"; do
    short="$(git rev-parse --short "$sha")"
    git log -1 --format='%B' "$sha" | check_text "message of $short"
    check_author "author of $short" "$(git log -1 --format='%an <%ae>' "$sha")"
    committer="$(git log -1 --format='%cn <%ce>' "$sha")"
    [ "$committer" = "GitHub <noreply""@github.com>" ] || check_author "committer of $short" "$committer"
    git -c log.showRoot=true show --format= "${DIFF[@]}" "$sha" -- "${OUTSIDE[@]}" "${BIN[@]}" | added | check_code "added lines in $short"
    git -c log.showRoot=true show --format= "${DIFF[@]}" "$sha" -- "${HARNESS[@]}" "${BIN[@]}" | added | check_code "added harness lines in $short" harness
    names -c log.showRoot=true show --format= --name-only --diff-filter=ACMR "$sha" | check_files
  done
}
check_range() { # $1 base $2 head
  local range list; range="$(span "$1" "$2")" || return 0
  list="$(git rev-list "$range")" || { fail "can't read the commits $1..$2"; return 0; }
  [ -n "$list" ] || echo "guard: no commits in $1..$2" >&2
  check_commits $list
}

case "${1:-}" in pre-commit|commit-msg|pre-push|range|text|tree) check_patterns ;; esac
# From a subfolder git would look at that folder only.
case "${1:-}" in pre-commit|pre-push|range|protected|tree) cd "$(git rev-parse --show-toplevel)" || exit 1 ;; esac
case "${1:-}" in
  pre-commit)
    check_ident "author"    "$(git var GIT_AUTHOR_IDENT    | sed -E 's/ [0-9]+ [+-][0-9]+$//')"
    check_ident "committer" "$(git var GIT_COMMITTER_IDENT | sed -E 's/ [0-9]+ [+-][0-9]+$//')"
    names diff --cached --name-only --diff-filter=ACMR | check_files
    git diff --cached "${DIFF[@]}" -- "${OUTSIDE[@]}" "${BIN[@]}" | added | check_code "staged lines"
    git diff --cached "${DIFF[@]}" -- "${HARNESS[@]}" "${BIN[@]}" | added | check_code "staged harness lines" harness
    branch="$(git symbolic-ref --short -q HEAD || true)"
    [ "$branch" = "$BASE_BRANCH" ] && agent_shell && fail "agents don't commit on '$branch'; use a ticket branch in its own worktree (.claude/bin/worktree.sh)"
    ;;
  commit-msg) grep -v '^#' "$2" | check_text "commit message" ;;
  pre-push)
    while read -r _ local_sha remote_ref remote_sha; do
      case "$local_sha" in *[!0]*) ;; *) continue ;; esac   # branch deletion
      printf '%s\n' "$remote_ref" | check_text "branch name"
      [ "$remote_ref" = "refs/heads/$BASE_BRANCH" ] && agent_shell && fail "agents don't push $BASE_BRANCH; it changes only by merging a reviewed pull request"
      if git cat-file -e "$remote_sha^{commit}" 2>/dev/null; then base="$remote_sha"
      elif base="$(git merge-base "origin/$BASE_BRANCH" "$local_sha" 2>/dev/null)"; then :
      elif ! agent_shell && ! git show-ref -q --verify "refs/remotes/origin/$BASE_BRANCH"; then
        # The owner's first push to an empty remote: everything is new, so everything is checked.
        check_commits $(git rev-list "$local_sha"); continue
      else fail "$remote_ref shares no commit with origin/$BASE_BRANCH, so what is new can't be checked"; continue; fi
      check_range "$base" "$local_sha"
      if agent_shell; then check_protected "$base" "$local_sha"; fi
    done ;;
  range) check_range "${2:-}" "${3-HEAD}" ;;
  protected) check_protected "${2:-}" "${3-HEAD}" ;;
  text)  [ -r "${2:-}" ] || { echo "GUARD BLOCKED: can't read '${2:-}'" >&2; exit 1; }
    check_text "$2" < "$2" ;;
  tree)
    names ls-files | check_files
    git ls-files -z -- "${OUTSIDE[@]}" | xargs -0 grep -aIniE "$AI_RE${PRIVATE_RE:+|$PRIVATE_RE}" /dev/null 2>/dev/null | check_code "tracked files"
    [ -z "$PRIVATE_RE" ] || git ls-files -z -- "${HARNESS[@]}" | xargs -0 grep -aIniE "$PRIVATE_RE" /dev/null 2>/dev/null | check_code "harness files" harness
    hit="$(git ls-files -z | xargs -0 grep -aIlE -e "$SECRET_RE" /dev/null 2>/dev/null)"
    [ -n "$hit" ] && fail "secret in (value not shown)" "$hit"
    hit="$(git ls-files -z | xargs -0 grep -aInE "$PATH_RE" /dev/null 2>/dev/null | home_paths)"
    [ -n "$hit" ] && fail "absolute home path" "$hit"
    ;;
  *) sed -n '2,10p' "$0"; exit 64 ;;
esac
[ ! -s "$FLAG" ] || { echo "Fix the content. Never bypass this with --no-verify." >&2; exit 1; }

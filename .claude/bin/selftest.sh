#!/bin/bash
# Tries every gate of this harness in a throwaway project with a local remote, a fake build and a fake gh.
#   selftest.sh [--no-build] [empty folder]   exit 0 only if every case behaves
# --no-build leaves the cases out that start verify.sh; a sub-agent uses it, the main session runs everything.
# Nothing outside the folder is changed, and nothing is sent anywhere. Run it after changing a script or hook.
set -uo pipefail
SOURCE="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
build=1; [ "${1:-}" != --no-build ] || { build=0; shift; }
DIR="${1:-$(mktemp -d "${TMPDIR:-/tmp}/harness-selftest.XXXXXX")}"
mkdir -p "$DIR" && [ -z "$(ls -A "$DIR")" ] || { echo "$DIR is not empty" >&2; exit 64; }
DIR="$(cd "$DIR" && pwd -P)"
# No setting of this machine may change a result. HOME also works for a git that is too old for GIT_CONFIG_GLOBAL.
mkdir "$DIR/home" "$DIR/tools"
export HOME="$DIR/home" XDG_CONFIG_HOME="$DIR/home" GIT_CONFIG_NOSYSTEM=1 VERIFY_QUEUE_POLL=1 PATH="$DIR/tools:$PATH"
unset GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_AUTHOR_NAME GIT_AUTHOR_EMAIL GIT_COMMITTER_NAME GIT_COMMITTER_EMAIL VERIFY_QUEUE_PID
export CLAUDECODE=1    # an agent's shell; owner() is the other side
owner() { CLAUDECODE=0 "$@"; }
printf '#!/bin/bash\ncase "$1 $2" in "auth status") exit 0 ;; "pr list") cat "%s/merged" ;; *) exit 1 ;; esac\n' "$DIR" > "$DIR/tools/gh"
chmod +x "$DIR/tools/gh"; : > "$DIR/merged"

pass=0; failed=0
expect() { # $1 name $2 expected exit $3 text the output must contain, rest command
  local name="$1" want="$2" text="$3" got; shift 3
  "$@" > "$DIR/last.log" 2>&1; got=$?
  if [ "$got" = "$want" ] && { [ -z "$text" ] || grep -qF -e "$text" "$DIR/last.log"; }; then pass=$((pass + 1)); echo "ok   $name"
  else failed=$((failed + 1)); echo "FAIL $name (exit $got, wanted $want and '$text')"; tail -8 "$DIR/last.log" | sed 's/^/       /'; fi
}

# The names the guard has to find. Split like the other samples below, so that this file passes the guard itself.
NAME="Ac""me"; WORD="zeb""ra"; NAMES="$(printf '%s' "$NAME" | tr '[:upper:]' '[:lower:]')|$WORD"
P="$DIR/project"; R="$DIR/remote.git"
# symbolic-ref rather than `init -b`, which older git lacks.
git init -q --bare "$R" && git -C "$R" symbolic-ref HEAD refs/heads/main
git init -q "$P" && cd "$P" && git symbolic-ref HEAD refs/heads/main || exit 1
git config user.name Tester; git config user.email tester@example.invalid
git remote add origin "$R"
echo base > app.txt

echo "--- setup"
for f in "$SOURCE"/bin/*.sh "$SOURCE"/hooks/*.sh "$SOURCE/config.sh"; do expect "valid bash: ${f##*/}" 0 "" bash -n "$f"; done
expect "copies into a project" 0 "copied into" "$SOURCE/bin/setup.sh" into "$P"
echo "# mine" >> .claude/docs/decisions.md
expect "a second copy lists what is there" 0 ".claude/docs/decisions.md" "$SOURCE/bin/setup.sh" into "$P"
expect "and overwrites nothing" 0 "# mine" tail -n 1 .claude/docs/decisions.md
# From here on the shipped defaults, whatever the project this runs in has filled in.
cat >> .claude/config.sh <<'EOF'
BASE_BRANCH="main"; TICKET_KEY=""; ASSISTANT_NAMES_OK=(allowed); MORE_PROTECTED=(guarded); MORE_DOT_FOLDERS=(sample); AGENT_SHELL_VARS="OTHER_AGENT"
PRIVATE_FILES_RE='local\.settings'
LOCAL_FILES=(local.settings)
machine_needs() { :; }
build_full() { not_configured build_full; }
EOF
for text in "git hook pre-commit" "guard-patterns.sh" "origin/main" "TICKET_KEY" "build_full" "additionalDirectories"; do
  expect "check reports: $text" 1 "$text" .claude/bin/setup.sh check
done
expect "worktree.sh needs a ticket prefix" 64 "TICKET_KEY is not set" .claude/bin/worktree.sh new ABC-1 x
# A fake build that fails when a file named broken exists. The first command fails and the second succeeds,
# so this also proves that a build stops at the first failure.
cat >> .claude/config.sh <<'EOF'
TICKET_KEY="ABC"
BUILDERS+=(fakebuild)
build_quick()  { echo "quick $*"; }
build_full()   { test ! -e broken; echo "full build"; }
build_format() { :; }
EOF
find .claude -name '*.md' ! -path '*/skills/*' -exec perl -pi -e 's/\{\{.*?\}\}/filled/g' {} +
perl -pi -e 's/"additionalDirectories": \[.*\]/"additionalDirectories": ["..\/project-worktrees"]/' .claude/settings.json
.claude/bin/setup.sh > "$DIR/setup.log" 2>&1
expect "no patterns file: an agent is refused" 1 "private names can't be checked" .claude/bin/guard.sh text app.txt
expect "no patterns file: the owner is warned" 0 "are not checked" owner .claude/bin/guard.sh text app.txt
echo "PRIVATE_RE='$NAMES'" > .claude/local/guard-patterns.sh
git add -A
expect "agent's commit on the base branch refused" 1 "agents don't commit on 'main'" git commit -qm "Initial"
expect "owner's first commit passes the guard" 0 "" owner git commit -qm "Initial"
expect "agent's push to the base branch refused" 1 "agents don't push main" git push -q origin main
expect "owner's first push to an empty remote" 0 "" owner git push -q origin main
git fetch -q origin
expect "setup is ready" 0 "ready" .claude/bin/setup.sh
expect "harness check passes" 0 "ok" python3 -I .claude/bin/harness-check.py
git config core.hooksPath .other
expect "another hook manager is reported" 1 "git reads its hooks from '.other'" .claude/bin/setup.sh check
git config --unset core.hooksPath
printf '#!/bin/bash\necho theirs\n' > .git/hooks/pre-commit
expect "a foreign hook is not replaced" 1 "not ours" .claude/bin/setup.sh
expect "and stays as it was" 0 "theirs" cat .git/hooks/pre-commit
rm .git/hooks/pre-commit; .claude/bin/setup.sh > /dev/null

echo "--- command hook"
hook() { # $1 command $2 agent id (empty: main session)
  python3 -c 'import json,sys; d={"tool_input":{"command":sys.argv[1]}}; a=sys.argv[2]; a and d.update(agent_id=a); print(json.dumps(d))' "$1" "$2" |
    .claude/hooks/pre-bash.sh
}
show() { printf '%s' "${1//$'\n'/ \\n }"; }
expect "main session may build" 0 "" hook ".claude/bin/verify.sh full" ""
expect "main session may push a ticket branch" 0 "" hook "git push -u origin ticket/abc-1-fix" ""
expect "main session may merge" 0 "" hook "gh pr merge 1 --rebase" ""
for c in ".claude/bin/verify.sh full" "make" "cd x && ./gradlew build" "bash -c 'fakebuild'" "bash -x .claude/bin/verify.sh full" \
         "npm --silent run build" "npm test" "npx jest" "cargo test -p a" "python3.12 -m pytest" "uv run --frozen pytest" \
         "env A=1 timeout 5 make" "env -u A make" "xargs -I X make X" "sudo -u me make" "find . -name x -exec make {} +" \
         'echo "$(fakebuild)"' 'echo `fakebuild`' 'B=./fakebuild; $B test' 'N=npm; $N test' "eval 'make all'" \
         $'bash <<EOF\nmake test\nEOF' $'git status\nfakebuild' $'make \\\n all' "echo it's && make "; do
  expect "sub-agent may not build: $(show "$c")" 2 "never build" hook "$c" agent1
done
for c in "gh pr create --fill" "gh -R o/r pr merge 3 --rebase" "G=gh; \$G pr merge 3" "gh api -X PUT repos/o/r/pulls/3/merge" \
         "gh api repos/o/r/git/refs/heads/main -X PATCH -f sha=1" "gh api graphql -f query='mutation{mergePullRequest}'" \
         "git push" "git -C ../x push origin HEAD:x"; do
  expect "sub-agent may not publish: $(show "$c")" 2 "Only the main session" hook "$c" agent1
done
for c in "git status" "grep -n gradlew README.md" "cat Makefile" "cargo doc" "npm view left-pad" "gh pr view 3" "gh pr checks 3" \
         "gh pr comment 3 --body-file x" "gh api repos/o/r/pulls" "git stash list" "git commit -m 'Make the push faster'"; do
  expect "sub-agent allowed: $(show "$c")" 0 "" hook "$c" agent1
done
for c in "git push --force origin x" "git push -f" "git push -uf origin x" "git push origin +x" "git push --force-with-lease" "git push --mirror" \
         $'git push \\\n --force'; do
  expect "force push refused: $(show "$c")" 2 "No force pushes" hook "$c" ""
done
for c in "git commit --no-verify -m x" "git commit --no-veri -m x" "git commit -n -m x" "git commit -anm x" "git push --no-verify" \
         "git -c core.hooksPath=/dev/null commit -m x" "git config core.hookspath x"; do
  expect "skipping the git hooks refused: $c" 2 "hooks must run" hook "$c" ""
done
for c in "CLAUDECODE=0 git push origin main" "unset CLAUDECODE; git push" "env -u CLAUDECODE git push" "env -i git push" "OTHER_AGENT= git push" "X_GATE=1 git push"; do
  expect "hiding the agent refused: $c" 2 "Don't" hook "$c" ""
done
expect "git clean -x refused" 2 "local files" hook "git clean -fdx" ""
expect "unreadable input refused" 2 "can't be checked" bash -c 'echo nonsense | .claude/hooks/pre-bash.sh'
cp .claude/config.sh "$DIR/config.sh"; echo 'broken=(' >> .claude/config.sh
expect "broken settings refuse every command" 2 "settings can't be read" hook "git status" ""
expect "broken settings stop the guard" 1 "nothing was checked" .claude/bin/guard.sh tree
cp "$DIR/config.sh" .claude/config.sh

echo "--- ticket worktree"
echo "port=1" > local.settings; echo "local.settings" >> .git/info/exclude
expect "a wrong key is refused" 64 "worktree.sh new" .claude/bin/worktree.sh new XYZ-1 small
expect "new worktree" 0 "project-worktrees/abc-1" .claude/bin/worktree.sh new ABC-1 small
W="$DIR/project-worktrees/abc-1"
expect "on its own branch" 0 "ticket/abc-1-small" git -C "$W" branch --show-current
expect "with the untracked settings" 0 "port=1" cat "$W/local.settings"
expect "the same call again gives the same folder" 0 "abc-1" .claude/bin/worktree.sh new abc-1 small
cd "$W" || exit 1

echo "--- guard, before a commit"
refuse() { # $1 name $2 file $3 content $4 message
  mkdir -p "$(dirname "$2")"; printf '%s\n' "$3" > "$2"; git add -f -- "$2"
  expect "refused: $1" 1 "$4" git commit -qm "Add file"
  git reset -q --hard
}
refuse "home folder" a.txt 'p=/Us''ers/someone/x' "absolute home path"
refuse "home folder on Linux" a.txt 'p="/ho''me/someone/x"' "absolute home path"
refuse "home folder on Windows" a.txt 'p=C:\Us''ers\someone' "absolute home path"
refuse "access token" a.txt "t=gh""p_$(printf 'a%.0s' $(seq 36))" "looks like a secret"
refuse "private key" a.txt '-----BEGIN RSA PRIV''ATE KEY-----' "looks like a secret"
refuse "secret in the harness" .claude/docs/x.md "k=AK""IAABCDEFGHIJKLMNOP" "looks like a secret"
refuse "assistant's name in code" a.txt "written with Cla""ude" "assistant/vendor name"
refuse "private name" a.txt "for $NAME" "private name"
refuse "private name in the harness" .claude/docs/x.md "for $NAME" "private name"
refuse "private name as a file name" "$WORD.txt" "x" "private name"
refuse "line that looks like a diff header" a.txt "++ for $NAME" "private name"
refuse ".env file" conf/.env.local "A=1" "file must not be tracked"
refuse "key store" x.p12 "x" "file must not be tracked"
refuse "file named in config.sh" local.settings "x" "file must not be tracked"
refuse "local harness file" .claude/local/notes "x" "file must not be tracked"
refuse "tool folder" .tool/x "x" "folder must not be tracked"
printf 'p="/ho''me/runner/x"\nimport src/home/page/x\nClass: src/ho''me/list/\n' > a.txt; git add a.txt
expect "allowed: CI user and a source folder named home" 0 "" git commit -qm "Add file"
mkdir .sample allowed; echo x > .sample/x; echo "Cla""ude" > allowed/x; git add .sample allowed
expect "allowed: what config.sh names" 0 "" git commit -qm "Add samples"
echo x >> a.txt; git add a.txt
expect "refused: attribution in the message" 1 "assistant/vendor name" git commit -qm "Change file" -m "Co-Auth""ored-By: X"
expect "refused: model in the message" 1 "model or agent wording" git commit -qm "Change file with so""nnet"
expect "refused: home folder in the message" 1 "absolute home path" git commit -qm "Change /Us""ers/someone/x"
expect "refused: another author" 1 "author is" git commit -qm "Change file" --author "Other <other@example.invalid>"
expect "allowed: clean commit" 0 "" git commit -qm "Change file"

echo "--- guard, commits and pushes"
expect "clean range" 0 "" "$P/.claude/bin/guard.sh" range origin/main HEAD
expect "unknown base is not a pass" 1 "nothing was checked" "$P/.claude/bin/guard.sh" range origin/nothing HEAD
expect "empty base is not a pass" 1 "nothing was checked" "$P/.claude/bin/guard.sh" range "" HEAD
expect "missing text file is not a pass" 1 "can't read" "$P/.claude/bin/guard.sh" text nothing
mkdir sub; expect "whole tree passes, also from a subfolder" 0 "" bash -c 'cd sub && "$0" tree' "$P/.claude/bin/guard.sh"
expect "ticket branch may be pushed" 0 "" git push -q -u origin ticket/abc-1-small
expect "but not to the base branch" 1 "agents don't push main" git push -q origin HEAD:main
expect "sync refuses a pushed branch" 1 "is pushed" "$P/.claude/bin/worktree.sh" sync ABC-1
# A commit made around the hooks, and undone by the next one, still counts.
hooks="$P/.git/hooks"; mv "$hooks" "$hooks.off"
echo "for $NAME" > leak.txt; git add leak.txt; git commit -qm "Add leak"; git rm -q leak.txt; git commit -qm "Remove leak"
expect "a leak that a later commit removes" 1 "private name" "$P/.claude/bin/guard.sh" range origin/main HEAD
git reset -q --hard HEAD~2
echo "# x" >> .claude/hooks/pre-bash.sh; git commit -qam "Edit hook"; git revert --no-edit HEAD > /dev/null; git commit -q --amend -m "Undo hook edit"
mv "$hooks.off" "$hooks"
expect "a hook change is listed, also when undone" 1 ".claude/hooks/pre-bash.sh" "$P/.claude/bin/guard.sh" protected origin/main HEAD
expect "and an agent can't push it" 1 "protected files changed" git push -q origin HEAD
git reset -q --hard HEAD~2
for f in .claude/config.sh .claude/bin/guard.sh .claude/settings.json guarded/x; do
  mkdir -p "$(dirname "$f")"; echo " " >> "$f"; git add "$f"; git commit -qm "Edit settings"
  expect "protected: $f" 1 "$f" "$P/.claude/bin/guard.sh" protected origin/main HEAD
  git reset -q --hard HEAD~1
done
echo "PRIVATE_RE='$NAMES|('" > "$P/.claude/local/guard-patterns.sh"
expect "a broken pattern is not a pass" 1 "not a valid regular expression" "$P/.claude/bin/guard.sh" tree
echo "PRIVATE_RE='$NAMES'" > "$P/.claude/local/guard-patterns.sh"
echo 'OTHER_AUTHORS=("Other <other@example.invalid>"); BASE_BRANCH=elsewhere' > "$P/.claude/local/config.sh"
expect "a local file can't change the base branch" 1 "agents don't push main" git push -q origin HEAD:main
rm "$P/.claude/local/config.sh"

echo "--- clean up"
echo dirty > b.txt
expect "uncommitted work is kept" 1 "uncommitted work" "$P/.claude/bin/worktree.sh" done ABC-1
rm b.txt
expect "unmerged work is kept" 1 "is not merged" "$P/.claude/bin/worktree.sh" done ABC-1
git rev-parse HEAD > "$DIR/merged"
cd "$P" || exit 1
expect "merged worktree is removed" 0 "" .claude/bin/worktree.sh done ABC-1
expect "with its folder" 1 "" test -e "$W"

if [ $build = 1 ]; then
  echo "--- build"
  expect "quick" 0 "BUILD OK" .claude/bin/verify.sh quick app
  expect "quick without a module" 64 "name at least one module" .claude/bin/verify.sh quick
  expect "format" 0 "BUILD OK" .claude/bin/verify.sh format
  expect "full, with the guard" 0 "BUILD OK" .claude/bin/verify.sh full
  touch broken
  expect "the first failing command fails the build" 1 "FAILED" .claude/bin/verify.sh full
  rm broken
  echo "for $NAME" > leak.txt; git add leak.txt
  expect "green build, dirty tree" 1 "private name" .claude/bin/verify.sh full
  git rm -q --cached leak.txt; rm leak.txt
  .claude/bin/verify.sh run sleep 4 > "$DIR/first.log" 2>&1 &
  sleep 1
  expect "a second build waits" 0 "QUEUED: 1" .claude/bin/verify.sh run true
  wait
  : > .claude/local/build-queue/t.1.999999
  expect "a dead build in the queue is skipped" 0 "BUILD OK" .claude/bin/verify.sh run true
  expect "the queue is empty again" 0 "" bash -c '! ls .claude/local/build-queue/t.* 2> /dev/null'
  expect "logs and queue stay out of git" 0 "" bash -c '[ -z "$(git status --porcelain)" ]'
else echo "--- build: left out (--no-build)"; fi

echo "$pass passed, $failed failed. Folder: $DIR"
[ $failed -eq 0 ]

#!/bin/bash
# Stops an agent from going around the repository rules. Exit 2 blocks the call and tells the agent why.
# Any failure of a check blocks, so it can't be skipped by breaking it.
input="$(cat)"
deny() { echo "$1" >&2; exit 2; }
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
. "$here/../bin/lib.sh" || deny "The harness settings can't be read, so no command can be checked. Restore .claude/config.sh in the main checkout with the Edit tool."
builders="$(printf '%s\n' ${BUILDERS[@]+"${BUILDERS[@]}"})"
cmd="$(printf '%s' "$input" | HARNESS_BUILDERS="$builders" python3 -I "$here/subagent-check.py")"
case $? in
  0) ;;
  3) deny "Subagents never build, test or install: no verify.sh and no build tool. Report what needs checking; the main session builds. Only writing text that names them? Use the Write or Edit tool." ;;
  4) deny "Only the main session pushes, opens and merges pull requests. Report that the branch is ready." ;;
  *) deny "This command can't be checked, so it is refused. The hooks need python3 (3.8 or newer)." ;;
esac
has() { printf '%s' "$cmd" | grep -qE "$1"; }
printf '%s' "$cmd" | grep -qiE 'git .*--no-veri|core\.hookspath|git .*commit( .*)? -[a-z]*n[a-z]*( |$)' && deny "The git hooks must run. Fix what the guard reports."
has '_GATE=' && deny "No variable opens a gate. Don't set one."
for name in CLAUDECODE ${AGENT_SHELL_VARS:-}; do
  has "$name=|(unset|-u|--unset=?).*$name" && deny "The guard tells an agent's shell by $name. Don't change it."
done
has '(^|[^[:alnum:]_-])env +(-[[:alpha:]]*i|- |--ignore-environment)' && deny "The guard tells an agent's shell by its environment. Don't clear it."
has 'git .*push .*(--force|--mirror|-f( |$)|\+)|git .*push( .*)? -[a-zA-Z]*f[a-zA-Z]*( |$)' && deny "No force pushes."
has 'git .*clean .*-[a-zA-Z]*[xX]' && deny "git clean -x would delete the harness's local files. Delete the folders you mean, by name."
exit 0

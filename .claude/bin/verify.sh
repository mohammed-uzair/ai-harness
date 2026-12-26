#!/bin/bash
# The only way agents run builds, so every result is comparable. What they do is defined in .claude/config.sh.
#   verify.sh quick <module> [module...]   fast check of the named modules
#   verify.sh full                         what CI runs, then the guard over every file; required before a pull request
#   verify.sh format                       formats the code
#   verify.sh run <command...>             any other build command, in the same environment and queue
# Run it from inside the ticket's worktree. Full log: .claude/local/verify.log there.
# One build at a time across all worktrees: a later call waits its turn, first come, first served.
set -uo pipefail
. "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/lib.sh" || exit 1
TOP="$(git rev-parse --show-toplevel)" && cd "$TOP" || exit 1
LOG=.claude/local/verify.log
mkdir -p "$(dirname "$LOG")" "$LOCAL_DIR" || exit 1
# Keeps logs and the queue out of git status, also on a branch without the harness.
for d in "$(dirname "$LOG")" "$LOCAL_DIR"; do [ -f "$d/.gitignore" ] || echo '*' > "$d/.gitignore"; done
run() {
  echo "\$ $*" | tee "$LOG"
  # Not inside if or ||: that would switch set -e off in the build function and hide an early failure.
  ( set -e; build_env; "$@" ) >> "$LOG" 2>&1; local rc=$?
  if [ $rc -ne 0 ]; then
    echo "FAILED (exit $rc). Relevant lines:"
    { grep -nE "$ERROR_RE" "$LOG" || tail -n 15 "$LOG"; } | head -40
    echo "Full log: $TOP/$LOG"
  else echo "BUILD OK"; fi
  return $rc
}
# The queue is one file per caller, t.<number>.<pid>, in the main checkout. The lowest live number builds.
# There is no separate lock to take over: a ticket whose process is gone is simply deleted.
QUEUE="$LOCAL_DIR/build-queue"; TICKET=""
alive() {
  local cmd; cmd="$(ps -ww -p "$1" -o command= 2>/dev/null)"
  case "$cmd" in *verify.sh*) return 0 ;; '') kill -0 "$1" 2>/dev/null ;; *) return 1 ;; esac   # else the PID was reused
}
number() { local n="${1##*/t.}"; echo "${n%%.*}"; }
acquire() {
  local f max n mine clash ahead said=""
  # Called from inside a run that already has its turn: waiting would deadlock.
  if [ -n "${VERIFY_QUEUE_PID:-}" ]; then
    for f in "$QUEUE"/t.*."$VERIFY_QUEUE_PID"; do [ -e "$f" ] && alive "$VERIFY_QUEUE_PID" && return 0; done
  fi
  mkdir -p "$QUEUE" || exit 1
  trap '[ -z "$TICKET" ] || rm -f "$TICKET"' EXIT
  trap 'exit 129' HUP; trap 'exit 130' INT; trap 'exit 143' TERM
  # Take max+1, then back off if anyone holds that number or a higher one, so nobody can slip in ahead.
  while :; do
    max=0
    for f in "$QUEUE"/t.*; do [ -e "$f" ] || continue; n="$(number "$f")"; [ "$n" -le "$max" ] || max=$n; done
    mine=$((max + 1)); TICKET="$QUEUE/t.$mine.$$"; : > "$TICKET" || exit 1
    clash=0
    for f in "$QUEUE"/t.*; do
      [ -e "$f" ] && [ "$f" != "$TICKET" ] && [ "$(number "$f")" -ge "$mine" ] && clash=1
    done
    [ $clash = 1 ] || break
    rm -f "$TICKET"; sleep "0.$((RANDOM % 9 + 1))"
  done
  while :; do
    ahead=0
    for f in "$QUEUE"/t.*; do
      [ -e "$f" ] && [ "$(number "$f")" -lt "$mine" ] || continue
      if alive "${f##*.}"; then ahead=$((ahead + 1)); else rm -f "$f"; fi
    done
    [ $ahead -gt 0 ] || break
    if [ -z "$said" ] || [ $((SECONDS - said)) -ge "${VERIFY_QUEUE_NOTICE:-60}" ]; then
      echo "QUEUED: $ahead build(s) ahead. Waiting is normal; don't start a second one."; said=$SECONDS
    fi
    sleep "${VERIFY_QUEUE_POLL:-5}"
  done
  export VERIFY_QUEUE_PID=$$
}
case "${1:-}" in
  quick) [ $# -gt 1 ] || { echo "name at least one module"; exit 64; } ;;
  run)   [ $# -gt 1 ] || { echo "name a command"; exit 64; } ;;
  full|format) ;;
  *) sed -n '2,8p' "$0"; exit 64 ;;
esac
acquire
case "$1" in
  quick)  shift; run build_quick "$@" ;;
  format) run build_format ;;
  run)    shift; run "$@" ;;
  full)   run build_full; rc=$?; [ $rc -eq 0 ] || exit $rc
    "$HARNESS_ROOT/.claude/bin/guard.sh" tree ;;
esac

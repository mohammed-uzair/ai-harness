---
name: write-tests
description: Writes tests that fail when behaviour breaks, and checks recorded snapshots. Use when a ticket asks for tests, behaviour changed, a bug is fixed, or a snapshot check fails.
---
Test behaviour through public results: return values, state, output, what a user sees, calls that reach a fake. Use fakes, not mocks: a test that only checks which method was called passes while the product is broken.

Copy the style, helpers and place of the tests in the reference module (`.claude/docs/architecture.md`). A new helper goes where the others are, in a ticket whose "Files" include it.

A sub-agent writes the tests but runs nothing. The main session runs them and records snapshots; then open every new or changed snapshot of your module and commit it.

## Cover at least
First use, success, empty, failure with and without earlier content, retry, wrong input, the same action twice, and every bug the ticket lists. A layer that talks to a network or a store also gets: timeout, a broken answer, and a restart in the middle.

## Names
A sentence that states the behaviour: "a failed refresh keeps the content and reports the error". For a bug, name the correct behaviour, not the bug number.

## Keep them stable
- No test reads the real clock, the network, a random number or the order of a set. Inject them.
- No sleep. Wait for a condition or control the time.
- Each test creates its own data and leaves nothing behind.

## Snapshots
Recorded output (images, JSON, rendered text) is accepted as correct, so a wrong one hides the bug. Look at each one before it is committed. Record again only when the change is intended, and never raise the allowed difference to get green.

## Show that a test can fail
Name in your report, for each new test, the line whose removal breaks it. The main session breaks that line, sees the test fail and restores it. A test that stays green proves nothing: strengthen it.

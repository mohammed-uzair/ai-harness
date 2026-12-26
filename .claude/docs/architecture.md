# Architecture rules

What code must look like. A change of a rule changes this page in the same ticket.

## Modules
{{MODULES: a table with each module or folder and what is in it. Mark one as the reference: finished, reviewed, and the one to copy from.}}

## Who may depend on whom
{{DEPENDENCY RULES: what may import what, and the check that fails the build when it is broken.}}

## Errors, data and time
{{CONVENTIONS: how errors travel, where data is mapped, how time and randomness are injected so that tests control them.}}

## Services
{{SERVICES: what runs where (server, CI, releases, analytics) and who may touch it. Names of settings and secrets, never their values. "None" is a fine answer.}}

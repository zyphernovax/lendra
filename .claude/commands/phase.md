---
description: Run one build phase from docs/playbook.md
argument-hint: [phase id, e.g. 5 or 16a]
---
Read phase $ARGUMENTS in docs/playbook.md, every spec section listed for it in the Read first table (from docs/spec.md), and docs/decisions.md and docs/progress.md.
First, in plan mode: list the files you will create, the tests you will write first, and the done-when checks. Wait for my approval.
Then write failing tests, implement, run forge fmt, forge build and forge test, and report in five lines: what changed, test results, open questions, risks, next step.

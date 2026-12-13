# Progress

Claude Code updates this file at the end of each session.

## Done
- 2026-12-13: The original playbook doc was split into docs/spec.md and docs/playbook.md, with the review changes applied and logged in docs/decisions.md.
- 2026-12-13: Review decisions made: R-N and R-O accepted, check order confirmed (oracle last in borrow), R-L playbook extras reverted, original doc moved to docs/archive/. Nothing committed yet.

- 2026-12-13: Setup files created: CLAUDE.md, .claude/settings.json, hooks (fmt.sh, revised tests.sh), commands (phase, review, gate), agents (security-reviewer, spec-checker), .gitignore. Hooks exit 0 until Foundry and foundry.toml exist. Nothing committed yet.

## In progress
- Setup: Step F smoke test not run yet (needs a restarted session; checks 4 and 5 need Foundry installed).

## Next
- Install Foundry (and later Slither, Aderyn, pytest; CLAUDE.md says ask before installing).
- Restart Claude Code, run Step F (section 3 of docs/archive/, plus: a second stop gets through the Stop hook, and `/phase 16a` resolves).
- Task 0: verify the feed numbers in spec 4.7.
- Phase 1.

## Open questions
- None.

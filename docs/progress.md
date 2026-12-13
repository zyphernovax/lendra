# Progress

Claude Code updates this file at the end of each session.

## Done
- 2026-12-13: The original playbook doc was split into docs/spec.md and docs/playbook.md, with the review changes applied and logged in docs/decisions.md.
- 2026-12-13: Review decisions made: R-N and R-O accepted, check order confirmed (oracle last in borrow), R-L playbook extras reverted, original doc moved to docs/archive/.
- 2026-12-13: Setup files created and committed (009170b): CLAUDE.md, .claude/ settings, hooks, commands and agents, .gitignore.
- 2026-12-13: Phase 1 done.
  - Foundry project with solc 0.8.39; forge-std v1.18.0 and OpenZeppelin v5.7.0 as submodules, pinned in foundry.lock.
  - Default and ci profiles (fuzz 256 and 10000; ci invariant runs 256, depth 100).
  - Folder layout with .gitkeep files.
  - GitHub Actions: fmt, build and ci-profile tests; Slither runs only once src/ has contracts.
  - Chain (Sepolia with mocks) and compiler confirmed in docs/decisions.md.
  - Step F smoke test passed: CLAUDE.md loads; the phase, review and gate commands are listed; /phase passes its argument; the format hook reformats on edit; the Stop hook blocks once on a failing test and lets the second stop through.

## In progress
- Push phase 1 to origin and confirm CI is green (needs approval for git push).

## Next
- Task 0 (yours): verify the Chainlink feed numbers in spec 4.7, starting with whether ETH/BTC exists; record them in docs/decisions.md. Must be done before the phase 2 gate.
- Install pytest before phase 2 (CLAUDE.md: ask first).
- Phase 2: Python reference model.

## Open questions
- Step F check 6 (reading .env is blocked) not exercised yet; the deny rule is in .claude/settings.json.
- The VS Code slash-command picker submits /phase without an argument; type `/phase N` in full.

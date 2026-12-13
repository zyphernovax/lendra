# Lending Market: isolated, immutable, Foundry

## What this is
One isolated lending market (one loan token, one collateral token). Portfolio and learning build.
Never deploy with real funds. Source of truth: @docs/spec.md. Build phases: @docs/playbook.md
File and contract names are fixed in spec 4.6; events, errors and storage in 4.8; check order in 4.12.
Defaults for open decisions are in spec 4.10 and their status in docs/decisions.md. They are proposals: ask me when a value is missing or unconfirmed.
Changes from review are tagged (R-x) in the spec and explained in docs/decisions.md.
docs/archive/ is superseded. Never build from it.

## Commands
- Build: `forge build`
- Test: `forge test -vvv`   (CI fuzz profile: `FOUNDRY_PROFILE=ci forge test`)
- Coverage: `forge coverage`
- Format: `forge fmt`
- Static analysis: `slither .` and `aderyn`
- Python model: `pytest model/`

## Workflow rules
- One phase per session. Start in plan mode, show the plan, wait for approval.
- Tests first: write failing tests from docs/spec.md, then implement.
- A phase is done only when `forge fmt --check`, `forge build` and `forge test` pass.
- Commit after each phase: `phase N: summary`. Never commit failing tests.
- Never edit docs/spec.md silently. Propose spec changes in chat and log them in docs/decisions.md.
- At the end of each session, update docs/progress.md: done, in progress, next, open questions.
- Ask before installing any package or tool.

## Security rules (non-negotiable)
- Never read balanceOf for accounting. Use internal totals only.
- Every state-changing function: accrue interest, check, update state, transfer last. Reentrancy guard on every entry point.
- Check order for every function is in spec 4.12; the model and the code must follow it.
- Every token transfer uses SafeERC20.
- Rounding always favors the protocol (spec 4.5).
- Never add upgradeability, a donate function, an unrestricted admin function, or any function that moves user funds.
- Never delete, skip or weaken a test to make it pass. If a test fails, explain the root cause first and ask me.
- Never invent addresses, feed IDs, heartbeats, price bounds or token addresses. Ask me; I verify them against official docs.
- Oracle and parameter code: derive from the spec, then verify against independent data.
- Never read or edit .env, keys or anything under secrets/.

## Style
- Solidity 0.8.x pinned in foundry.toml, custom errors, NatSpec on external functions.
- Test names: test_Function_Behavior.

## Done criteria
Each phase has a done-when list in docs/playbook.md. If it is unclear, ask.

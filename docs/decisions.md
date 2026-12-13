# Decisions

This is the only route for changing docs/spec.md. Claude Code proposes a change in chat; once you approve it, log it here and then edit the spec. Defaults in spec 4.10 are not final until they are marked confirmed below.

## Changes from review (2026-12-13)

These changes came from a review of the original playbook, made while it was split into docs/spec.md (section 4) and docs/playbook.md (section 5 and the quality gates). The spec and playbook mark each change with its ID, for example **(R-A)**. **Status: reviewed and confirmed 2026-12-13.** All changes are kept except the playbook extras under R-L, which were reverted. R-N and R-O were added during that review.

### Spec changes

| ID | Change | Where | Why |
| --- | --- | --- | --- |
| R-A | Liquidation sequence reordered: dust sweep, then bad-debt write-off, then the no-dust rule only if collateral remains. A full repayment burns all of the borrower's debt shares. The bad-debt write-off is capped at total borrow assets. New invariant 14: no liquidatable position is ever stuck | spec 4.2 rule 4; 4.4; 4.5 steps 4 to 7; 4.11 | In the old order the no-dust rule (step 5) ran before the write-off. An underwater position, for example debt 150 USDC against collateral worth 120 USDC, could not be fully liquidated: seizing all collateral left about 37 USDC of debt, which is below `minDebt`, so the call reverted. Partial liquidations shrank the position until no liquidation could succeed, and the bad debt was never recognized. Separately, `toSharesDown(debt)` can leave one share after a full repayment, which also tripped the no-dust rule. The cap at B prevents an underflow from rounding |
| R-B | `setFee` and `setFeeRecipient` accrue interest before changing anything | spec 4.2 rule 2; 4.11; 4.12 | Without it, a new fee applies to interest earned before the change, and a new recipient collects fees owed to the old one |
| R-C | Pause cooldown: the guardian cannot pause a function again until `pausedUntil + pauseDuration`; nothing extends a running pause; `unpause` sets the deadline to the current time, not 0. New error `PauseCooldown` | spec 4.1; 4.2 rule 9; 4.8; 4.10; 4.11; 4.12 | The old text said a pause "lapses unless the owner renews it", but nothing stopped the guardian from pausing again the moment it lapsed. A stolen bot key could keep borrowing frozen indefinitely |
| R-D | View functions added: `expectedTotals`, `supplyAssetsOf`, `debtOf`, `borrowLimitOf`, `liquidationLimitOf`, `isLiquidatable`. `IRateModel` gains `borrowRateView` | spec 4.1; 4.3; 4.6 | `borrowRate` is non-view, so no view function could compute accrued interest. The keeper, monitor and frontend all need current debt and health |
| R-G | New section 4.12: the order of checks in every function and the oracle adapter | spec 4.2 rule 2; 4.12 | The differential tests in phase 12 match reverts by error name. When several checks fail at once, the model and the contract must raise the same error first. The order is a proposal; change it in all three places together |
| R-J | Feed numbers in 4.7 must be verified in week 1, starting with whether an ETH/BTC feed exists | spec 4.7; 4.10; playbook task 0 | They were written from memory and phase 9 depends on them. The secondary-price design falls apart if ETH/BTC is not available |
| R-K | Risk register additions: USDC pause, upgrade and blacklist; suppliers withdrawing ahead of bad debt; repay griefing; small positions not worth liquidating on L1 gas | spec 4.11 | These are real risks of this design that the register did not list. They are mostly accepted and documented rather than fixed |
| R-L | `SafeERC20` for all token transfers | spec 4.2 rule 2 | Standard practice; it costs nothing on USDC and WETH and protects against tokens that do not return a bool |
| R-M | New invariants 15 (no user lowers another user's position outside liquidation and bad debt) and 16 (`lastUpdate` never ahead of the block; accrual never lowers totals) | spec 4.4 | They cover isolation between users and the accrual function directly |
| R-N | `withdrawCollateral` skips the oracle and the limit check when the caller has zero debt shares, so debt-free users can exit during an oracle outage or the disputed state. Accepted 2026-12-13 | spec 4.2 rules 7 and 8; 4.4 invariant 13; 4.12; playbook phases 7 and 10 | With no debt there is nothing to health-check, and locking debt-free users in during an outage serves no purpose |
| R-O | `supply` reverts with `ZeroAmount` when it would mint zero shares. Accepted 2026-12-13 | spec 4.2 rule 1; 4.12; playbook phase 6 | Turns a silent loss to rounding into a clear error, as ERC-4626 vaults commonly do |
| R-G (confirmed) | Check order in 4.12 confirmed, with one change: in `borrow` the oracle moves after `BorrowCapExceeded`, `InsufficientLiquidity` and `BelowMinDebt`, just before `ExceedsBorrowLimit`. Decided 2026-12-13 | spec 4.12 | Read the oracle only where a limit check needs it: users see the real error when the oracle is down, and failing calls use less gas |

### Playbook changes

| ID | Change | Where | Why |
| --- | --- | --- | --- |
| R-F | The Python model uses integer floor and ceiling arithmetic that mirrors `mulDiv`. A separate `model/ideal.py` uses `Fraction` | Phase 2 | The old prompt said "using fractions", but phase 12 demands exact equality with Solidity, which only an integer model can give |
| R-G | Check order from spec 4.12 in every Solidity phase, the model and the vector generator | Phases 2, 5 to 10, 12 | See the spec change above |
| R-H | Deploy script: after `transferOwnership` to the timelock, the timelock schedules and executes `acceptOwnership()`. The script asserts `owner()` is the timelock and `pendingOwner()` is zero | Phase 17 | With Ownable2Step, ownership does not move until the new owner accepts. A timelock can only accept through its own schedule-and-execute flow |
| R-I | Phase 16 split into 16a (keeper and monitor, week 12) and 16b (one-page frontend, week 14, after the testnet gate). The separate indexer is dropped; the keeper and monitor read events and views directly. The timeline grows from 14 to 15 weeks, and the testnet gate now checks the flow through scripts rather than the frontend | Playbook header; phases 1, 16a, 16b, 17; gates | The old phase 16 (indexer, keeper, monitor and a full Next.js app) was several weeks of work squeezed into one at 10 to 15 hours a week |
| R-J | Task 0 added: you verify the feed numbers in week 1 | Playbook task 0; spec-frozen gate | See the spec change above |
| R-K | Tests added for the new risks: repay griefing (phase 7), suppliers exiting before bad debt and keeper profitability against `minDebt` (phase 14), README known limitations (phase 17) | Phases 7, 14, 16b, 17 | See the spec change above |
| ~~R-L~~ | **Reverted 2026-12-13.** Proposed: SECURITY.md, README limitations and a LICENSE check in phase 1; NatSpec as you go; `forge snapshot --check` in CI; optional Halmos proofs in phase 3. Phases 1, 3 and 15 are back to the original text. The spec change R-L (`SafeERC20`) is kept | Phases 1, 3, 15 | Not wanted for this build |
| R-A, R-C, R-M | New tests for the liquidation fix, the pause cooldown and invariants 14 to 16. Phase 13 gains a seventh exploit: the old liquidation order. Gate and phase counts updated from 13 to 16 invariants | Phases 2, 8, 10, 11, 13; gates | So each fix is pinned down by a test |

### Setup changes (apply when you create CLAUDE.md and .claude/)

These touch section 3 of the original playbook doc (docs/archive/), which was not split out. Apply them when you do the setup.

**R-E: the Stop hook must not trap tests-first work.** The original `tests.sh` exits with code 2 whenever tests fail. Each phase deliberately starts with failing tests, and several phases tell Claude Code to stop and ask you something, so the original hook could bounce it back over and over. The revised hook lets the second stop through. Claude Code passes `stop_hook_active: true` in the hook input when it is already continuing because of a Stop hook. It also skips the run while a `.claude/wip` flag file exists:

```bash
# .claude/hooks/tests.sh
#!/usr/bin/env bash
cd "$CLAUDE_PROJECT_DIR" || exit 0
input=$(cat)
# Second stop in a row: let Claude stop (for example to ask a question) instead of looping
printf '%s' "$input" | grep -Eq '"stop_hook_active"[[:space:]]*:[[:space:]]*true' && exit 0
# Deliberate red phase: touch .claude/wip to pause the hook, delete it when done
[ -f .claude/wip ] && exit 0
# Skip when no contract, test or script file has changed since the last commit
[ -z "$(git status --porcelain -- src test script)" ] && exit 0
out=$(forge test 2>&1) || { echo "$out" | tail -40 >&2; exit 2; }
```

Add `.claude/wip` to `.gitignore`. In setup Step F, check 5, also confirm that a second stop gets through. Field names and exit-code handling can change between Claude Code versions, so check the hooks docs.

**CLAUDE.md additions:**

```markdown
- Check order for every function is in spec 4.12; the model and the code must follow it.
- Every token transfer uses SafeERC20.
- Changes from review are tagged (R-x) in the spec and explained in docs/decisions.md.
```

**`/phase` command:** phase IDs now include `0`, `16a` and `16b`. `$ARGUMENTS` passes them through as text, so no change is needed, but check `/phase 16a` in Step F.

### Proposed, not applied

Raised during review but left out of the spec, because each one changes behavior and needs your decision.

None. All items raised in review have been decided.

## Defaults to confirm (from spec 4.10)

Change the status to `confirmed` (with the date) or `changed`, with a note. Claude Code must ask about any value still marked `unconfirmed`.

| Decision | Default | Confirm by | Status | Note |
| --- | --- | --- | --- | --- |
| Feed numbers in 4.7 | From memory | Week 1, task 0 | unconfirmed | Record each address, heartbeat, deviation and decimals, with a link |
| Chain | Ethereum Sepolia with mock feeds; real feeds only in mainnet-fork tests | Phase 1 | confirmed 2026-12-13 | |
| Compiler | Latest stable Solidity 0.8.x | Phase 1 | confirmed 2026-12-13 | Pinned to 0.8.39, the newest 0.8 patch. 0.9.0 exists but is a new major line; the spec pins 0.8.x and OpenZeppelin 5.7.0 targets 0.8 |
| Pause | 72 hours; guardian is a Safe, with an optional pause-only bot | Phase 8 | unconfirmed | |
| Pause cooldown | Equal to `pauseDuration` | Phase 8 | unconfirmed | R-C |
| Secondary oracle | Chainlink ETH/BTC x BTC/USD, tolerance 3 percent | Before phase 9 | unconfirmed | Depends on task 0 |
| Rate model | Base 0, kink 80 percent, 4 percent APR at the kink, 60 percent maximum | Phase 14 | unconfirmed | |
| Fee | 10 percent of interest, hard cap 25 percent | Phase 14 | unconfirmed | |
| `minDebt` and `dustCollateralValue` | 100 USDC and 5 USDC | Phase 14 | unconfirmed | Check against keeper profitability (R-K) |
| Caps | 100,000 USDC supply, 50 WETH collateral, 70,000 USDC borrow | Phase 14 | unconfirmed | |
| Oracle-disputed behavior | Block `borrow`, `withdrawCollateral` and `liquidate` | After phase 14 | unconfirmed | |
| Owner delay | `TimelockController`; 1 hour on Sepolia, 48 hours before mainnet; the Safe is proposer and executor; admin role renounced | Before phase 17 | unconfirmed | |
| Liquidity seed | 10 USDC to the dead address | Phase 17 | unconfirmed | |

## Decision log

Newest first. One entry per decision.

```markdown
### YYYY-MM-DD: <decision in one line>
- Context: <what prompted it, which phase>
- Options: <what was considered>
- Decision: <what was chosen>
- Evidence: <test, simulation, doc link>
- Spec sections changed: <4.x, or none>
```

# Lending Market: Build Playbook

The build runs as 18 phases plus one task of yours (task 0), over 15 weeks part-time: 13 weeks of work and two buffer weeks. Revised 2026-12-13 after review: changes are marked **(R-x)** and listed in docs/decisions.md under "Changes from review". Phase 16 is now split into 16a and 16b, which adds one week **(R-I)**.

Do the Claude Code setup first (section 3 of the original playbook doc (docs/archive/), with the setup changes in docs/decisions.md). Each phase runs in its own fresh session: `/clear`, then `/phase N`, approve the plan, let Claude write failing tests before code, run `/review` and `/gate`, then commit. The prompt shown is what the command asks Claude Code to do. Anything marked hand-check is yours: derive it independently before accepting it.

**For every phase that writes Solidity (R-G):** follow the check order in spec 4.12 and use `SafeERC20` for every token transfer.

**Read first.** Each phase prompt assumes Claude Code has read the spec sections below in `docs/spec.md` before it plans. The `/phase` command tells it to.

| Phase | Spec sections to read first |
| --- | --- |
| 0 | 4.7, 4.10 (task for you, not Claude Code) |
| 1 | None (setup and layout only) |
| 2 | 4.1, 4.2, 4.5, 4.12 |
| 3 | 4.5 |
| 4 | 4.5, 4.6 (`IRateModel`), 4.10 (rate parameters) |
| 5 | 4.1, 4.2 rules 1 and 2, 4.3 (views), 4.6, 4.8, 4.12 |
| 6 | 4.2 rules 1, 5 and 8; 4.5; 4.12 |
| 7 | 4.2 rules 3, 5 and 8; 4.3 (views); 4.5; 4.12 |
| 8 | 4.2 rules 2 and 9; 4.8 (pause cooldown); 4.10 (pause and owner delay); 4.12 |
| 9 | 4.2 rules 6 and 7; 4.6 (`IOracleAdapter`); 4.7; 4.12 |
| 10 | 4.2 rule 4; 4.5 (liquidation sequence); invariants 8, 11, 12 and 14 in 4.4; 4.12 |
| 11 | 4.4; 4.2 |
| 12 | 4.7; 4.9; 4.12 |
| 13 | 4.4; 4.11 |
| 14 | 4.1; 4.7; 4.10; 4.11 |
| 15 | All of docs/spec.md; 4.11 is the threat-model source |
| 16a | 4.3 (views); 4.8 (events); 4.7 |
| 16b | 4.3 (views); 4.8 (events); 4.11 (approvals, repay griefing) |
| 17 | 4.6 (`DeployAndSeed`); 4.7; 4.10 (owner delay, seed); 4.11 |

## Task 0: Verify the oracle numbers (week 1, yours) **(R-J)**

Not a Claude Code phase. Before phase 2, check every value in the spec 4.7 table against the Chainlink data feeds page: feed addresses on Ethereum mainnet, heartbeats, deviation thresholds and decimals for ETH/USD, USDC/USD, BTC/USD and ETH/BTC. First confirm that ETH/BTC exists with a usable heartbeat; if it does not, pick another secondary source and log the decision. Record the confirmed values and their source links in docs/decisions.md. The mocks in phases 9 and 12 then start from real numbers.

- Done when: every row in 4.7 is marked confirmed in docs/decisions.md, with a link.

## Phase 1: Repo, CI and Foundry config (week 1)

```text
Set up the Foundry project per CLAUDE.md. Install forge-std and OpenZeppelin contracts. Pin solc 0.8.x in foundry.toml (ask me which patch version). Add two profiles: default (fuzz 256 runs) and ci (fuzz 10000 runs, invariant runs 256, depth 100). Create the folder layout: src, src/libraries, src/interfaces, test/unit, test/fuzz, test/invariant, test/fork, test/exploits, test/mocks, test/vectors, script, model, bot, monitor, web, docs. There is no indexer folder: the keeper and monitor read events directly with viem. Add GitHub Actions running forge fmt --check, forge build, forge test with the ci profile, and slither. Add .gitignore for out, cache, .env and CLAUDE.local.md. Install nothing else.
```

- Done when: `forge build` passes on the empty skeleton, CI is green on push, and `/context` shows CLAUDE.md loaded.
- Commit: `phase 1: repo, CI, tooling`

## Phase 2: Python reference model (week 1)

```text
docs/spec.md already holds the canonical spec and the math appendix. Read it fully. Then write model/ in Python using integer arithmetic only, mirroring the Solidity: every division is an explicit floor or ceiling that matches OpenZeppelin Math.mulDiv with the rounding in spec 4.5. Do not use floats or Fraction in the exact model. Cover share conversions, accrual with fee shares, the kinked rate, price scaling, borrow and liquidation limits, LIF, the full liquidation sequence in the order of spec 4.5 (dust sweep, then bad debt, then the no-dust rule), the pause cooldown, and the check order in spec 4.12 so the model raises the same error the contract will. Separately, in model/ideal.py, compute the same quantities with Fraction, so the rounding error of the exact model can be measured. Add pytest tests with these hand-checked cases: 1 WETH at 3000 USD is worth 3000 USDC; at borrowLTV 75 percent and LLTV 80 percent the borrow limit is 2250 USDC and the liquidation limit is 2400 USDC; LIF at LLTV 80 percent is about 1.0638; supplying 1,000,000,000 USDC units into an empty market mints 10^15 shares; each rounding direction in the table; the stuck-liquidation case in spec 4.5 step 7 (debt 150 USDC, collateral worth 120 USDC) succeeds and writes off about 37.2 USDC as bad debt; a full liquidation by assets burns all debt shares. Write no Solidity yet, and do not write the vector generator until phase 12.
```

- Done when: `pytest model/` passes, every spec rule has a model function, and you re-derived two formulas by hand (hand-check). One of them should be the stuck-liquidation case.
- Commit: `phase 2: reference model`

## Phase 3: SharesMath library (week 2)

```text
Write src/libraries/SharesMath.sol with toSharesDown, toSharesUp, toAssetsDown and toAssetsUp using OpenZeppelin Math.mulDiv and virtual offsets 1e6 and 1. Tests first. Unit tests use values from the Python model. Fuzz tests: assets to shares to assets never returns more than the input; each rounding direction holds for any input; no overflow across realistic ranges; zero-supply behavior.
```

- Done when: fuzz passes at the ci profile and the library matches the model's values.
- Commit: `phase 3: shares math`

## Phase 4: Rate model (week 2)

```text
Write src/InterestRateModel.sol, a kinked model with immutable parameters, implementing IRateModel from spec 4.6: a non-view borrowRate and a view borrowRateView that returns the same value. Tests first: utilization 0, at the kink, at 100 percent, monotonic increase, exact match with the Python model, and borrowRateView equals borrowRate for fuzzed inputs. Add a mock stateful rate model proving a non-view model can be called during accrual.
```

- Done when: the curve matches the model to the last unit, the view and non-view rates agree, and the stateful mock works.
- Commit: `phase 4: interest rate model`

## Phase 5: Market skeleton, accrual and views (week 3)

```text
Write the skeleton of src/LendingMarket.sol: immutables from spec 4.1, constructor validation, storage, custom errors, events, ReentrancyGuard, SafeERC20, accrueInterest with fee shares, and the views in spec 4.3 that do not need the oracle (expectedTotals, supplyAssetsOf, debtOf). Validate: nonzero addresses; 0 < borrowLTV <= LLTV < WAD; fee within the cap; minDebt and caps set; token decimals read from the tokens. Create mock tokens with 6 and 18 decimals. Tests first: each bad constructor argument reverts; accrual matches the model over random time jumps; accruing twice in one block changes nothing; fee shares go to feeRecipient; each view equals the value read after accrueInterest() in the same block, after a random time jump.
```

- Done when: accrual matches the model, every constructor revert is tested, and the views match post-accrual state.
- Commit: `phase 5: market skeleton, accrual, views`

## Phase 6: Supply and withdraw (week 3)

```text
Implement supply and withdraw, with assets or shares variants (exactly one nonzero), the supply cap check, rounding per the spec and the check order in spec 4.12. Neither function reads the oracle. Tests first: deposit, wait, withdraw matches the model; withdraw everything by shares leaves zero; the first-depositor attack; deposit 1 wei then donate a large amount directly then a second user deposits (shares must not round to zero); withdraw reverts cleanly at 100 percent utilization; a direct donation does not change supplyCap behavior; a supply small enough to mint zero shares reverts with ZeroAmount; when several checks fail at once, the error is the first in spec 4.12.
```

- Done when: the empty-market and donation tests pass and nothing reads `balanceOf` for accounting.
- Commit: `phase 6: supply and withdraw`

## Phase 7: Collateral, borrow and repay (week 4)

```text
Implement supplyCollateral, withdrawCollateral, borrow and repay (assets or shares variants), and the views borrowLimitOf, liquidationLimitOf and isLiquidatable from spec 4.3. Use a mock oracle with a settable price. borrow and withdrawCollateral enforce borrowLimit. borrow also checks available liquidity and borrowCap. supplyCollateral checks collateralCap. borrow and repay leave debt at zero or at least minDebt. repay never reads the oracle, and withdrawCollateral reads it only when the caller has debt (spec 4.2 rule 8). Follow the check order in spec 4.12. Tests first: every revert path; borrowing exactly to borrowLimit leaves a position that is not liquidatable; repay all by shares ends at exactly zero even when interest accrues between quote and execution; repay all by shares still succeeds after a third party repays 1 wei on the borrower's behalf (repay griefing, spec 4.11); direct donations do not move any cap; the views agree with the limits the functions enforce.
```

- Done when: every happy path and revert path has a test, and `repay` and debt-free `withdrawCollateral` both work with the oracle reverting.
- Commit: `phase 7: collateral, borrow, repay`

## Phase 8: Roles, pause, expiry and cooldown (week 4)

```text
Implement owner (Ownable2Step, timelock-ready), guardian, pauseBorrow and pauseSupply with expiry and the cooldown in spec 4.8, and the owner setters. setFee and setFeeRecipient accrue interest before changing anything (spec 4.2 rule 2). Tests first: the guardian can do nothing except pause; a pause lapses after pauseDuration; the guardian cannot pause again until pausedUntil + pauseDuration (PauseCooldown), including after an early owner unpause; nothing extends a running pause; no pause blocks repay, loan-token withdraw or health-checked withdrawCollateral; the owner can unpause, replace the guardian and set the fee within the cap; after a time jump, setFee charges the old fee on interest earned before the change and setFeeRecipient credits that interest to the old recipient. Liquidate is not implemented yet; leave a TODO test to extend in phase 10.
```

- Done when: access-control tests cover every privileged function, and the cooldown and accrue-before-set tests pass.
- Commit: `phase 8: roles and pause`

## Phase 9: Oracle adapter (week 5)

```text
Write src/OracleAdapter.sol per spec rules 6 and 7: Chainlink latestRoundData for the collateral and loan-token feeds; staleness by heartbeat plus margin; zero or negative answers; incomplete rounds; immutable min and max bounds; decimals normalized to P36 in one function; optional sequencer feed with a grace period; a secondary-source comparison with a tolerance that produces a disputed flag. Check in the order of spec 4.12. Do not invent feed addresses; use mocks seeded with the values confirmed in docs/decisions.md (task 0), and ask me for anything not there. Tests first: a mock feed for every rejection; the WETH/USDC 3000 case gives P36 of 3000e24; fault injection with price 0, ETH at 1 USD, a huge price, a stale round, a reverting feed and a wrong-decimals feed; sequencer down and inside the grace period; the disputed flag toggles.
```

- Done when: every rejection is tested, and you checked bounds, heartbeats and decimals against independent data (hand-check).
- Commit: `phase 9: oracle adapter`

## Phase 10: Liquidation and bad debt (week 6)

```text
Implement liquidate per spec rule 4 and the liquidation sequence in spec 4.5, in that exact order: the LIF formula, repaid at most debt, seized at most collateral, burning all debt shares on a full repayment, the dust-collateral sweep, the bad-debt write-off, then the no-dust rule only if collateral remains, and events. Apply the oracle-disputed rule from spec rule 7. Tests first: liquidation only above liquidationLimit; partial and full liquidations; a full liquidation by assets leaves zero debt shares; the stuck-liquidation case from spec 4.5 step 7 (debt 150 USDC, collateral worth 120 USDC) succeeds and realizes about 37.2 USDC of bad debt; a follow-up case where an earlier partial liquidation left 100 USDC of debt against 67 USDC of collateral is also fully liquidatable; a partial liquidation that would leave dust while collateral remains reverts with BelowMinDebt; LIF times LLTV below 1 for every allowed LLTV; self-liquidation gains at most the bonus; an absurd price is clamped; the dust sweep realizes bad debt; the pause tests from phase 8 now include liquidate; in the disputed state borrow, liquidate and withdrawCollateral by a borrower revert while supply, repay, loan-token withdraw and withdrawCollateral by a debt-free user work.
```

- Done when: invariants 8, 11, 12 and 14 hold in unit scenarios.
- Commit: `phase 10: liquidation and bad debt`

## Buffer week 7

Use it to fix the debt from phases 1 to 10, re-read the spec against the code with `spec-checker`, and update docs/decisions.md. Do not add features. Compare your real pace with the plan and adjust the remaining weeks.

## Phase 11: Invariant suite (week 8)

```text
Build test/invariant/Handler.sol and the invariant tests for all 16 invariants in spec 4.4. Actors: 4 suppliers, 4 borrowers, 2 liquidators and one unlimited-capital actor. Handler actions: supply, withdraw, supplyCollateral, withdrawCollateral, borrow, repay (including repay on another actor's behalf), liquidate, warp time, move the price (including drops that push positions underwater), donate tokens directly to the market, pause and unpause. For invariant 14, the handler searches for a repaidAssets value that liquidates any liquidatable position and fails if none exists. Add an all-selectors target that calls every external function with bounded arbitrary arguments. Keep ghost variables for conservation. Configure runs and depth in foundry.toml.
```

- Done when: all 16 invariants hold at ci settings, and breaking one rounding direction on purpose makes an invariant fail. Also restore the old liquidation order (no-dust check before the bad-debt write-off) on a scratch branch and confirm invariant 14 catches it.
- Commit: `phase 11: invariant suite`

## Phase 12: Differential and fork tests (week 9)

```text
Write model/gen_vectors.py, which generates random action sequences with expected results in the JSON format of spec 4.9 (python model/gen_vectors.py --seed N --steps 500 --out test/vectors/seq_NNN.json). Produce at least 20 seeds, dropping prices on purpose so liquidations and bad debt occur, and include steps where several checks fail at once so the check order in spec 4.12 is exercised. Write test/unit/Differential.t.sol, which replays each file and compares every total and every actor state with exact equality, catching reverts by error name. Add fork tests (RPC URL from the environment) for the full flow with real WETH, USDC and Chainlink feeds, using the feed addresses, heartbeats and decimals confirmed in docs/decisions.md; ask me for anything missing. On the fork, assert that the adapter's primary and secondary prices agree within the tolerance.
```

- Done when: the model and the contract agree exactly, including error names, and the fork test passes.
- Commit: `phase 12: differential and fork tests`

## Phase 13: Exploit regressions (week 9)

```text
Create test/exploits/ with toy vulnerable versions that must fail against our market: (1) an Euler-style donate function without a health check; (2) a Compound-style empty market with exchange-rate inflation; (3) hook-token reentrancy at every transfer point; (4) a single-venue price spike; (5) cap bypass through donation; (6) a misconfigured oracle bound; (7) a liquidation order that checks the no-dust rule before the bad-debt write-off, leaving an underwater position stuck. For each, show the exploit works on the toy version and reverts or has no effect on the real market.
```

- Done when: all seven exploits succeed on the toys and fail on the market.
- Commit: `phase 13: exploit regressions`

## Phase 14: Simulation and parameter freeze (week 10)

```text
In model/sim/, write the Python scenarios from the plan: a 30 percent drop in an hour with a 10-minute oracle lag; liquidators offline for an hour; a gas spike; utilization stuck at 100 percent; a slow 50 percent decline; a whipsaw; the oracle-disputed state blocking liquidation for N minutes; a collateral depeg with the oracle lagging; and suppliers withdrawing ahead of a bad-debt event. Report bad debt, supplier loss and time to restore health. Plot bad debt against LLTV and borrowLTV. Estimate the smallest position a keeper can liquidate profitably at typical and high L1 gas prices, and compare it with minDebt. Recommend parameters but do not change the spec.
```

- Done when: charts are in docs/sim/, and you decided the parameters and the oracle-disputed rule and logged both in docs/decisions.md (decision).
- Commit: `phase 14: simulation and parameters`

## Phase 15: Hardening (week 11)

```text
Run mutation testing on src/ (propose the tool and config, ask before installing), plus Slither and Aderyn. For each surviving mutant, write a test that kills it or explain why it is equivalent. Triage every static-analysis finding in docs/static-analysis.md with a decision. Add NatSpec to all external functions. Create a gas snapshot. Finalize docs/threat-model.md with one entry per row of spec 4.11, each linked to its test file and test name.
```

- Done when: no unexplained survivors, every finding has a written decision, and the coverage report is in the README.
- Commit: `phase 15: hardening`

## Phase 16a: Keeper and monitor (week 12) **(R-I)**

```text
Create bot/ and monitor/ in TypeScript with viem. Read positions and health from market events and the views in spec 4.3 directly; do not add an indexer. Keeper: track borrowers from events, check isLiquidatable, simulate liquidate with eth_call, estimate gas, and send only if profitable; handle failures and RPC outages. Monitor: alert on a stale oracle, the disputed state, utilization above 90 percent, large underwater positions, bad-debt events and admin events, with a pause-only guardian action behind an explicit flag. Propose any library beyond viem before installing it. Test everything against an anvil fork.
```

- Done when: the keeper liquidates an underwater position on a fork with no manual help, including the stuck-liquidation case from spec 4.5, and the monitor triggers the pause on a simulated oracle dispute.
- Commit: `phase 16a: keeper and monitor`

## Phase 17: Deployment, docs and write-up (week 13)

```text
Write the deploy-and-seed helper (spec 4.6) and script/Deploy.s.sol. The helper deploys the market and supplies the seed in the same transaction, crediting the shares to the dead address. The script deploys the oracle adapter and rate model first, then an OpenZeppelin TimelockController with the delay from spec 4.10, then calls transferOwnership on the market to the timelock. Because the market uses Ownable2Step, the timelock must then accept: schedule acceptOwnership() through the timelock, wait out the delay, and execute it (in a second script step, or with vm.warp on the fork dry-run). After that, read back every immutable parameter and assert it against the expected value, assert owner() equals the timelock and pendingOwner() is zero, and assert that the adapter's primary price is within tolerance of its secondary price. On Sepolia use mock feeds that I control, and ask me for any address you need. Dry-run on a fork, then deploy to Sepolia and verify the contracts. Ask me for the Safe addresses: the Safe becomes the timelock proposer and executor and the guardian, and the timelock admin role is renounced. Write docs/runbook.md (how the guardian pauses, who is on call, what to check first). Write the README with known limitations (including the USDC and bad-debt-run risks in spec 4.11), the threat model, simulation charts and coverage. Draft a public write-up. Prepare an audit pack: scope, commit hash, spec and test summary.
```

- Done when: the whole flow works on Sepolia through scripts (`forge script` or `cast`), ownership is with the timelock and the Safe, and a stranger could review the repo without asking you anything.
- Commit: `phase 17: deployment, docs, audit pack`

## Phase 16b: Minimal frontend (week 14) **(R-I)**

Runs after the testnet gate, against the deployed Sepolia contracts.

```text
Create web/ with Next.js, wagmi and viem: supply, withdraw, collateral, borrow and repay; show borrowLimit and liquidationLimit from the views in spec 4.3 with a health bar; request exact token approvals; simulate before the wallet prompt; repay in full by shares when the user repays everything (repay griefing, spec 4.11); show paused and disputed states, and warn when utilization is near 100 percent. Keep it to one page. Test against an anvil fork, then point it at Sepolia.
```

- Done when: the whole flow works from the frontend on Sepolia.
- Commit: `phase 16b: frontend`

## Buffer week 15

Fix what the deployment exposed, rehearse the incident runbook once on the fork, and publish the write-up. Mainnet is a separate decision that needs an independent audit, deposit caps, a bug bounty and legal advice.

## Quality gates, review rules and when Claude Code gets stuck

Do not start the next block of phases until the gate before it passes. A gate is checked by you, not by Claude Code saying the tests are green.

| Gate | After phase | Pass condition |
| --- | --- | --- |
| Spec frozen | 2 | Task 0 is done, the model reproduces the hand-checked cases, and you re-derived two formulas by hand |
| Core accounting | 6 | Model parity, and the empty-market and donation tests pass |
| Money paths | 10 | All unit tests pass, oracle fault tests pass, and invariants 8, 11, 12 and 14 hold in scenarios |
| Invariants | 11 | All 16 hold at ci settings and a deliberately planted bug is caught |
| Hardening | 15 | Mutants and static findings are resolved or explained, and the threat model is complete |
| Testnet | 17 | Full flow works on Sepolia through scripts, ownership is with the timelock and the Safe, and the runbook was rehearsed once |
| Mainnet (not part of this build) | none | Independent audit, deposit caps, a bug bounty and legal advice |

### Review rules

- You read every diff that touches token movement, the oracle or the parameters.
- Oracle and parameter values are derived by hand. Claude Code never supplies feed addresses, heartbeats or token addresses; take them from the Chainlink and token docs and tell Claude Code.
- Claude Code may not delete or weaken a test to make it pass. When a test fails, ask for a root-cause explanation before any edit. This rule is already in CLAUDE.md.
- Spec changes happen only through docs/decisions.md, with your approval.
- Run `/review` in a fresh session so the reviewer does not share the author's assumptions.
- Commit before any large change. Checkpoint features such as `/rewind` do not undo everything, so git is your real undo.
- Never paste keys, seed phrases or RPC secrets into a session or a file Claude Code can read.

### When Claude Code gets stuck

| Symptom | What to do |
| --- | --- |
| Loops on the same failing test | `/clear`, restate the failing test and the spec rule, ask for a root-cause hypothesis before any edit |
| Forgets rules in a long session | One phase per session, keep CLAUDE.md under about 200 lines, check `/context`, use `/compact` |
| Invents addresses, feed IDs or library APIs | Stop, give it the real values, and ask where each came from |
| Weakens a test or adds a workaround | Revert with git, restate the rule, add a line to CLAUDE.md |
| Math disagrees with the Python model | Decide which is right by deriving it by hand, never by trusting either side |
| Model and contract revert with different errors | Check the order against spec 4.12; fix whichever side departs from it |
| Hits a usage limit | Stop at a green commit; at the end of each session ask Claude Code to update docs/progress.md, and resume next time |
| Stop hook is too slow on invariant tests | The hook runs the default profile only; run the ci profile through `/gate` |
| Stop hook blocks Claude from stopping to ask a question | The revised hook lets the second stop through; for a long stretch of deliberately failing tests, create `.claude/wip` and delete it when done (see docs/decisions.md, setup changes) |

> **Archived 2026-12-13.** Sections 4 and 5 are superseded by docs/spec.md and docs/playbook.md, which fix bugs that are still present here, including the liquidation order. Do not build from them. Section 3 (Claude Code setup) is still valid; apply it together with the setup changes in docs/decisions.md.

# Claude Code Playbook: Build the Lending Protocol

Nov 8, 2026 · @zyphernova

## 1. Review verdict

The design holds up, but the plan grew through three rounds of edits, so the build sequence now appears in three places and several rules disagree. This playbook resolves them in one canonical spec and one list of 17 phases, and it replaces the step lists in the plan doc. Rated again after consolidation: 9 out of 10 as a portfolio build, and still unaudited, so not for real funds.

| Finding | Where it showed up | Resolution here |
| --- | --- | --- |
| Three overlapping step lists | Plan sections 6, 11 and 12 | One list of 17 phases (section 5) |
| Timeline too short for the scope | 10 weeks in plan section 10; scope since added caps, guardian, oracle hardening, regression tests and dust rules | 14 weeks part-time: 12 of work plus two buffer weeks |
| Constructor parameters disagree | Sections 1 and 4.1 list LLTV and bonus; later sections add borrowLTV, minimum debt, caps, sequencer feed and roles | One parameter list (section 4) |
| Health rule is split | 5.7 uses LLTV for borrowing, 5.7a changes it, invariant 4 never defines healthy | Borrow and collateral withdrawal check borrowLTV; liquidation uses LLTV; invariant restated |
| Stale close factor | 4.5 still says 50 percent or full | Up to 100 percent, never leaving dust |
| Bonus treated as a parameter | Sections 1, 4.1 and build step 4 | Bonus is derived from LLTV by formula |
| Oracle disagreement is undefined | 4.12 blocks borrowing and collateral withdrawal, 4.7 says the guardian never blocks health-checked withdrawal, liquidation behavior is open | A separate oracle-disputed state with defined behavior (section 4). Needs your confirmation and a simulation |
| Dust handling is inconsistent | Section 8 says minimum borrow or document it; 5.8 adds two dust rules | One minimum-debt parameter plus the two dust rules |
| Chain choice still open | Sequencer logic only matters on an L2 | Build on Ethereum Sepolia first with the sequencer feed optional; test the L2 path with mocks |
| Seed deposit has no mechanism | A constructor cannot pull tokens | A deploy-and-seed helper credits the seed shares to a dead address |
| Tech stack names the wrong tool | Row says Claude Pro as AI pair | This playbook uses Claude Code; confirm your plan includes it and check its usage limits |

What I would not change: isolated pair, immutable core, share accounting with virtual offsets, internal accounting only, the invariant-heavy test strategy and the audit-before-funds rule.

### Second review: gaps closed

A second read found places where Claude Code would still have had to guess. Each is now in the doc.

- **Math:** the formulas lived in the plan doc. They are now inline in 4.5.
- **Names:** files, contracts, interfaces and the parameters struct are fixed in 4.6.
- **Oracle:** the secondary price source, tolerance and the feed numbers to verify are in 4.7.
- **Events, errors and storage:** fixed in 4.8.
- **Differential test file format:** defined in 4.9, with the generator and replay steps.
- **Open decisions:** defaults for the timelock, rate parameters, caps and the rest are in 4.10.
- **Threat model source:** a risk register in 4.11, so no other doc is needed.
- **Setup:** the docs go into the repo (Step A2), CLAUDE.md is stronger, the test hook skips when nothing changed, and Step F smoke-tests everything before phase 1.
- **Reading order:** a Read first table maps each phase to the spec sections it needs.

What is still yours to do: verify the feed numbers in 4.7 (they are from memory), confirm or change the defaults in 4.10, and hand-check oracle and parameter code. The secondary oracle source and the oracle-disputed rule are design choices, not facts, so treat them as proposals.

## 2. Roadmap at a glance

The build takes 12 weeks of work plus two buffer weeks, with a gate after phases 2, 6, 10, 11, 15 and 17.

&#91;embedded content: roadmap · 17 phases, 14 weeks, 6 gates\]

Phases that share a week are small enough to run back to back in that week. Diamonds mark the quality gates described in section 6. Part-time pace assumed: roughly 10 to 15 hours a week. Adjust after week 3, when you know your real speed.

## 3. Set up Claude Code first

Spend the first hour on setup: a short CLAUDE.md, three project commands, two review subagents, hooks that run the tests every time, and deny rules for secrets. Claude Code treats CLAUDE.md as context, not enforced configuration, so anything that must always happen belongs in a hook. The file formats below follow the current Claude Code docs as found in search results; confirm the details in the [memory docs](https://code.claude.com/docs/en/memory) and the [docs index](https://code.claude.com/docs/llms.txt) before relying on them.

**What Claude Code gives you, and where each piece lives**

| Piece | Location | What it does here |
| --- | --- | --- |
| Project memory | `./CLAUDE.md` (or `./.claude/CLAUDE.md`) | Loaded at the start of every session; keep it under about 200 lines; import files with `@docs/spec.md` |
| Personal notes | `./CLAUDE.local.md` | Your private preferences; add it to `.gitignore` |
| Slash commands | `.claude/commands/<name>.md` | Reusable prompts such as `/phase 5`; optional frontmatter sets allowed tools and a description |
| Subagents | `.claude/agents/<name>.md` | Separate reviewers with their own context and limited tools |
| Settings, permissions, hooks | `.claude/settings.json` | Allow, ask and deny rules (deny wins), plus hooks that always run |
| Plan mode | `/plan` or Shift+Tab | Claude reads and proposes a plan and makes no edits until you approve |
| Inspect and reset | `/context`, `/memory`, `/clear`, `/compact` | See what loaded, edit memory, start a fresh context, compress a long one |

### Step A: create the repo and run init

```bash
mkdir lending-market && cd lending-market && git init
claude          # then run /init, review the draft, and replace it with the file below
```

### Step A2: put the docs in the repo

Claude Code can read only what is in the repo, so this step is not optional. Use this doc's export option to get Markdown, or copy and paste, then save section 4 as `docs/spec.md` and section 5 as `docs/playbook.md`. Create two empty files: `docs/decisions.md` (the defaults from 4.10 that you confirm or change) and `docs/progress.md` (Claude Code updates it at the end of each session).

### Step B: CLAUDE.md

```markdown
# Lending Market: isolated, immutable, Foundry

## What this is
One isolated lending market (one loan token, one collateral token). Portfolio and learning build.
Never deploy with real funds. Source of truth: @docs/spec.md. Build phases: @docs/playbook.md
File and contract names are fixed in spec 4.6; events, errors and storage in 4.8.
Defaults for open decisions are in spec 4.10. They are proposals: ask me when a value is missing or unconfirmed.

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
```

### Step C: settings, permissions and hooks

Create `.claude/settings.json`. Hooks run every time, which is why the test run lives here and not in CLAUDE.md.

```json
{
  "permissions": {
    "allow": [
      "Bash(forge build:*)", "Bash(forge test:*)", "Bash(forge fmt:*)",
      "Bash(forge coverage:*)", "Bash(pytest:*)",
      "Bash(git status)", "Bash(git diff:*)", "Bash(git add:*)", "Bash(git commit:*)"
    ],
    "ask": ["Bash(git push:*)"],
    "deny": ["Read(./.env)", "Read(./.env.*)", "Read(./secrets/**)", "Bash(rm -rf:*)"]
  },
  "hooks": {
    "PostToolUse": [
      { "matcher": "Edit|Write",
        "hooks": [{ "type": "command", "command": "\"$CLAUDE_PROJECT_DIR\"/.claude/hooks/fmt.sh" }] }
    ],
    "Stop": [
      { "hooks": [{ "type": "command", "command": "\"$CLAUDE_PROJECT_DIR\"/.claude/hooks/tests.sh", "timeout": 300 }] }
    ]
  }
}
```

The two hook scripts (make both executable with `chmod +x`). Exit code 2 sends the message back to Claude instead of letting it finish; confirm how your version treats it for the Stop event in the hooks docs.

```bash
# .claude/hooks/fmt.sh
#!/usr/bin/env bash
cd "$CLAUDE_PROJECT_DIR" || exit 0
forge fmt >/dev/null 2>&1 || true

# .claude/hooks/tests.sh
#!/usr/bin/env bash
cd "$CLAUDE_PROJECT_DIR" || exit 0
# Skip when no contract, test or script file has changed since the last commit
[ -z "$(git status --porcelain -- src test script)" ] && exit 0
out=$(forge test 2>&1) || { echo "$out" | tail -40 >&2; exit 2; }
```

Deny rules prevent accidents; they are not a sandbox. Never put keys or RPC secrets in files Claude Code can read. Keep them in your shell environment.

### Step D: project commands

```markdown
<!-- .claude/commands/phase.md -->
---
description: Run one build phase from docs/playbook.md
argument-hint: [phase number]
---
Read phase $ARGUMENTS in docs/playbook.md, every spec section listed for it in the Read first table (from docs/spec.md), and docs/decisions.md and docs/progress.md.
First, in plan mode: list the files you will create, the tests you will write first, and the done-when checks. Wait for my approval.
Then write failing tests, implement, run forge fmt, forge build and forge test, and report in five lines: what changed, test results, open questions, risks, next step.

<!-- .claude/commands/review.md -->
---
description: Security review of the current diff
allowed-tools: Read, Grep, Glob, Bash(git diff:*)
---
Use the security-reviewer subagent on the diff since the last commit. Then use the spec-checker subagent. Report findings by severity. Fix nothing without my approval.

<!-- .claude/commands/gate.md -->
---
description: Run the quality gate
allowed-tools: Bash(forge:*), Bash(slither:*), Bash(pytest:*)
---
Run forge fmt --check, forge build, forge test, forge coverage and slither. Summarize pass or fail for each and list any new static-analysis findings.
```

### Step E: review subagents

```markdown
<!-- .claude/agents/security-reviewer.md -->
---
name: security-reviewer
description: Reviews Solidity changes for lending-protocol bugs
tools: Read, Grep, Glob, Bash
model: sonnet
---
You review Solidity diffs for a lending market. Check, in order: rounding direction against spec 5.2; reentrancy and checks-effects-interactions; any use of balanceOf for accounting; oracle trust, bounds and decimals; donation and empty-market effects; access control and pause semantics; dust and clamping in liquidation; missing health checks on any function that lowers collateral or raises debt. Report file, line, severity, and a one-line fix. Do not edit files.

<!-- .claude/agents/spec-checker.md -->
---
name: spec-checker
description: Checks that code matches docs/spec.md
tools: Read, Grep, Glob
model: sonnet
---
Compare the contracts and tests with docs/spec.md. List every rule in the spec that has no implementation or no test, and every behavior in the code that the spec does not describe. Do not edit files.
```

### Step F: smoke-test the setup before phase 1

Claude Code details can differ between versions, so verify each piece once. If a check fails, read the matching docs page, fix the file and retry. Do not start phase 1 until all seven pass.

1. `/context` lists CLAUDE.md under memory files. If not, check the file name and location.
2. Typing `/` lists `phase`, `review` and `gate`. If not, check `.claude/commands/` and the frontmatter.
3. `/phase 1` reports that it read phase 1 of docs/playbook.md. If it asks which phase, the argument placeholder differs in your version: check the commands docs and change `$ARGUMENTS`.
4. Ask Claude Code to add a badly formatted line to a scratch `.sol` file. After the edit, `forge fmt` should have fixed it (the PostToolUse hook).
5. Add a deliberately failing test in `test/`, then ask Claude Code to say it is done. The Stop hook should send the failure back. If it lets Claude Code finish, check the hooks docs for how Stop treats exit codes. As a fallback, run `/gate` yourself at the end of every phase.
6. Ask Claude Code to read `.env`. The deny rule should block it.
7. Delete the scratch file and the failing test, then commit `setup verified`.

### The working loop for every phase

1. Start a fresh session with `/clear`, one phase per session.
2. Run `/phase N`. Claude proposes a plan in plan mode. Read it and approve or correct it.
3. Claude writes failing tests first, then the implementation. The format hook runs after each edit and the test hook runs when Claude stops.
4. Run `/review`. Read the findings yourself.
5. For oracle and parameter code, derive the expected values by hand and compare. Do not accept them on trust.
6. Run `/gate`, then commit with `phase N: summary`.
7. If the session got long, `/compact` or `/clear` before the next phase.

Check that your Claude plan includes Claude Code and what its usage limits are in the [Help Center](https://support.claude.com). Short, single-phase sessions use fewer tokens than long ones.

## 4. Canonical spec (save as docs/spec.md)

This section is the single source of truth for the build. The math is in section 4.5 (Appendix A), so this section is self-contained. The rules below define limits, liquidation and everything else the contracts must do.

### 4.1 Constructor parameters (immutable except where rule 9 allows changes)

Values are illustrative starting points for a WETH/USDC market on Ethereum Sepolia. Simulate them before freezing.

| Parameter | Illustrative value | Rule |
| --- | --- | --- |
| `loanToken`, `collateralToken` | USDC (6 decimals), WETH (18 decimals) | Allowlisted only: no hooks, no rebasing, no fee-on-transfer |
| `oracle` | OracleAdapter address | Verified at deploy against an independent source |
| `rateModel` | Kinked: base 0, kink 80, 4 at the kink, 60 percent APR maximum | Call is non-view so an adaptive model can replace it later |
| `borrowLTV` | 75 percent | At most `LLTV` |
| `LLTV` | 80 percent | Below 100 percent |
| `minDebt` | 100 USDC | Any borrow, repay or liquidation leaves debt at zero or at least this |
| `dustCollateralValue` | 5 USDC | Below this value, leftover collateral is swept in liquidation |
| `supplyCap`, `collateralCap`, `borrowCap` | Start low | Enforced on internal totals, never on `balanceOf` |
| `fee` | 10 percent of interest | Hard cap 25 percent |
| `feeRecipient`, `owner`, `guardian` | Safe multisigs; guardian may be a pause-only bot | Owner actions go through a timelock |
| `pauseDuration` | 72 hours | A pause lapses on its own unless the owner renews it |
| `sequencerFeed`, `gracePeriod` | Zero address on Ethereum; 1 hour on an L2 | Zero address disables the check |

Not a parameter: the liquidation bonus. It is derived from `LLTV`.

### 4.2 Rules

1. **Accounting.** Internal totals only. Virtual offsets V\_S = 10^6 and V\_A = 1. Rounding always favors the protocol, as in the rounding table in 4.5.
2. **Order of operations.** In every state-changing function: accrue interest, check conditions, update state, transfer tokens last. A reentrancy guard sits on every entry point.
3. **Borrow and liquidation limits.** Let V be the collateral value in loan units, floor of C times P36 divided by 10^36.

```latex
borrowLimit = \lfloor V \cdot borrowLTV / WAD \rfloor \qquad liquidationLimit = \lfloor V \cdot LLTV / WAD \rfloor
```

`borrow` and `withdrawCollateral` require debt at most `borrowLimit` afterwards. A position is liquidatable only when debt exceeds `liquidationLimit`.

4. **Liquidation.** The bonus factor is `LIF = min(1.15, 1 / (0.3 x LLTV + 0.7))`. Seized collateral is `floor(R x LIF x 10^36 / P36)`. Repaid amount never exceeds the borrower's debt, and seized collateral never exceeds the borrower's collateral. A liquidation leaves zero debt or at least `minDebt`, or it reverts. If remaining collateral value is below `dustCollateralValue` while debt remains, seize the rest and write off the remaining debt as bad debt. Bad debt is also written off when collateral reaches zero with debt remaining, using the bad-debt step in 4.5.
5. **Caps.** `supply` checks `supplyCap` against total supply assets, `supplyCollateral` checks `collateralCap` against total collateral, `borrow` checks `borrowCap` against total borrow assets. A direct token transfer into the contract changes none of them.
6. **Oracle.** The adapter reverts on a stale round, a zero or negative answer, an incomplete round, a price outside the immutable bounds, or an L2 sequencer that is down or still inside the grace period. Decimals are normalized once, in one function.
7. **Oracle-disputed state (decision to confirm).** If the primary and secondary prices (see 4.7) differ by more than the tolerance (3 percent by default), `borrow`, `withdrawCollateral` and `liquidate` revert. `supply`, `repay` and loan-token `withdraw` keep working. The state clears automatically when the sources agree again, and nobody can override it. The trade-off is fewer unfair liquidations against bad debt that can build while liquidation is blocked. Quantify it in the phase 14 simulation before accepting it.
8. **Oracle-independent exits.** `supply`, `repay` and loan-token `withdraw` never read the oracle.
9. **Roles.** Owner (timelocked): set the fee within the cap, set the fee recipient, unpause, replace the guardian. Guardian: pause new borrowing, and pause new supply and new collateral deposits; nothing else. A pause expires after `pauseDuration`. No pause ever blocks `repay`, loan-token `withdraw`, health-checked `withdrawCollateral`, or `liquidate`; those can be blocked only by rule 7.
10. **Seed.** A deploy-and-seed helper deploys the market and supplies a small seed in the same transaction, crediting the shares to a dead address.
11. **Excluded from v1.** Upgradeability, any donate function, flash loans, delegation, hook or rebasing tokens, cross-collateral.

### 4.3 Final interface

```solidity
interface ILendingMarket {
    // For withdraw and repay, pass exactly one of assets or shares; the other is zero.
    function supply(uint256 assets, address onBehalf) external returns (uint256 shares);
    function withdraw(uint256 assets, uint256 shares, address receiver) external returns (uint256 assetsOut, uint256 sharesBurned);
    function supplyCollateral(uint256 assets, address onBehalf) external;
    function withdrawCollateral(uint256 assets, address receiver) external;
    function borrow(uint256 assets, address receiver) external returns (uint256 shares);
    function repay(uint256 assets, uint256 shares, address onBehalf) external returns (uint256 assetsRepaid, uint256 sharesBurned);
    function liquidate(address borrower, uint256 repaidAssets) external returns (uint256 seizedCollateral);
    function accrueInterest() external;
    // guardian: pauseBorrow(), pauseSupply(); owner: unpause(), setFee(), setFeeRecipient(), setGuardian()
}
```

`withdraw` and `borrow` act only for `msg.sender`; anyone may `supply` or `repay` for someone else.

### 4.4 Invariants (final list)

Two points to keep straight: the contract's token balances are at least the internal totals, not equal, because anyone can donate tokens; and "healthy" is now defined by rule 3.

1. The loan-token balance is at least total supply assets minus total borrow assets.
2. Supply shares and borrow shares each sum to their totals.
3. The collateral-token balance is at least the sum of user collateral.
4. After `borrow` or `withdrawCollateral`, the caller's debt is at most `borrowLimit`. After any other action by a non-liquidator, the caller is not newly liquidatable.
5. Total borrow assets never exceed total supply assets.
6. The supply share price never decreases, except in a bad-debt event.
7. Calling `accrueInterest()` twice in one block changes nothing.
8. A liquidation never lowers the borrower's ratio of liquidation limit to debt, unless it realizes bad debt.
9. No sequence of actions lets a user withdraw more than they put in plus earned interest.
10. Caps are never exceeded through `supply`, `supplyCollateral` or `borrow`, with or without donations.
11. After a liquidation, the borrower's debt is zero or at least `minDebt`, or bad debt was realized.
12. Repaid never exceeds debt and seized never exceeds collateral.
13. With every pause flag set, `repay`, loan-token `withdraw` and `liquidate` still work (outside the oracle-disputed state).

### 4.5 Appendix A: math

Notation: A is total supply assets, S total supply shares, B total borrow assets, T total borrow shares, V\_S = 10^6 and V\_A = 1 are virtual offsets, WAD = 10^18. All values are unsigned integers; division rounds down unless the text says up.

**Shares**

```latex
toSharesDown(x) = \lfloor x \cdot (S + V_S) / (A + V_A) \rfloor \qquad toAssetsDown(s) = \lfloor s \cdot (A + V_A) / (S + V_S) \rfloor
```

The Up versions use ceiling. Debt shares use B and T in place of A and S.

**Rounding table** (always favor the protocol)

| Action | Conversion | Direction |
| --- | --- | --- |
| Supply a fixed amount of assets | Shares minted | Down |
| Withdraw a fixed amount of assets | Shares burned | Up |
| Withdraw a fixed number of shares | Assets paid out | Down |
| Borrow a fixed amount of assets | Debt shares created | Up |
| Repay a fixed amount of assets | Debt shares burned | Down |
| Repay a fixed number of shares | Assets owed | Up |
| Debt in assets for any health or limit check | Shares to assets | Up |
| Collateral value for any health or limit check | Collateral to loan units | Down |

**Interest accrual**, run first in every state-changing function:

1. `dt = now - lastUpdate`. If `dt` is 0, stop.
2. If B is above 0: `rate = rateModel.borrowRate(A, B)` (per second, scaled by WAD), then `interest = floor(B x rate x dt / WAD)`. Set `B += interest` and `A += interest`.
3. Fee: `feeAmount = floor(interest x fee / WAD)` and `feeShares = floor(feeAmount x (S + V_S) / (A - feeAmount + V_A))`, using A after step 2. Set `S += feeShares` and credit `feeShares` to `supplyShares[feeRecipient]`.
4. Set `lastUpdate = now`.

This linear step slightly under-counts compounding. v1 keeps it; the Python model also computes a three-term Taylor version so you can document the error.

**Utilization and kinked rate.** `u = floor(B x WAD / A)`, or 0 if A is 0. With kink k, base rate r0, rate at the kink rk and maximum rate rmax, all converted from annual to per second by dividing by 31,536,000:

```latex
r(u) = \begin{cases} r_0 + (r_k - r_0)\,u/k & u \le k \\ r_k + (r_{max} - r_k)\,(u - k)/(WAD - k) & u > k \end{cases}
```

**Price scaling.** Let answerC and answerL be the collateral and loan-token feed answers, fdC and fdL their feed decimals, dC and dL the token decimals. The price of one smallest unit of collateral in smallest units of the loan token, scaled by 10^36:

```latex
P_{36} = \frac{answer_C \cdot 10^{36 + d_L - d_C + fd_L}}{answer_L \cdot 10^{fd_C}}
```

Worked check for WETH (18 decimals), USDC (6), both feeds at 8 decimals, ETH at 3,000 USD and USDC at 1 USD: P36 = 3000 x 10^24. Collateral value is `floor(C x P36 / 10^36)`, so 10^18 units of WETH are worth 3,000 x 10^6 units of USDC, which is 3,000 USDC. If `36 + dL - dC` is negative for a token pair, reject the pair at construction.

**Limits.** From rule 3 in 4.2. `V = floor(C x P36 / 10^36)`, `borrowLimit = floor(V x borrowLTV / WAD)`, `liquidationLimit = floor(V x LLTV / WAD)`.

**Liquidation incentive factor**, in WAD:

```latex
LIF = \min\left(1.15 \cdot WAD,\ \frac{WAD \cdot WAD}{\lfloor 0.3 \cdot WAD \cdot LLTV / WAD \rfloor + 0.7 \cdot WAD}\right)
```

**Liquidation sequence** for `liquidate(borrower, requested)`:

1. Accrue interest. Require the oracle to return a valid, undisputed price and `debt > liquidationLimit`, where debt is the borrower's debt shares converted to assets, rounding up.
2. `repaid = min(requested, debt)`.
3. `seized = floor(repaid x LIF x 10^36 / (WAD x P36))`. If `seized` exceeds the borrower's collateral, set `seized` to that collateral and `repaid = min(repaid, ceil(seized x WAD x P36 / (LIF x 10^36)))`.
4. Burn `toSharesDown(repaid)` of the borrower's debt shares (never more than they hold) and reduce B.
5. No-dust rule: if debt remains after repayment and is below `minDebt`, revert. The liquidator must repay enough to leave zero or at least `minDebt`.
6. Dust sweep: if debt remains and the remaining collateral value is below `dustCollateralValue`, seize all remaining collateral for the liquidator as well.
7. Bad debt: if collateral is now 0 and debt shares remain, write off `badDebt = toAssetsUp(remaining debt shares)`.

```latex
B \leftarrow B - badDebt \qquad A \leftarrow A - badDebt \qquad T \leftarrow T - borrowShares_u \qquad borrowShares_u \leftarrow 0
```

8. Token transfers last: the liquidator pays the loan token in and receives collateral out.

### 4.6 Contracts, interfaces and names

Use exactly these file and contract names, so every later phase and test refers to the same things.

| File | Contract or interface | Notes |
| --- | --- | --- |
| `src/interfaces/ILendingMarket.sol` | `ILendingMarket` | From 4.3 |
| `src/interfaces/IRateModel.sol` | `IRateModel` | Below |
| `src/interfaces/IOracleAdapter.sol` | `IOracleAdapter` | Below |
| `src/libraries/MathLib.sol` | `MathLib` | `WAD`, `mulDivDown`, `mulDivUp`, `wMulDown`, `min` |
| `src/libraries/SharesMath.sol` | `SharesMath` | The four conversions and the constants V\_S and V\_A |
| `src/InterestRateModel.sol` | `KinkedRateModel` | Implements `IRateModel` |
| `src/OracleAdapter.sol` | `OracleAdapter` | Implements `IOracleAdapter` |
| `src/LendingMarket.sol` | `LendingMarket` | Implements `ILendingMarket`; uses ReentrancyGuard and Ownable2Step |
| `src/DeployAndSeed.sol` | `DeployAndSeed` | Deploys and seeds atomically |
| `test/mocks/` | `MockERC20`, `MockFeed`, `MockSequencerFeed`, `StatefulRateModelMock`, `HookToken`, `FeeOnTransferToken` | `MockFeed` lets tests set answer, decimals, updatedAt and round fields |

```solidity
struct MarketParams {
    address loanToken; address collateralToken; address oracle; address rateModel;
    uint256 borrowLTV; uint256 LLTV; uint256 minDebt; uint256 dustCollateralValue;
    uint256 supplyCap; uint256 collateralCap; uint256 borrowCap;
    uint256 fee; address feeRecipient; address owner; address guardian; uint64 pauseDuration;
}

interface IRateModel {
    /// Borrow rate per second, scaled by WAD. Non-view so a stateful model can update itself.
    function borrowRate(uint256 totalSupplyAssets, uint256 totalBorrowAssets) external returns (uint256);
}

interface IOracleAdapter {
    /// Price of one smallest unit of collateral in smallest units of the loan token, scaled by 1e36.
    /// Reverts on any failed safety check. disputed is true when primary and secondary prices
    /// differ by more than the tolerance.
    function price36() external view returns (uint256 price, bool disputed);
}

interface IDeployAndSeed {
    function deployAndSeed(MarketParams calldata p, uint256 seedAssets) external returns (address market);
}
```

The seed shares are credited to the dead address `0x000000000000000000000000000000000000dEaD`.

### 4.7 Oracle design and the numbers to verify

- **Primary price:** the ETH/USD answer divided by the USDC/USD answer, scaled as in 4.5.
- **Secondary price:** the ETH/BTC answer times the BTC/USD answer, divided by the same USDC/USD answer. These are different Chainlink feeds that reach the same quantity by another route.
- **Disputed state:** the adapter returns `disputed = true` when `|primary - secondary| / primary` exceeds the tolerance, 3 percent by default. The market then applies rule 7 in 4.2.
- **Why this source and not a DEX average:** a time-weighted DEX price lags during a crash, so it would raise a dispute exactly when liquidations are needed and let bad debt build. A second independent oracle network, such as Pyth or RedStone, is a reasonable v1.1 alternative, but it needs pull-style price updates and extra code.
- **What the cross-check catches:** a wrong feed address, a decimals mistake, a single-feed fault. **What it does not catch:** both routes failing together, or a collateral token that loses its backing while the feeds still show par. That second case is the job of the guardian pause and the monitor's market-price check.
- **Feed decimals** are read from each feed's `decimals()`, never assumed.
- **Round validity:** reject a zero or negative answer, a zero `updatedAt`, and `block.timestamp - updatedAt` above the staleness limit.
- **Sequencer check** applies only when `sequencerFeed` is not the zero address: revert if the sequencer is down, or if `block.timestamp - startedAt` is within `gracePeriod`.

Starting values below are from memory and are illustrative. Claude Code must not use any of them until you confirm each against the Chainlink data feeds page; bounds are calibrated in phase 14.

| Feed | Typical heartbeat | Typical deviation threshold | Illustrative bounds | Staleness limit |
| --- | --- | --- | --- | --- |
| ETH/USD | 3,600 s | 0.5 percent | 200 to 50,000 USD | heartbeat + 900 s |
| USDC/USD | 86,400 s | 0.25 percent | 0.80 to 1.20 USD | heartbeat + 900 s |
| BTC/USD | 3,600 s | 0.5 percent | 5,000 to 500,000 USD | heartbeat + 900 s |
| ETH/BTC | look up | look up | look up | heartbeat + 900 s |

On Sepolia, deploy with mock feeds that you control, so you can trigger disputes and failures. Real feeds are exercised in the mainnet-fork tests in phase 12.

### 4.8 Events, errors and storage

**Events**

- `Supply(address indexed caller, address indexed onBehalf, uint256 assets, uint256 shares)`
- `Withdraw(address indexed caller, address indexed receiver, uint256 assets, uint256 shares)`
- `SupplyCollateral(address indexed caller, address indexed onBehalf, uint256 assets)`
- `WithdrawCollateral(address indexed caller, address indexed receiver, uint256 assets)`
- `Borrow(address indexed caller, address indexed receiver, uint256 assets, uint256 shares)`
- `Repay(address indexed caller, address indexed onBehalf, uint256 assets, uint256 shares)`
- `Liquidate(address indexed liquidator, address indexed borrower, uint256 repaidAssets, uint256 repaidShares, uint256 seizedCollateral, uint256 badDebtAssets)`
- `AccrueInterest(uint256 interest, uint256 feeShares, uint256 rate)`
- `BadDebt(address indexed borrower, uint256 assets, uint256 shares)`
- `BorrowPaused(uint256 until)`, `SupplyPaused(uint256 until)`, `Unpaused()`
- `FeeSet(uint256 fee)`, `FeeRecipientSet(address recipient)`, `GuardianSet(address guardian)`

**Custom errors**

`ZeroAddress`, `InvalidLTV`, `InvalidFee`, `ZeroAmount`, `InconsistentInput` (both or neither of assets and shares given), `InsufficientLiquidity`, `InsufficientCollateral`, `InsufficientShares`, `ExceedsBorrowLimit`, `BelowMinDebt`, `SupplyCapExceeded`, `CollateralCapExceeded`, `BorrowCapExceeded`, `NotLiquidatable`, `OracleDisputed`, `BorrowIsPaused`, `SupplyIsPaused`, `NotGuardian`. The oracle adapter adds `StaleRound`, `InvalidPrice`, `PriceOutOfBounds`, `SequencerDown` and `GracePeriodActive`. Ownership errors come from OpenZeppelin.

**Storage in `LendingMarket`**

- Immutables: every field of `MarketParams` except the mutable ones below, plus the two token decimals.
- State: `totalSupplyAssets`, `totalSupplyShares`, `totalBorrowAssets`, `totalBorrowShares`, `totalCollateral`, `lastUpdate`, all `uint256` in v1. Packing is a later optimization.
- Mappings from address to `uint256`: `supplyShares`, `borrowShares`, `collateral`.
- Mutable settings (rule 9 in 4.2 only): `fee`, `feeRecipient`, `guardian`, and the pause deadlines `borrowPausedUntil` and `supplyPausedUntil`, both `uint64`. Everything else is fixed at deployment.
- A function is paused when `block.timestamp < pausedUntil`. Unpausing sets the deadline to 0.

### 4.9 Differential test data format

Phase 12 replays random action sequences generated by the Python model. Use this exact shape, with every amount as a decimal string, because values exceed what JSON numbers hold safely.

```json
{
  "params": { "borrowLTV": "750000000000000000", "LLTV": "800000000000000000", "minDebt": "100000000", "fee": "100000000000000000" },
  "actors": 6,
  "steps": [
    { "action": "supply", "actor": 0, "assets": "1000000000", "shares": "0", "warp": 0, "price": "0" },
    { "action": "setPrice", "actor": 0, "assets": "0", "shares": "0", "warp": 0, "price": "3000000000000000000000000000" }
  ],
  "expected": [
    { "reverted": false, "revertError": "", "totalSupplyAssets": "1000000000", "totalSupplyShares": "1000000000000000", "totalBorrowAssets": "0", "totalBorrowShares": "0", "totalCollateral": "0",
      "actorStates": [ { "supplyShares": "1000000000000000", "borrowShares": "0", "collateral": "0" } ] },
    { "reverted": false, "revertError": "", "totalSupplyAssets": "1000000000", "totalSupplyShares": "1000000000000000", "totalBorrowAssets": "0", "totalBorrowShares": "0", "totalCollateral": "0",
      "actorStates": [ { "supplyShares": "1000000000000000", "borrowShares": "0", "collateral": "0" } ] }
  ]
}
```

The example assumes no seed deposit, so 1,000 USDC mints 10^15 shares (1,000,000,000 x 10^6 / 1).

- **Actions:** `supply`, `withdraw`, `supplyCollateral`, `withdrawCollateral`, `borrow`, `repay`, `liquidate`, `setPrice`, `donateLoan`, `donateCollateral`, `warp`.
- **Step fields:** `action`, `actor` (index into the actor list), `assets` and `shares` (exactly one nonzero where the function takes both), `warp` (seconds to advance before the action), `price` (a new P36, or "0" to leave it unchanged).
- **One expected entry per step,** with `reverted`, `revertError` (the error name, or empty), the five market totals, and one `actorStates` entry per actor.
- **Generation:** `python model/gen_vectors.py --seed N --steps 500 --out test/vectors/seq_NNN.json`. Produce at least 20 seeds. The generator must drop prices on purpose so liquidations and bad debt occur.
- **Replay:** the Foundry test in `test/unit/Differential.t.sol` reads each file with `vm.readFile` and `vm.parseJson`, applies each step, catches reverts by error name, and compares with exact equality. Foundry decodes JSON objects into structs by sorting keys alphabetically, so declare the Solidity struct fields in alphabetical order of the JSON keys; confirm this in the Foundry cheatcode docs.

### 4.10 Decisions already made for you

These are defaults so Claude Code never has to guess. None is final until you confirm it in `docs/decisions.md`. If a value is missing or unconfirmed, Claude Code must ask.

| Decision | Default | Confirm by |
| --- | --- | --- |
| Secondary oracle | Composite of Chainlink ETH/BTC and BTC/USD, tolerance 3 percent (see 4.7) | Before phase 9 |
| Oracle-disputed behavior | Block `borrow`, `withdrawCollateral` and `liquidate` | After the phase 14 simulation |
| Owner delay | OpenZeppelin `TimelockController`; 1 hour on Sepolia, 48 hours before any mainnet use; the Safe is both proposer and executor; the timelock's own admin role is renounced after setup | Before phase 17 |
| Chain | Ethereum Sepolia with mock feeds; real feeds only in mainnet-fork tests | Phase 1 |
| Rate model | Kinked: base 0 percent, kink 80 percent, 4 percent APR at the kink, 60 percent APR maximum | Phase 14 |
| Compiler | Latest stable Solidity 0.8.x, proposed by Claude Code and confirmed by you | Phase 1 |
| Fee | 10 percent of interest, hard cap 25 percent | Phase 14 |
| Pause | 72 hours; the guardian is a Safe, with an optional pause-only bot | Phase 8 |
| `minDebt` and `dustCollateralValue` | 100 USDC and 5 USDC | Phase 14 |
| Caps | Start low: 100,000 USDC supply, 50 WETH collateral, 70,000 USDC borrow | Phase 14 |
| Liquidity seed | 10 USDC, credited to the dead address | Phase 17 |

### 4.11 Risk register (source for docs/threat-model.md)

Phase 15 turns each row into a written threat-model entry linked to its tests.

| Risk | Defense | Where tested |
| --- | --- | --- |
| First-depositor inflation | Virtual offsets and the burned seed | Phase 6 |
| Donation and exchange-rate manipulation | Internal accounting only, never `balanceOf` | Phases 6, 11, 13 |
| Rounding drift | The rounding table in 4.5 | Phases 3, 11, 12 |
| Reentrancy through hook tokens | Checks-effects-interactions, guard, token allowlist | Phase 13 |
| A function that lowers collateral or raises debt without a health check | All-selectors fuzz, no donate function | Phase 11 |
| Stale or invalid oracle price | Round, staleness and bounds checks | Phase 9 |
| Oracle decimals error | One normalization function, mainnet-fork check | Phases 9, 12 |
| Oracle misconfiguration (a wrong bound or feed) | Bounds, secondary cross-check, deploy-time read-back | Phases 9, 17 |
| Single-venue price spike | Aggregated feeds plus cross-check | Phase 13 |
| Thin or manipulable collateral | Token allowlist and caps | Phases 7, 13 |
| Collateral token loses its backing | Caps, guardian pause, monitor auto-pause | Phases 14, 16 |
| Liquidation worsens health | LIF formula | Phases 10, 11 |
| Dust positions and delayed bad-debt recognition | `minDebt`, no-dust rule, dust sweep | Phase 10 |
| Self-liquidation profit | Gain at most the bonus | Phase 10 |
| Hidden bad debt | Write-off and `BadDebt` event | Phases 10, 14 |
| Suppliers locked at full utilization | Steep curve, UI warning | Phases 6, 14 |
| Admin key compromise | No upgrade path, timelock, pause-only guardian, Safe, signer security | Phases 8, 17 |
| Pause abuse or a stolen bot key | Pause expiry, owner can replace the guardian | Phase 8 |
| Unlimited token approvals in the frontend | Exact approvals | Phase 16 |
| Mistakes in AI-assisted code | Human derivation rule, `/review`, hand-checks, gates | Every phase |

## 5. Step-by-step build: 17 phases

Save this section as `docs/playbook.md`, so `/phase N` can read it. Do the setup in section 3 first. Each phase runs in its own fresh session: `/clear`, then `/phase N`, approve the plan, let Claude write failing tests before code, run `/review` and `/gate`, then commit. The prompt shown is what the command asks Claude Code to do. Anything marked hand-check is yours: derive it independently before accepting it.

**Read first.** Each phase prompt assumes Claude Code has read the spec sections below (in `docs/spec.md`, numbered as in section 4 here) before it plans. The `/phase` command should tell it to.

| Phase | Spec sections to read first |
| --- | --- |
| 1 | None (setup and layout only) |
| 2 | 4.1, 4.2, 4.5 |
| 3 | 4.5 |
| 4 | 4.5, 4.6 (`IRateModel`), 4.10 (rate parameters) |
| 5 | 4.1, 4.2 rules 1 and 2, 4.6, 4.8 |
| 6 | 4.2 rules 1, 5 and 8; 4.5 |
| 7 | 4.2 rules 3, 5 and 8; 4.5 |
| 8 | 4.2 rule 9; 4.8; 4.10 (pause and owner delay) |
| 9 | 4.2 rules 6 and 7; 4.6 (`IOracleAdapter`); 4.7 |
| 10 | 4.2 rule 4; 4.5 (liquidation sequence); invariants 8, 11, 12 in 4.4 |
| 11 | 4.4; 4.2 |
| 12 | 4.7; 4.9 |
| 13 | 4.4; 4.11 |
| 14 | 4.1; 4.7; 4.10 |
| 15 | All of docs/spec.md; 4.11 is the threat-model source |
| 16 | 4.6; 4.8 (events); 4.7 |
| 17 | 4.6 (`DeployAndSeed`); 4.7; 4.10 (owner delay, seed) |

### Phase 1: Repo, CI and Foundry config (week 1)

```text
Set up the Foundry project per CLAUDE.md. Install forge-std and OpenZeppelin contracts. Pin solc 0.8.x in foundry.toml (ask me which patch version). Add two profiles: default (fuzz 256 runs) and ci (fuzz 10000 runs, invariant runs 256, depth 100). Create the folder layout from the plan: src, src/libraries, test/unit, test/fuzz, test/invariant, test/fork, test/exploits, test/mocks, script, model, bot, indexer, web, docs. Add GitHub Actions running forge fmt --check, forge build, forge test with the ci profile, and slither. Add .gitignore for out, cache, .env and CLAUDE.local.md. Install nothing else.
```

- Done when: `forge build` passes on the empty skeleton, CI is green on push, and `/context` shows CLAUDE.md loaded.
- Commit: `phase 1: repo, CI, tooling`

### Phase 2: Spec and Python reference model (week 1)

```text
docs/spec.md already holds the canonical spec and the math appendix. Read it fully. Then write model/ in Python using fractions: share conversions with explicit rounding, accrual with fee shares, the kinked rate, price scaling, borrow and liquidation limits, LIF, the full liquidation sequence with dust rules and bad debt. Add pytest tests with these hand-checked cases: 1 WETH at 3000 USD is worth 3000 USDC; at borrowLTV 75 percent and LLTV 80 percent the borrow limit is 2250 USDC and the liquidation limit is 2400 USDC; LIF at LLTV 80 percent is about 1.0638; supplying 1,000,000,000 USDC units into an empty market mints 10^15 shares; each rounding direction in the table. Write no Solidity yet, and do not write the vector generator until phase 12.
```

- Done when: `pytest model/` passes, every spec rule has a model function, and you re-derived two formulas by hand (hand-check).
- Commit: `phase 2: spec and reference model`

### Phase 3: SharesMath library (week 2)

```text
Write src/libraries/SharesMath.sol with toSharesDown, toSharesUp, toAssetsDown and toAssetsUp using OpenZeppelin Math.mulDiv and virtual offsets 1e6 and 1. Tests first. Unit tests use values from the Python model. Fuzz tests: assets to shares to assets never returns more than the input; each rounding direction holds for any input; no overflow across realistic ranges; zero-supply behavior.
```

- Done when: fuzz passes at the ci profile and the library matches model vectors.
- Commit: `phase 3: shares math`

### Phase 4: Rate model (week 2)

```text
Write src/InterestRateModel.sol, a kinked model with immutable parameters, exposing a non-view borrowRate function that takes the market state and returns a per-second WAD rate. Tests first: utilization 0, at the kink, at 100 percent, monotonic increase, exact match with the Python model. Add a mock stateful rate model proving a non-view model can be called during accrual.
```

- Done when: the curve matches the model to the last unit and the stateful mock works.
- Commit: `phase 4: interest rate model`

### Phase 5: Market skeleton and accrual (week 3)

```text
Write the skeleton of src/LendingMarket.sol: immutables from spec 4.1, constructor validation, storage, custom errors, events, ReentrancyGuard, and accrueInterest with fee shares. Validate: nonzero addresses; 0 < borrowLTV <= LLTV < WAD; fee within the cap; minDebt and caps set; token decimals read from the tokens. Create mock tokens with 6 and 18 decimals. Tests first: each bad constructor argument reverts; accrual matches the model over random time jumps; accruing twice in one block changes nothing; fee shares go to feeRecipient.
```

- Done when: accrual matches the model and every constructor revert is tested.
- Commit: `phase 5: market skeleton and accrual`

### Phase 6: Supply and withdraw (week 3)

```text
Implement supply and withdraw, with assets or shares variants (exactly one nonzero), the supply cap check and rounding per the spec. Neither function reads the oracle. Tests first: deposit, wait, withdraw matches the model; withdraw everything by shares leaves zero; the first-depositor attack; deposit 1 wei then donate a large amount directly then a second user deposits (shares must not round to zero); withdraw reverts cleanly at 100 percent utilization; a direct donation does not change supplyCap behavior.
```

- Done when: the empty-market and donation tests pass and nothing reads `balanceOf` for accounting.
- Commit: `phase 6: supply and withdraw`

### Phase 7: Collateral, borrow and repay (week 4)

```text
Implement supplyCollateral, withdrawCollateral, borrow and repay (assets or shares variants). Use a mock oracle with a settable price. borrow and withdrawCollateral enforce borrowLimit. borrow also checks available liquidity and borrowCap. supplyCollateral checks collateralCap. borrow and repay leave debt at zero or at least minDebt. repay never reads the oracle. Tests first: every revert path; borrowing exactly to borrowLimit leaves a position that is not liquidatable; repay all by shares ends at exactly zero even when interest accrues between quote and execution; direct donations do not move any cap.
```

- Done when: every happy path and revert path has a test and `repay` works with the oracle reverting.
- Commit: `phase 7: collateral, borrow, repay`

### Phase 8: Roles, pause and expiry (week 4)

```text
Implement owner (Ownable2Step, timelock-ready), guardian, pauseBorrow and pauseSupply with expiry per spec 4.2 rule 9. Tests first: the guardian can do nothing except pause; a pause lapses after pauseDuration; no pause blocks repay, loan-token withdraw or health-checked withdrawCollateral; the owner can unpause, replace the guardian and set the fee within the cap. Liquidate is not implemented yet; leave a TODO test to extend in phase 10.
```

- Done when: access-control tests cover every privileged function.
- Commit: `phase 8: roles and pause`

### Phase 9: Oracle adapter (week 5)

```text
Write src/OracleAdapter.sol per spec rules 6 and 7: Chainlink latestRoundData for the collateral and loan-token feeds; staleness by heartbeat plus margin; zero or negative answers; incomplete rounds; immutable min and max bounds; decimals normalized to P36 in one function; optional sequencer feed with a grace period; a secondary-source comparison with a tolerance that produces a disputed flag. Do not invent feed addresses; use mocks and ask me for real addresses. Tests first: a mock feed for every rejection; the WETH/USDC 3000 case gives P36 of 3000e24; fault injection with price 0, ETH at 1 USD, a huge price, a stale round, a reverting feed and a wrong-decimals feed; sequencer down and inside the grace period; the disputed flag toggles.
```

- Done when: every rejection is tested, and you checked bounds, heartbeats and decimals against independent data (hand-check).
- Commit: `phase 9: oracle adapter`

### Phase 10: Liquidation and bad debt (week 6)

```text
Implement liquidate per spec rule 4: the LIF formula, repaid at most debt, seized at most collateral, the no-dust rule, the dust-collateral sweep, bad-debt write-off, and events. Apply the oracle-disputed rule from spec rule 7. Tests first: liquidation only above liquidationLimit; partial and full liquidations; LIF times LLTV below 1 for every allowed LLTV; self-liquidation gains at most the bonus; an absurd price is clamped; the dust sweep realizes bad debt; the pause tests from phase 8 now include liquidate; in the disputed state borrow, withdrawCollateral and liquidate revert while supply, repay and loan-token withdraw work.
```

- Done when: invariants 8, 11 and 12 hold in unit scenarios.
- Commit: `phase 10: liquidation and bad debt`

### Buffer week 7

Use it to fix the debt from phases 1 to 10, re-read the spec against the code with `spec-checker`, and update docs/decisions.md. Do not add features.

### Phase 11: Invariant suite (week 8)

```text
Build test/invariant/Handler.sol and the invariant tests for spec 4.4. Actors: 4 suppliers, 4 borrowers, 2 liquidators and one unlimited-capital actor. Handler actions: supply, withdraw, supplyCollateral, withdrawCollateral, borrow, repay, liquidate, warp time, move the price, donate tokens directly to the market, pause and unpause. Add an all-selectors target that calls every external function with bounded arbitrary arguments. Keep ghost variables for conservation. Configure runs and depth in foundry.toml.
```

- Done when: all 13 invariants hold at ci settings, and breaking one rounding direction on purpose makes an invariant fail.
- Commit: `phase 11: invariant suite`

### Phase 12: Differential and fork tests (week 9)

```text
Write model/gen_vectors.py, which generates random action sequences with expected results in the JSON format of spec 4.9 (python model/gen_vectors.py --seed N --steps 500 --out test/vectors/seq_NNN.json). Produce at least 20 seeds, dropping prices on purpose so liquidations and bad debt occur. Write test/unit/Differential.t.sol, which replays each file and compares every total and every actor state with exact equality, catching reverts by error name. Add fork tests (RPC URL from the environment) for the full flow with real WETH, USDC and Chainlink feeds. Ask me for the feed addresses, heartbeats and decimals. On the fork, assert that the adapter's primary and secondary prices agree within the tolerance.
```

- Done when: the model and the contract agree exactly and the fork test passes.
- Commit: `phase 12: differential and fork tests`

### Phase 13: Exploit regressions (week 9)

```text
Create test/exploits/ with toy vulnerable versions that must fail against our market: (1) an Euler-style donate function without a health check; (2) a Compound-style empty market with exchange-rate inflation; (3) hook-token reentrancy at every transfer point; (4) a single-venue price spike; (5) cap bypass through donation; (6) a misconfigured oracle bound. For each, show the exploit works on the toy version and reverts or has no effect on the real market.
```

- Done when: all six exploits succeed on the toys and fail on the market.
- Commit: `phase 13: exploit regressions`

### Phase 14: Simulation and parameter freeze (week 10)

```text
In model/sim/, write the Python scenarios from the plan: a 30 percent drop in an hour with a 10-minute oracle lag; liquidators offline for an hour; a gas spike; utilization stuck at 100 percent; a slow 50 percent decline; a whipsaw; the oracle-disputed state blocking liquidation for N minutes; and a collateral depeg with the oracle lagging. Report bad debt, supplier loss and time to restore health. Plot bad debt against LLTV and borrowLTV. Recommend parameters but do not change the spec.
```

- Done when: charts are in docs/sim/, and you decided the parameters and the oracle-disputed rule and logged both in docs/decisions.md (decision).
- Commit: `phase 14: simulation and parameters`

### Phase 15: Hardening (week 11)

```text
Run mutation testing on src/ (propose the tool and config, ask before installing), plus Slither and Aderyn. For each surviving mutant, write a test that kills it or explain why it is equivalent. Triage every static-analysis finding in docs/static-analysis.md with a decision. Add NatSpec to all external functions. Create a gas snapshot. Finalize docs/threat-model.md with one entry per row of spec 4.11, each linked to its test file and test name.
```

- Done when: no unexplained survivors, every finding has a written decision, and the coverage report is in the README.
- Commit: `phase 15: hardening`

### Phase 16: Off-chain pieces and frontend (week 12)

```text
Create bot/, indexer/, monitor/ and web/ in TypeScript with viem. Indexer: subscribe to market events and store positions and health (propose a library before installing). Keeper: poll positions, simulate liquidate with eth_call, estimate gas, and send only if profitable; handle failures and RPC outages. Monitor: alert on a stale oracle, the disputed state, utilization above 90 percent, bad-debt events and admin events, with a pause-only guardian action behind an explicit flag. Frontend (Next.js, wagmi, viem): supply, withdraw, collateral, borrow and repay; show borrowLimit and liquidationLimit with a health bar; request exact token approvals; simulate before the wallet prompt; show paused and disputed states. Test everything against an anvil fork.
```

- Done when: the bot liquidates an underwater position on a fork with no manual help, and the monitor triggers the pause on a simulated oracle dispute.
- Commit: `phase 16: off-chain and frontend`

### Phase 17: Deployment, docs and write-up (week 13)

```text
Write the deploy-and-seed helper (spec 4.6) and script/Deploy.s.sol. The helper deploys the market and supplies the seed in the same transaction, crediting the shares to the dead address. The script deploys the oracle adapter and rate model first, then an OpenZeppelin TimelockController with the delay from spec 4.10 and makes it the market owner, then reads back every immutable parameter and asserts it against the expected value, and asserts that the adapter's primary price is within tolerance of its secondary price. On Sepolia use mock feeds that I control, and ask me for any address you need. Dry-run on a fork, then deploy to Sepolia and verify the contracts. Ask me for the Safe addresses: the Safe becomes the timelock proposer and executor and the guardian, and the timelock admin role is renounced. Write docs/runbook.md (how the guardian pauses, who is on call, what to check first). Write the README with known limitations, the threat model, simulation charts and coverage. Draft a public write-up. Prepare an audit pack: scope, commit hash, spec and test summary.
```

- Done when: the whole flow works from the frontend on Sepolia, ownership is with the Safe, and a stranger could review the repo without asking you anything.
- Commit: `phase 17: deployment, docs, audit pack`

### Buffer week 14

Fix what the deployment exposed, rehearse the incident runbook once on the fork, and publish the write-up. Mainnet is a separate decision that needs an independent audit, deposit caps, a bug bounty and legal advice.

## 6. Quality gates, review rules and when Claude Code gets stuck

Do not start the next block of phases until the gate before it passes. A gate is checked by you, not by Claude Code saying the tests are green.

| Gate | After phase | Pass condition |
| --- | --- | --- |
| Spec frozen | 2 | The model reproduces the hand-checked cases and you re-derived two formulas by hand |
| Core accounting | 6 | Model parity, and the empty-market and donation tests pass |
| Money paths | 10 | All unit tests pass, oracle fault tests pass, and invariants 8, 11 and 12 hold in scenarios |
| Invariants | 11 | All 13 hold at ci settings and a deliberately planted bug is caught |
| Hardening | 15 | Mutants and static findings are resolved or explained, and the threat model is complete |
| Testnet | 17 | Full flow works on Sepolia, ownership is with the Safe, and the runbook was rehearsed once |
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
| Hits a usage limit | Stop at a green commit; at the end of each session ask Claude Code to update docs/progress.md, and resume next time |
| Stop hook is too slow on invariant tests | The hook runs the default profile only; run the ci profile through `/gate` |

### Where this playbook replaces the plan doc

The step lists in plan sections 6, 11 and 12, the timeline in section 10, and the health, bonus and close-factor wording in sections 4.5, 5.7 and 5.8 are superseded by sections 4 and 5 here. This playbook is now self-contained: Claude Code needs only docs/spec.md (section 4) and docs/playbook.md (section 5). The plan doc is background reading for you.

### Sources

From search results; the pages were not individually opened, and Claude Code changes quickly, so check the current docs before relying on a detail.

- [How Claude remembers your project (CLAUDE.md, auto memory, imports, /init)](https://code.claude.com/docs/en/memory)
- [Claude Code docs index](https://code.claude.com/docs/llms.txt)
- [Custom slash commands and frontmatter (Agent SDK docs)](https://platform.claude.com/docs/en/agent-sdk/slash-commands)
- [Permissions and hooks (SDK permissions docs)](https://docs.anthropic.com/en/docs/claude-code/sdk/sdk-permissions)
- Community guides used for hook, subagent and settings examples: [hooks examples](https://dev.to/mohd_yusufkhan_6c2088c04/claude-code-hooks-pretooluse-posttooluse-and-stop-examples-3460), [settings and permissions day-one setup](https://dev.to/promptmaster/coming-to-claude-code-from-codex-7-things-to-set-up-on-day-one-1n14), [subagent frontmatter](https://nuxt.com/modules/nuxt-claude-devtools)
- The lending protocol plan this playbook builds on: the Isolated Lending Protocol: Build Plan doc

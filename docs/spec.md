# Lending Market: Canonical Spec

This file is the single source of truth for the build. The math is in 4.5 (Appendix A), so the file is self-contained. The rules below define limits, liquidation and everything else the contracts must do.

Section numbers (4.x) are kept from the original playbook doc so references such as "spec 4.6" stay valid. Revised 2026-12-13 after review: changes are marked **(R-x)** and listed in docs/decisions.md under "Changes from review". Change this file only through docs/decisions.md.

## 4.1 Constructor parameters (immutable except where rule 9 allows changes)

Values are illustrative starting points for a WETH/USDC market on Ethereum Sepolia. Simulate them before freezing.

| Parameter | Illustrative value | Rule |
| --- | --- | --- |
| `loanToken`, `collateralToken` | USDC (6 decimals), WETH (18 decimals) | Allowlisted only: no hooks, no rebasing, no fee-on-transfer |
| `oracle` | OracleAdapter address | Verified at deploy against an independent source |
| `rateModel` | Kinked: base 0, kink 80, 4 at the kink, 60 percent APR maximum | Fixed at deployment. `borrowRate` is non-view so a stateful model can be used in a future market; `borrowRateView` returns the same value without changing state **(R-D)** |
| `borrowLTV` | 75 percent | At most `LLTV` |
| `LLTV` | 80 percent | Below 100 percent |
| `minDebt` | 100 USDC | Any borrow, repay or liquidation leaves debt at zero or at least this |
| `dustCollateralValue` | 5 USDC | Below this value, leftover collateral is swept in liquidation |
| `supplyCap`, `collateralCap`, `borrowCap` | Start low | Enforced on internal totals, never on `balanceOf` |
| `fee` | 10 percent of interest | Hard cap 25 percent |
| `feeRecipient`, `owner`, `guardian` | Safe multisigs; guardian may be a pause-only bot | Owner actions go through a timelock |
| `pauseDuration` | 72 hours | A pause lapses on its own after this time. The guardian cannot pause the same function again until a further `pauseDuration` has passed (cooldown). Only the owner can unpause early, and nobody can extend a pause **(R-C)** |
| `sequencerFeed`, `gracePeriod` | Zero address on Ethereum; 1 hour on an L2 | Zero address disables the check |

Not a parameter: the liquidation bonus. It is derived from `LLTV`.

## 4.2 Rules

1. **Accounting.** Internal totals only. Virtual offsets V\_S = 10^6 and V\_A = 1. Rounding always favors the protocol, as in the rounding table in 4.5. A `supply` that would mint zero shares reverts with `ZeroAmount`, so no deposit is silently lost to rounding **(R-O)**.
2. **Order of operations.** In every state-changing function: accrue interest, check conditions, update state, transfer tokens last. A reentrancy guard sits on every entry point. Token transfers use OpenZeppelin `SafeERC20` **(R-L)**. The owner setters `setFee` and `setFeeRecipient` also accrue interest before changing anything, so interest earned before the change uses the old fee and the old recipient **(R-B)**. When several checks would fail at once, the error raised is the first in the check order in 4.12 **(R-G)**.
3. **Borrow and liquidation limits.** Let V be the collateral value in loan units, floor of C times P36 divided by 10^36.

```latex
borrowLimit = \lfloor V \cdot borrowLTV / WAD \rfloor \qquad liquidationLimit = \lfloor V \cdot LLTV / WAD \rfloor
```

`borrow` and `withdrawCollateral` require debt at most `borrowLimit` afterwards. A position is liquidatable only when debt exceeds `liquidationLimit`.

4. **Liquidation.** The bonus factor is `LIF = min(1.15, 1 / (0.3 x LLTV + 0.7))`. Seized collateral is `floor(R x LIF x 10^36 / P36)`. Repaid amount never exceeds the borrower's debt, and seized collateral never exceeds the borrower's collateral. If remaining collateral value is below `dustCollateralValue` while debt remains, seize the rest. When collateral reaches zero with debt remaining, write off the remaining debt as bad debt, using the bad-debt step in 4.5. Only then the no-dust rule applies: if collateral remains, the liquidation must leave zero debt or at least `minDebt`, or it reverts. A liquidation that uses up all of the collateral never reverts for dust, so an underwater position can always be liquidated and its bad debt recognized **(R-A)**.
5. **Caps.** `supply` checks `supplyCap` against total supply assets, `supplyCollateral` checks `collateralCap` against total collateral, `borrow` checks `borrowCap` against total borrow assets. A direct token transfer into the contract changes none of them.
6. **Oracle.** The adapter reverts on a stale round, a zero or negative answer, an incomplete round, a price outside the immutable bounds, or an L2 sequencer that is down or still inside the grace period. Decimals are normalized once, in one function.
7. **Oracle-disputed state (decision to confirm).** If the primary and secondary prices (see 4.7) differ by more than the tolerance (3 percent by default), `borrow`, `liquidate` and `withdrawCollateral` by a caller with debt revert. `supply`, `repay`, loan-token `withdraw` and `withdrawCollateral` by a caller with no debt keep working **(R-N)**. The state clears automatically when the sources agree again, and nobody can override it. The trade-off is fewer unfair liquidations against bad debt that can build while liquidation is blocked. Quantify it in the phase 14 simulation before accepting it.
8. **Oracle-independent exits.** `supply`, `repay` and loan-token `withdraw` never read the oracle. `withdrawCollateral` reads the oracle only when the caller has debt shares; a caller with zero debt shares skips the oracle and the limit check, since there is nothing to check **(R-N)**.
9. **Roles.** Owner (timelocked): set the fee within the cap, set the fee recipient, unpause, replace the guardian. Guardian: pause new borrowing, and pause new supply and new collateral deposits; nothing else. A pause expires after `pauseDuration`, and the guardian may pause the same function again only after a cooldown of another `pauseDuration` (see 4.8) **(R-C)**. No pause ever blocks `repay`, loan-token `withdraw`, health-checked `withdrawCollateral`, or `liquidate`; those can be blocked only by rule 7.
10. **Seed.** A deploy-and-seed helper deploys the market and supplies a small seed in the same transaction, crediting the shares to a dead address.
11. **Excluded from v1.** Upgradeability, any donate function, flash loans, delegation, hook or rebasing tokens, cross-collateral.

## 4.3 Final interface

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

    // Views (R-D). Each one includes interest accrued since lastUpdate, computed with
    // IRateModel.borrowRateView, so it returns what the next state-changing call would see.
    function expectedTotals() external view returns (uint256 supplyAssets, uint256 supplyShares, uint256 borrowAssets, uint256 borrowShares);
    function supplyAssetsOf(address user) external view returns (uint256);      // shares to assets, rounding down
    function debtOf(address user) external view returns (uint256);              // shares to assets, rounding up
    function borrowLimitOf(address user) external view returns (uint256);       // reverts if the oracle reverts
    function liquidationLimitOf(address user) external view returns (uint256);  // reverts if the oracle reverts
    function isLiquidatable(address user) external view returns (bool);         // false while the oracle is disputed
}
```

`withdraw` and `borrow` act only for `msg.sender`; anyone may `supply` or `repay` for someone else.

The views exist for the frontend, keeper and monitor. They must use the same rounding and the same formulas as the state-changing functions, and a test must show that each view equals the value read after an `accrueInterest()` call in the same block.

## 4.4 Invariants (final list)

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
13. With every pause flag set, `repay`, loan-token `withdraw` and `liquidate` still work (outside the oracle-disputed state). With the oracle reverting or disputed, `repay`, loan-token `withdraw` and `withdrawCollateral` by a caller with no debt still work **(R-N)**.
14. Outside the oracle-disputed state, any position with debt above `liquidationLimit` can be liquidated by some `repaidAssets` value; no liquidatable position is ever stuck **(R-A)**.
15. No action by one user lowers another user's supply shares or collateral, and none raises another user's debt shares, except `liquidate` and a bad-debt write-off **(R-M)**.
16. `lastUpdate` never exceeds `block.timestamp`, and `accrueInterest()` never lowers total supply assets, total borrow assets or total supply shares **(R-M)**.

## 4.5 Appendix A: math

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
4. Burn debt shares and reduce B. If `repaid` equals `debt`, burn all of the borrower's debt shares. Otherwise burn `toSharesDown(repaid)`, never more than they hold. Without the first case, rounding could leave one share of dust after a full repayment **(R-A)**.
5. Dust sweep: if debt remains and the remaining collateral value is below `dustCollateralValue`, seize all remaining collateral for the liquidator as well.
6. Bad debt: if collateral is now 0 and debt shares remain, write off `badDebt = min(B, toAssetsUp(remaining debt shares))`. The cap at B stops rounding from underflowing.

```latex
B \leftarrow B - badDebt \qquad A \leftarrow A - badDebt \qquad T \leftarrow T - borrowShares_u \qquad borrowShares_u \leftarrow 0
```

7. No-dust rule, checked last **(R-A)**: if the borrower still has collateral and their remaining debt is above 0 but below `minDebt`, revert with `BelowMinDebt`. The liquidator must repay enough to leave zero or at least `minDebt`. If collateral is 0, step 6 has already cleared the debt, so this rule never blocks a liquidation that uses up the collateral.

   Worked case that the old order got wrong: debt 150 USDC, collateral worth 120 USDC, LLTV 80 percent. The largest liquidation seizes all collateral and repays about 112.8 USDC. Collateral is now 0, so the remaining 37.2 USDC is written off as bad debt and the call succeeds. Under the old order, step 5 reverted on the 37.2 USDC of dust and the position could never be fully liquidated.
8. Token transfers last: the liquidator pays the loan token in and receives collateral out.

## 4.6 Contracts, interfaces and names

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
    /// The rate borrowRate would return now, without updating any state. Used by the market's views (R-D).
    function borrowRateView(uint256 totalSupplyAssets, uint256 totalBorrowAssets) external view returns (uint256);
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

## 4.7 Oracle design and the numbers to verify

- **Primary price:** the ETH/USD answer divided by the USDC/USD answer, scaled as in 4.5.
- **Secondary price:** the ETH/BTC answer times the BTC/USD answer, divided by the same USDC/USD answer. These are different Chainlink feeds that reach the same quantity by another route.
- **Disputed state:** the adapter returns `disputed = true` when `|primary - secondary| / primary` exceeds the tolerance, 3 percent by default. The market then applies rule 7 in 4.2.
- **Why this source and not a DEX average:** a time-weighted DEX price lags during a crash, so it would raise a dispute exactly when liquidations are needed and let bad debt build. A second independent oracle network, such as Pyth or RedStone, is a reasonable v1.1 alternative, but it needs pull-style price updates and extra code.
- **What the cross-check catches:** a wrong feed address, a decimals mistake, a single-feed fault. **What it does not catch:** both routes failing together, or a collateral token that loses its backing while the feeds still show par. That second case is the job of the guardian pause and the monitor's market-price check.
- **Feed decimals** are read from each feed's `decimals()`, never assumed.
- **Round validity:** reject a zero or negative answer, a zero `updatedAt`, and `block.timestamp - updatedAt` above the staleness limit.
- **Sequencer check** applies only when `sequencerFeed` is not the zero address: revert if the sequencer is down, or if `block.timestamp - startedAt` is within `gracePeriod`.

Starting values below are from memory and are illustrative. Claude Code must not use any of them until you confirm each against the Chainlink data feeds page; bounds are calibrated in phase 14. Verify them in week 1 (task 0 in docs/playbook.md) and record the confirmed values in docs/decisions.md. Check first that an ETH/BTC feed exists on Ethereum mainnet with a usable heartbeat: the whole secondary-price design depends on it. If it does not, choose another secondary source before phase 9 **(R-J)**.

| Feed | Typical heartbeat | Typical deviation threshold | Illustrative bounds | Staleness limit |
| --- | --- | --- | --- | --- |
| ETH/USD | 3,600 s | 0.5 percent | 200 to 50,000 USD | heartbeat + 900 s |
| USDC/USD | 86,400 s | 0.25 percent | 0.80 to 1.20 USD | heartbeat + 900 s |
| BTC/USD | 3,600 s | 0.5 percent | 5,000 to 500,000 USD | heartbeat + 900 s |
| ETH/BTC | look up | look up | look up | heartbeat + 900 s |

On Sepolia, deploy with mock feeds that you control, so you can trigger disputes and failures. Real feeds are exercised in the mainnet-fork tests in phase 12.

## 4.8 Events, errors and storage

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

`ZeroAddress`, `InvalidLTV`, `InvalidFee`, `ZeroAmount`, `InconsistentInput` (both or neither of assets and shares given), `InsufficientLiquidity`, `InsufficientCollateral`, `InsufficientShares`, `ExceedsBorrowLimit`, `BelowMinDebt`, `SupplyCapExceeded`, `CollateralCapExceeded`, `BorrowCapExceeded`, `NotLiquidatable`, `OracleDisputed`, `BorrowIsPaused`, `SupplyIsPaused`, `NotGuardian`, `PauseCooldown` **(R-C)**. The oracle adapter adds `StaleRound`, `InvalidPrice`, `PriceOutOfBounds`, `SequencerDown` and `GracePeriodActive`. Ownership errors come from OpenZeppelin.

**Storage in `LendingMarket`**

- Immutables: every field of `MarketParams` except the mutable ones below, plus the two token decimals.
- State: `totalSupplyAssets`, `totalSupplyShares`, `totalBorrowAssets`, `totalBorrowShares`, `totalCollateral`, `lastUpdate`, all `uint256` in v1. Packing is a later optimization.
- Mappings from address to `uint256`: `supplyShares`, `borrowShares`, `collateral`.
- Mutable settings (rule 9 in 4.2 only): `fee`, `feeRecipient`, `guardian`, and the pause deadlines `borrowPausedUntil` and `supplyPausedUntil`, both `uint64`. Everything else is fixed at deployment.
- A function is paused when `block.timestamp < pausedUntil`. The deadlines start at 0.
- **Pause cooldown (R-C).** The guardian may pause a function only when its deadline is 0 or `block.timestamp >= pausedUntil + pauseDuration`; otherwise it reverts with `PauseCooldown`. A pause sets `pausedUntil = block.timestamp + pauseDuration`, and nothing extends a running pause. The owner's `unpause` sets the deadline to `block.timestamp`, not 0, so the cooldown still applies after an early unpause. To stop a compromised guardian, the owner replaces it with `setGuardian`.

## 4.9 Differential test data format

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

## 4.10 Decisions already made for you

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
| Feed numbers in 4.7 | Unverified, from memory | Week 1, task 0 **(R-J)** |
| Pause cooldown | Equal to `pauseDuration` (72 hours) | Phase 8 **(R-C)** |

## 4.11 Risk register (source for docs/threat-model.md)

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
| Collateral token loses its backing | Caps, guardian pause, monitor auto-pause | Phases 14, 16a |
| Liquidation worsens health | LIF formula | Phases 10, 11 |
| Dust positions and delayed bad-debt recognition | `minDebt`, no-dust rule, dust sweep | Phase 10 |
| Underwater position that cannot be liquidated (no-dust rule blocking the last liquidation) | No-dust rule checked after the bad-debt write-off; full repayment burns all shares; invariant 14 **(R-A)** | Phases 10, 11 |
| Fee applied to interest earned before a fee change | Owner setters accrue first **(R-B)** | Phase 8 |
| Self-liquidation profit | Gain at most the bonus | Phase 10 |
| Hidden bad debt | Write-off and `BadDebt` event | Phases 10, 14 |
| Suppliers locked at full utilization | Steep curve, UI warning | Phases 6, 14 |
| Admin key compromise | No upgrade path, timelock, pause-only guardian, Safe, signer security | Phases 8, 17 |
| Pause abuse or a stolen bot key | Pause expiry, pause cooldown **(R-C)**, owner can replace the guardian | Phase 8 |
| Unlimited token approvals in the frontend | Exact approvals | Phase 16b |
| USDC is pausable, upgradeable and can blacklist addresses | Accepted risk, documented in the README: a USDC pause freezes the market, and a blacklisted receiver cannot withdraw or borrow to that address **(R-K)** | Phase 17 (README) |
| Suppliers withdraw ahead of a bad-debt event and leave the loss to others | Accepted for v1, documented as a known limitation; the monitor alerts on large underwater positions **(R-K)** | Phases 14, 16a |
| Repay griefing: a 1-wei repay on someone's behalf front-runs an exact-amount repay so it reverts | The frontend repays in full by shares; test that repay-all by shares succeeds after a third-party repay **(R-K)** | Phases 7, 16b |
| Small positions not worth liquidating on L1 gas | `minDebt`; recheck `minDebt` against mainnet gas before any mainnet decision **(R-K)** | Phase 14 |
| Mistakes in AI-assisted code | Human derivation rule, `/review`, hand-checks, gates | Every phase |

## 4.12 Check order **(R-G)**

When several checks would fail at once, the function reverts with the first failing check in this order. The Python model must follow the same order, because the differential tests in phase 12 match reverts by error name. Every function first passes the reentrancy guard. "Oracle" means: call `price36()`, letting any adapter error through, then revert with `OracleDisputed` if `disputed` is true.

| Function | Order of checks, then effects |
| --- | --- |
| `supply` | `ZeroAddress` (onBehalf), `ZeroAmount`, `SupplyIsPaused`, accrue, `SupplyCapExceeded`, `ZeroAmount` (if zero shares would be minted) **(R-O)**, update, transfer in |
| `withdraw` | `ZeroAddress` (receiver), `InconsistentInput`, accrue, `InsufficientShares`, `InsufficientLiquidity`, update, transfer out |
| `supplyCollateral` | `ZeroAddress` (onBehalf), `ZeroAmount`, `SupplyIsPaused`, accrue, `CollateralCapExceeded`, update, transfer in |
| `withdrawCollateral` | `ZeroAddress` (receiver), `ZeroAmount`, accrue, `InsufficientCollateral`, then only if the caller has debt shares: oracle, `ExceedsBorrowLimit`; update, transfer out **(R-N)** |
| `borrow` | `ZeroAddress` (receiver), `ZeroAmount`, `BorrowIsPaused`, accrue, `BorrowCapExceeded`, `InsufficientLiquidity`, `BelowMinDebt`, oracle, `ExceedsBorrowLimit`, update, transfer out |
| `repay` | `ZeroAddress` (onBehalf), `InconsistentInput`, accrue, `InsufficientShares` (more than the debt), `BelowMinDebt`, update, transfer in |
| `liquidate` | `ZeroAddress` (borrower), `ZeroAmount`, accrue, oracle, `NotLiquidatable`, the liquidation sequence in 4.5 (`BelowMinDebt` at step 7), transfers |
| `OracleAdapter.price36` | `SequencerDown`, `GracePeriodActive`, then for each feed in turn (collateral, loan, ETH/BTC, BTC/USD): `InvalidPrice` (answer at or below 0), `StaleRound` (zero `updatedAt` or too old); then `PriceOutOfBounds` on the primary price |
| Guardian pauses | `NotGuardian`, `PauseCooldown`, set deadline |
| Owner setters | Ownership check (OpenZeppelin), argument checks (`InvalidFee`, `ZeroAddress`), accrue for `setFee` and `setFeeRecipient`, update |

Principle: input checks, pause, accrue, checks that need no price, then the oracle only where a limit check needs it. Confirmed 2026-12-13 with the oracle moved last in `borrow`. To change it later, change the model, this table and the code together, through docs/decisions.md.

# Assignment 2 — DeFi Protocol (AMM / DEX)

## Quick start

```bash
# Install Foundry (if not installed)
curl -L https://foundry.paradigm.xyz | bash && foundryup

# Clone the repo and enter the directory
cd assignment2

# Run all tests
forge test -vvv

# Gas report
forge test --gas-report

# Coverage
forge coverage --report summary

# Fork tests (requires a mainnet RPC URL)
export MAINNET_RPC_URL=https://your-alchemy-or-infura-url
forge test --match-contract ForkTest -vvv

# Slither static analysis
pip install slither-analyzer
slither . --config-file slither.config.json
```

## Project structure

```
src/
  ERC20Token.sol    — minimal ERC-20 (Task 1)
  LPToken.sol       — AMM LP token
  AMM.sol           — constant-product AMM with 0.3% fee (Task 3)
  LendingPool.sol   — simple lending protocol 75% LTV (Task 5)

test/
  ERC20Token.t.sol  — 10 unit tests + fuzz + 2 invariant tests (Task 1)
  ForkTest.t.sol    — mainnet fork tests: USDC supply + Uniswap V2 (Task 2)
  AMM.t.sol         — 16 tests + fuzz (Task 3)
  LendingPool.t.sol — 12 tests (Task 5)

script/
  Deploy.s.sol      — deployment script

.github/workflows/
  test.yml          — CI: build → test → gas report → coverage → Slither (Task 6)

AMM_Analysis.md     — mathematical analysis document (Task 4)
slither.config.json — Slither configuration
foundry.toml        — Foundry configuration (fuzz: 1000 runs, invariant: 256 runs)
```

## Key design decisions

- **No external dependencies** — all contracts written from scratch; only `forge-std` (bundled with Foundry) is used in tests.
- **AMM formula** — `getAmountOut = (amountIn * 997 * reserveOut) / (reserveIn * 1000 + amountIn * 997)` — identical to Uniswap V2.
- **Interest model** — linear per-second accrual at ~10% APR (`RATE_PER_SECOND = 3_170_979_200` in 1e18 fixed-point).
- **Liquidation** — 5% bonus collateral seized; interest paid off before principal.

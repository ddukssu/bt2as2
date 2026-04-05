# CI/CD Pipeline Documentation

## Overview

The pipeline is defined in `.github/workflows/test.yml`.
It runs automatically on every push or pull request to the `main` or `dev` branch.
The goal is to make sure that all contracts compile, all tests pass, and no obvious security issues exist — before any code is merged.

## Pipeline Stages

### Stage 1 — Build and Test (`foundry` job)

This is the first and most important job. It does the following:

1. **Checkout** — downloads the repository code, including submodules (Foundry libraries).
2. **Install Foundry** — installs the `forge` and `cast` tools using the official `foundry-rs/foundry-toolchain` GitHub Action.
3. **Build** — runs `forge build --sizes` to compile all Solidity contracts. The `--sizes` flag prints the bytecode size of each contract so it is easy to see if any contract is close to the 24KB deployment limit.
4. **Run all tests** — runs `forge test -vvv` with verbose output. The `MAINNET_RPC_URL` secret is injected as an environment variable so that fork tests can connect to Ethereum mainnet.
5. **Gas report** — runs `forge test --gas-report` and saves the output to a file `gas-report.txt`. The report shows the minimum, average, and maximum gas cost for every function call in the test suite.
6. **Fuzz and invariant tests** — runs fuzz tests (`testFuzz_` prefix) and invariant tests (`invariant_` prefix) separately with verbose output to make their results easy to read in the CI log.
7. **Upload gas report** — saves `gas-report.txt` as a downloadable artifact in the GitHub Actions run.

### Stage 2 — Coverage (`coverage` job)

This job runs only after the `foundry` job passes (`needs: foundry`).

1. **Install Foundry** — same as Stage 1.
2. **Generate coverage** — runs `forge coverage --report summary`. This shows what percentage of lines and branches in each contract are reached by the tests.
3. **Upload coverage report** — saves the output as an artifact.

### Stage 3 — Static Analysis (`slither` job)

This job runs in parallel with Stage 2, also after `foundry` passes.

1. **Install Python and Slither** — Slither is a Python tool made by Trail of Bits that reads Solidity code and finds common vulnerability patterns (reentrancy, integer overflow, unchecked calls, etc.).
2. **Install Foundry** — Slither needs `solc` (the Solidity compiler) to be available, which Foundry provides.
3. **Run Slither** — runs `slither .` using the `slither.config.json` configuration. The `|| true` at the end means the pipeline does not fail if Slither only finds warnings. The output is saved to `slither-report.txt`.
4. **Upload Slither report** — saves the report as an artifact for manual review.

## Secrets Required

| Secret name      | Where to set it                              | Purpose                        |
|:-----------------|:---------------------------------------------|:-------------------------------|
| `MAINNET_RPC_URL` | GitHub repo → Settings → Secrets → Actions | Allows fork tests to run in CI |

## How to Run Locally

```bash
# Run the same pipeline locally using 'act' (https://github.com/nektos/act)
act -j foundry

# Or run each step manually:
forge build --sizes
forge test -vvv
forge test --gas-report
forge coverage --report summary
slither . --config-file slither.config.json
```

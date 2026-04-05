# AMM Mathematical Analysis

## 1. Constant Product Formula

The pool keeps two token reserves: x (token A) and y (token B).
The rule is that their product never decreases:

```
x * y = k
```

When a trader sends dx tokens A to the pool, the pool must give back dy tokens B.
The product must stay the same after the trade:

```
(x + dx) * (y - dy) = k
```

Solving for dy:

```
dy = (y * dx) / (x + dx)
```

This formula means that as dx gets larger, each token costs more — the pool automatically adjusts the price.
The spot price at any moment is y/x (how many B tokens you get per A token at the margin).

---

## 2. How the 0.3% Fee Changes k Over Time

In practice, the fee is applied to the input before calculating the output:

```
dx_effective = dx * 997 / 1000
dy = (y * dx_effective) / (x + dx_effective)
```

The pool takes the full dx, but gives the trader less than the no-fee formula would give.
So after the swap:

```
x' = x + dx         (full amount deposited)
y' = y - dy         (less output than no-fee case)
k' = x' * y' > k
```

k grows with every swap. Over time this growth goes to liquidity providers when they burn their LP tokens.

---

## 3. Impermanent Loss

When a liquidity provider (LP) deposits tokens, the pool has a price p0 = y/x.
If the market price moves to p1, arbitrageurs trade until the pool price matches p1.
The LP ends up with a different token ratio.

The value of the LP position at price p1 (in token B units) is:

```
V_LP   = 2 * sqrt(k * p1)
V_hold = x0 * p1 + y0          (what the LP would have if just holding)
```

Impermanent loss:

```
IL = V_LP / V_hold - 1 = 2 * sqrt(r) / (1 + r) - 1
```

where r = p1 / p0.

**Example — 2x price increase (r = 2):**

```
IL = 2 * sqrt(2) / (1 + 2) - 1 = 2.828 / 3 - 1 = -0.057 = -5.7%
```

| Price ratio (r) | Impermanent Loss |
|:----------------|:-----------------|
| 1.25x           | -0.6%            |
| 1.50x           | -2.0%            |
| 2.00x           | -5.7%            |
| 3.00x           | -13.4%           |
| 5.00x           | -25.5%           |

IL is called "impermanent" because if the price returns to p0, the loss disappears.
It becomes a real loss only when the LP withdraws at the new price.

---

## 4. Price Impact

The spot price before a trade is p = y/x.
After a trade of size dx, the slippage (difference from spot price) is:

```
slippage = dx / (x + dx)
```

- Trade = 1% of the reserve  → ~1% slippage
- Trade = 10% of the reserve → ~9.1% slippage
- Trade = 50% of the reserve → ~33% slippage

Slippage grows faster than trade size. Large trades get a much worse price than small ones.

---

## 5. Comparison with Uniswap V2

| Feature                          | This AMM              | Uniswap V2 |
|:---------------------------------|:----------------------|:-----------|
| Formula (x * y = k)              | Yes                   | Yes        |
| 0.3% fee                         | Yes                   | Yes        |
| LP token                         | Yes                   | Yes        |
| Slippage protection              | Yes (minAmountOut)    | Yes        |
| Flash swaps                      | No                    | Yes        |
| TWAP price oracle                | No                    | Yes        |
| Protocol fee switch              | No                    | Yes        |
| EIP-2612 permit                  | No                    | Yes        |
| Factory (any token pair)         | No — single pair only | Yes        |
| Re-entrancy lock                 | No                    | Yes        |
| Minimum liquidity (1000 wei burned) | No                 | Yes        |

The most important missing features are:
- **Flash swaps** — let traders borrow tokens within one transaction and return them before the call ends.
- **TWAP oracle** — accumulates time-weighted prices each block, used as a manipulation-resistant price feed.
- **Re-entrancy lock** — protects against attacks that call the contract recursively to drain reserves.
- **Factory** — allows deploying new pairs without any permission, making the DEX open to any ERC-20 token.

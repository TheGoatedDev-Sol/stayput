# Economics

These are worked examples, not forecasts.

## One coin trading $200,000 a day

| | Per day |
|---|---|
| Total fee (1.25%) | $2,500 |
| Team, checked after 24 hours | $800 |
| Team, checked after 7 days | $800 |
| Platform | $400 |
| Meteora | $500 |

- **Always at stake:** about $5,600 in held fees once the coin has traded for a week.

## Compared with pump.fun

Pump.fun's [fees](https://pump.fun/docs/fees) as of 7 December 2026, for coins paired with SOL:

| Stage | Trader pays | Creator gets |
|---|---|---|
| Bonding curve, and up to 420 SOL market cap | 1.25% | 0.30% |
| 420 to 1,470 SOL | 1.20% | 0.95% |
| 3,440 to 4,420 SOL | 1.05% | 0.80% |
| 39,300 to 44,210 SOL | 0.65% | 0.40% |
| 98,240 SOL and up | 0.30% | 0.05% |

The table leaves out some steps. Pump.fun also adds 0.45% to trades made in its own app.

Pump.fun pays creators straight away and keeps paying if the coin collapses. Stay Put's 0.80% can be lost.

We compared the two on the 61 backtest coins that held up, counting only team fees our rules would pay out:

| Team fee | Coins where the team earns more here |
|---|---|
| **0.80% (current)** | **25 of 61** |
| 0.90% | 34 of 61 |
| 1.00% | 53 of 61 |
| 1.10% | 54 of 61 |
| 1.20% | 58 of 61 |

This assumes the same trading volume on both. Run it with [`research/creator_fees.py`](../research/creator_fees.py).

## Why a team would launch here

- It can earn more than on pump.fun while the coin is very small, or once it is large. In between, pump.fun
  currently pays creators more.
- It can show buyers that its bag and its fees are locked.
- It can own up to 20% of supply openly, or none, with the same fee share either way.

The trade-off: no cash from the opening, slower fees, and none of the locked fees if the coin collapses.

## Why someone would buy here

- Everyone, including the team, pays the same opening price.
- The team's public bag is visible, can't be sold for at least 30 days, and then releases slowly.
- Holders receive the fees a team forfeits.

## Platform revenue

At 0.20% of volume:

| Live coins | Volume per coin per day | Platform revenue per 30 days |
|---|---|---|
| 10 | $50,000 | $30,000 |
| 10 | $100,000 | $60,000 |
| 25 | $200,000 | $300,000 |

This depends on a small number of coins that last, not on thousands of launches a day.

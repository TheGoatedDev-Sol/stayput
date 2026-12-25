# Backtest

The fee rules replayed on real pump.fun coins, using hourly prices collected on 24 December 2026.

## Results

> The price check was strengthened after this comparison. The current design pays teams 82%, 42% and 5%
> on the same three groups. See [Price check](price-check.md). The table below is what set the 50% cutoff,
> five strikes and 7-day hold.

Share of locked fees that would have gone to the team:

| Rule | Held up (61 coins) | Survived but crashed at some point (12) | Random coins (54, all crashed) |
|---|---|---|---|
| **Base: 50% cutoff, 5 days, 7-day hold** | **86%** | **45%** | **4%** |
| 14-day hold | 83% | 39% | 3% |
| 3-day hold | 94% | 53% | 5% |
| 40% cutoff | 92% | 56% | 5% |
| 60% cutoff | 80% | 40% | 4% |
| 1 day instead of 5 | 75% | 30% | 4% |
| Compare with the day before (14-day hold) | 91% | 87% | 76% |

Each row changes one thing from the base rule unless noted. Figures are pooled by fee amount, so
high-volume coins count more.

With the base rule and with the current design, 60 of the 61 coins that held up paid the team more than a flat 0.30%
creator fee. Pump.fun's creator fee is higher than that at many sizes. Against its real rates, the team earns more
here on 25 of 61. See [Economics](economics.md#compared-with-pumpfun).

**7 versus 14 days is not settled by this data.** The gap is within the range chance could produce.
Seven days was chosen because teams are paid sooner. It halves the held pot.

## How rare survivors are

Of 493 random coins that graduated 20 to 51 days earlier, one still had at least $10,000 in liquidity.
That shows the rest were inactive, not that each was a scam.

## Method

- **Random group:** graduations drawn at random from pump.fun's on-chain migration records. The first
  60 were priced; 54 had enough data.
- **Surviving group:** 73 coins, 20 to 170 days old, found by keyword search on DexScreener with at
  least $10,000 in liquidity. 61 held up and 12 crashed.
- **Crash:** a fall of at least 80% within 24 hours that did not get back to half in the next week.
- **Replay:** 0.80% of volume, half checked after 1 day and half after the hold. The mark is the
  volume-weighted average price for the day.

## Limits

- **Survivors were picked because they survived.** This shows how the rules treat good coins, not how
  common good coins are.
- **Slow rugs are mostly untested.** Only 4 of the 12 crashes came after the first day, and 6 of the 12
  coins later recovered to at least half of their first-day price.
- It covers trading after graduation only. It does not test the
  opening, team bag, check-ins or holder payouts.
- Teams would behave differently under these rules.

## Running it

```
cd research
python fetch_prices.py   # about 25 minutes, within the free rate limit
python compare.py
python price_check.py      # the current price check
python creator_fees.py     # team income compared with pump.fun
python attacks.py          # attack costs, needs no data
```

Price data comes from GeckoTerminal and is not included. Its free history only goes back about six
months, so these coins will eventually become unavailable.

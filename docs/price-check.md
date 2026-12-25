# Price check

The price check decides whether locked fees go to the team or to holders, so it is the part most worth
attacking. This is the design, what it stops, and what it doesn't.

## The rule

> **A day is good if the coin spent at least 12 hours of it at or above the line.**
> The line is half the price at which the fees were earned.

- **No strikes yet:** one good day pays the team.
- **After any strike:** it takes three good days in a row.
- **Five strikes:** the fees go to holders.

Fees always settle: the daily half by day 13 and the held half by day 19. If the price stays below the
line, holders are paid on the fifth check.

## How it works on-chain

1. **Time in each price band.** The pool program keeps a table of price bands. On every trade, before the
   price changes, it adds the seconds since the last trade to the band of the price that was standing.
2. **Every fee remembers its own price.** The team's part of each fee is stored under the band it was
   traded at. There is no daily average.
3. **End of day.** The program finds the band where half the day was spent at or above it. That one number
   is stored as the day's price.
4. **Settling.** Anyone can trigger it. The result depends only on stored numbers, so it doesn't matter who
   calls it or when.

| Detail | Choice |
|---|---|
| Bands | 8 per doubling, each about 9% wide |
| Rounding | In the team's favour: never stricter than 50%, at most as loose as about 46% |
| No trades | The last price keeps counting, because the pool still offers it |
| Day length | Fixed 24-hour windows counted from when trading starts |
| Price unit | SOL, read from the coin's own pool. No outside price feed |

## On Meteora: one reading a minute

Coins start on Meteora, which can't run our code on every trade. So anyone can send a transaction that records the
pool's price. Stay Put runs a recorder, and teams and holders can run their own.

| Rule | Why |
|---|---|
| Between two readings, only the **lower** price counts | A spike is worthless if anyone records a normal price before the next one |
| One gap adds at most **120 seconds** | Nobody can fill hours with one fake reading |
| Time nobody recorded counts as **not good** | A team can't avoid strikes by stopping its recorder during a crash |
| Fees are marked at the **highest** price read since they were last collected | Nobody can get a low mark by waiting for a crash or pushing the price down |
| A day with no readings at all is a bad day | Five of them send the fees to holders, so money can't get stuck |
| Anyone can close a finished day 10 minutes after it ends | It works even if the pool can't be read any more |
| Fees nobody settles for about 2.8 years go to holders | The program keeps 1,024 days of history |

Day 1 starts when trading opens. Each day ends as one number, the highest price band where the coin spent at least 12
hours at or above it. That number answers the question for every fee at once.

**What it costs honest teams.** Someone has to record for more than 12 hours a day. If every recorder stopped for half a
day, that day would be a strike, but it takes five to lose fees.

## Attacks

| Attack | Why it fails, or what is left |
|---|---|
| **Flash loan or same-block spike** | It lasts zero seconds, so it counts for nothing |
| **Pump just before the check** | There is no snapshot moment. Only time spent above the line counts |
| **Many short spikes** | Each adds only its own seconds. How high they go is irrelevant |
| **Wash trading to lower the average price** | There is no average. Each fee is judged on its own price |
| **Wash trading to earn fees** | Costs 1.50% and returns at most 1.00% |
| **Pushing the price down to steal the team's fees** | Takes more than 12 hours a day below the line, on five checks, while anyone can buy the cheap tokens. The attacker only gets a holder's share |
| **Trading at a fake price in another pool** | Only the coin's own pool counts, and its liquidity is locked |
| **Moving liquidity to make the price easy to push** | Our liquidity is locked. On Meteora, outsiders can still add and remove their own |
| **Sending tokens straight to the pool** | The price uses the program's own records, not token balances |
| **Calling the check late, early or not at all** | The result is the same, and anyone can call it |
| **Changing the clock** | Solana's clock is set by validators as a group. A few seconds don't matter over 12 hours, and the program ignores time that goes backwards |
| **Minting, freezing or taxing the token** | Fixed supply, no freeze authority and no transfer fees |
| **Holding the price up for days** | **Still possible. See below** |

## What this doesn't stop

**Holding the price up for days.** After a crash, a team could buy the price back above the line and keep it
there. It works if few people sell into it.

Example: a coin that opened with $50,000 in the pool peaked at 4 times its opening price, with $7,000 of held fees:

| Price now, against the mark | Money needed | Cost if nobody sells | Stops paying when about |
|---|---|---|---|
| 25% | $21,000 | $620 | 5.6% of supply is sold into it |
| 10% | $40,000 | $1,170 | 3.5% of supply is sold into it |

This is why a strike means three good days in a row. The team has to offer everyone a better exit price for
most of three days. The site should alert holders whenever a crashed coin climbs back to its line. The
defence depends on holders reacting, so it is a deterrent, not a guarantee.

**A slow exit.** A team that sells gradually, keeping the price just above half, is paid as normal.

**Dumping for part of the day.** A coin can trade below the line for up to 12 hours and still have a good day.

## A problem this fixed

The earlier rule compared the price with that day's average. After a fall to between 25% and 50%, a team
could trade with itself at the low price, drag the average down, and release fees earned before the crash.
On $100,000 of real volume and a fall to 40%, about $50,000 of wash trading would return about $750 in profit at
today's fee.

## A built-in floor

All opening SOL is locked in the pool beside an equal number of tokens. Even if every token handed out is
sold back, the price can't go below **25% of the opening price**. Falls bigger than that can only come from
a price that first rose above the opening. This is a floor on the pool's quoted price, not a promise that
every holder can sell at it.

## Team bag releases

The bag uses the same 12-hour test with a different line: half the highest daily price of the last 30 days†.
A crash pauses releases for up to 30 days, or until the price recovers.

† Starting point, not tested.

## Effect on real coins

Share of locked fees paid to the team, on the same coins as the [backtest](backtest.md):

| Rule | Held up (61) | Survived but crashed (12) | Random (54) |
|---|---|---|---|
| Earlier rule | 86% | 45% | 4% |
| **This design** | **82%** | **42%** | **5%** |

It costs good teams about 4 points. The backtest has hourly prices only, and nobody in that history was
trying to cheat this rule, so it can't show how well the protections work. That comes from the proofs
and [`research/attacks.py`](../research/attacks.py).

## Still to do

- Simulate real holders reacting to a propped-up price.
- Outside audit, with this check as the main focus.

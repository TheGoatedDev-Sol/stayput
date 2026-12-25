# How it works

Numbers marked † are starting points, not tested values.

## 1. Opening

This is a token launch, not a raise. People spend SOL to get the token, and the team never receives
that SOL.

- For 48 hours, anyone can buy in, and everyone gets the same price, including the team.
- There is no limit on how many people can join or how much SOL comes in overall.
- The coin always launches when the window closes. Less SOL just means a lower starting market cap.
- Half the supply is split between buyers: `your SOL / total SOL × tokens in the opening`, rounded down.
  The other half goes into the trading pool.
- The final price is only known when the window closes. Buying early or late makes no difference to the price.
- SOL can be added during the window but not withdrawn. This stops someone faking demand with many
  wallets and pulling out at the end. Buyers must be told before they buy.

### Wallet cap

Each wallet can put in up to **2 SOL†, or enough for 2% of supply, whichever is more.** The cap rises as more
people join, so anyone can top back up to 2%.

| Total SOL in so far | Most one wallet can have in | Share of supply |
|---|---|---|
| 20 SOL | 2 SOL | 5% |
| 50 SOL | 2 SOL | 2% |
| 100 SOL | 4 SOL | 2% |
| 200 SOL | 8 SOL | 2% |
| 1,000 SOL | 40 SOL | 2% |

- The cap is checked once, when someone buys. The total only goes up, so a buy inside the cap can never
  end up over it, and nothing has to be sent back.
- Under 50 SOL, a wallet can hold more than 2%. The coin page shows how supply is spread.
- Wallets that look linked are shown as a public warning. They are not blocked, because detection makes
  mistakes.
- The team's public wallet is separate. It can have in up to 40% of the total so far, which is 20% of
  supply, so it can only buy once others have.

### Live share

While the window is open, the coin page shows each buyer:

- what they put in, and their share of supply right now
- the total SOL in and the starting market cap it implies
- how much more they can add
- the time left

These are estimates until the window closes. The page should also explain that a falling share isn't a loss:
2 SOL is 2% of a coin starting at 100 SOL, or 1% of one starting at 200 SOL. Either way it is worth 2 SOL at
the opening price.

### Optional minimum

A team can choose to set a minimum, shown before the window opens. Only then can a launch be called off, and
every buyer gets their full SOL back.

### Where the SOL goes

All of it goes into the trading pool, next to as many tokens as were handed out, and is locked there
permanently. Trading starts at the same price everyone paid. The team earns from trading fees and
from its own bag, never from the opening.

This is what makes the single price fair. If the team received the SOL, it could buy its own coin
through hidden wallets and get the money straight back.

**Example:** half the supply is handed out for $50,000, and a team secretly spends $20,000 of that.
Dumping its whole bag right at launch returns about $14,300, a loss of about $5,700.

## 2. Team bag

- Buying is optional. The team can buy any amount from 0% to 20% of supply in the opening.
- There is no free allocation, and buying more or less doesn't change the team's fee share.
- The amount is shown on the coin page, including when it is 0%.
- Everything the team buys is locked. The team sets two terms before the opening, and buyers can see them:

| Term | Team chooses | Minimum |
|---|---|---|
| Lock length | Any number of days | 30 days |
| Release period after the lock | Any number of good days | 50 good days (at most 2% of the bag a day)† |

- A good day is one where the coin spends at least 12 hours at or above half its highest daily price of the
  last 30 days†. A bad day pauses the release.
- Terms can't be shortened once the opening starts.
- The team never loses the tokens it paid for. Only fees can be forfeited.

On the shortest terms, a team is fully unlocked on day 80 at the earliest.

## 3. Trading fee

Every trade pays 1.25%, split as shown in the [README](../README.md). Rounding remainders stay in the
team's part, so no money goes missing.

## 4. Fee release

Each day's team fees form two equal buckets:

| Bucket | First check |
|---|---|
| Daily half | 24 hours later |
| Held half | 7 days later |

Every fee remembers the price it was earned at, called its **mark**. A day is good if the coin spent at
least 12 hours of it at or above half the mark.

- **Good day, no strikes:** the fees are paid to the team.
- **Bad day:** one strike, and they are checked again the next day.
- **Good day after a strike:** they are paid once there are three good days in a row.
- **Five strikes:** the fees are paid to holders.

Once paid, the result is final. The daily half always settles by day 13 and the held half by day 19.
[Price check](price-check.md) covers how this runs on-chain and how it resists manipulation.

**Why not compare with the day before?** After a 90% dump, one slightly green day would release
everything. In the backtest that rule paid teams 76% of the locked fees on coins that had crashed.

## 5. Check-ins

The team's public wallet signs a short update every week, shown on the coin page. Missing two in a row sends all unpaid fees to holders.
Posting never releases money by itself, so junk updates gain nothing.

## 6. Holder payouts

Forfeited fees are split among wallets that still hold when the payout triggers.

- Weight = tokens held × time held.
- Sold everything: no payout. Sold part: only what was kept counts.
- The liquidity pool and known team or linked wallets are excluded.
- Splitting tokens across wallets never pays more.

## Fixed at launch

The cutoff, strikes and hold length can change for future launches. They can never change for a coin
that is already live.

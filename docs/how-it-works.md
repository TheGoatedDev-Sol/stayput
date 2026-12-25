# How it works

Numbers marked † are starting points, not tested values.

## 1. Launch sale

- Runs for 48 hours. Everyone pays the same final price, including the team.
- Tokens are split by SOL contributed: `your SOL / total SOL × tokens for sale`, rounded down.
- The final price is only known when the sale closes. Buying early or late gives the same price.
- There is a cap per wallet, and wallets that look linked are shown publicly.
- If the sale misses its minimum, every buyer gets their full contribution back.

## 2. Team bag

- Buying is optional. The team can buy any amount from 0% to 20% of supply in the sale.
- There is no free allocation, and buying more or less doesn't change the team's fee share.
- The amount is shown on the coin page, including when it is 0%.
- Everything the team buys is locked. The team sets two terms before the sale, and buyers can see them:

| Term | Team chooses | Minimum |
|---|---|---|
| Lock length | Any number of days | 30 days |
| Release period after the lock | Any number of good days | 50 good days (at most 2% of the bag a day)† |

- A good day is one where the coin passes the price check. A bad day pauses the release.
- Terms can't be shortened once the sale opens.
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

Both remember a **mark**: the volume-weighted average price, in SOL, on the day the fees were earned.

At each check, the past day's average price is compared with the mark:

- **At least 50% of the mark:** the bucket is paid to the team.
- **Below 50%:** one strike, and it is checked again the next day.
- **Five strikes:** the bucket is paid to holders.

Once a bucket is paid, the result is final. The held half always settles by day 11.

**Why not compare with the day before?** After a 90% dump, one slightly green day would release
everything. In the backtest that rule paid teams 76% of the locked fees on coins that had crashed.

## 5. Check-ins

The team posts a signed update every week. Missing two in a row sends all unpaid fees to holders.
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

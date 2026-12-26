# How it works

Numbers marked † are starting points, not tested values.

## 1. Opening

This is a token launch, not a raise. People spend SOL to get the token, and the team never receives
that SOL.

- For 48 hours, anyone can buy in, and everyone gets the same price, including the team.
- There is no limit on how many people can join or how much SOL comes in overall.
- The coin and its pool are created together once the window closes. Trading opens 10 minutes later, so buyers can
  have their coins before anyone can trade in the pool.
- Low interest never stops a launch. Less SOL just means a lower starting market cap. The only ways a coin doesn't
  launch are the optional minimum and the emergency refund below.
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
- Using several wallets is allowed and can't be prevented. What matters is that buyers can see it. See
  [Linked wallets](#linked-wallets).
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

### Linked wallets

Linked wallets are shown, never blocked. Detection makes mistakes, and plenty of people use more than one wallet.

| When | What buyers see |
|---|---|
| During the window | Every buy and wallet, plus a simple check for wallets funded by the same source |
| After launch | A holder map from an existing service such as Bubblemaps or InsightX |

Both services look coins up by token address, so they fit once tokens are in wallets. During the window
buyers don't hold the token yet, so Stay Put needs its own basic check from the public list of buys.

### Optional minimum

A team can choose to set a minimum, shown before the window opens. If it isn't reached, the launch is called off and
every buyer gets their full SOL back. Without one, low interest never stops a launch.

### Emergency refund

Anyone can trigger a launch as soon as the window closes, so this should almost never be needed. It covers the case
where the pool can't be created at all, for example if Meteora changes or blocks pool creation.

- If the coin hasn't launched **3 days after its window closes**, launching stops for good and refunds open.
- Every buyer, the team included, gets back exactly the SOL they put in. Network fees and the small storage deposit for
  the purchase record aren't covered.
- Anyone can trigger a refund, but the SOL only goes to the wallet that paid it.
- A coin that has launched can never be refunded this way.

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
| Release period after the lock | Any number of good days | 140 good days (at most 5% of the bag a week)† |

- A good day is one where the coin spends at least 12 hours at or above half its highest daily price of the
  last 30 days†. The bag unlocks in equal parts, one for each good day. A bad day unlocks nothing.
- If the team hasn't posted a [check-in](#5-check-ins) for more than 4 days, nothing unlocks until it does.
- Days that unlock nothing aren't lost. They push the end of the release back.
- Terms can't be shortened once the opening starts.
- The team never loses the tokens it paid for. Only fees can be forfeited.

On the shortest terms, a team is fully unlocked on day 170 at the earliest.

**Example:** a team with the biggest bag, 20% of supply, can unlock at most 1% of supply a week. Selling all of that at once,
starting from the opening price with no other trades, moves the price down about 4%.

**Why no milestones that unlock faster?** A team can fake price and volume. Someone would have to judge goals like "the app
shipped", and everyone would have to trust them.

## 3. Trading fee

Coins trade in a permanently locked [Meteora pool](pool.md). Every trade in that pool pays 1.50%, split as shown
in the [README](../README.md). Meteora's cut comes off first. Rounding remainders stay in the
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
- **Team silent for 7 days:** fees still being checked go to holders. See [Check-ins](#5-check-ins).

Once paid, the result is final. The daily half always settles by day 13 and the held half by day 19.
[Price check](price-check.md) covers how this runs on-chain and how it resists manipulation.

**Why not compare with the day before?** After a 90% dump, one slightly green day would release
everything. In the backtest that rule paid teams 76% of the locked fees on coins that had crashed.

## 5. Check-ins

The team posts short updates to show it is still there. A timer starts when trading opens, and every post resets it.

| Time since the last post | What happens |
|---|---|
| Up to 4 days† | Everything is normal |
| Over 4 days† | The team's bag stops unlocking until it posts |
| 7 days† | All undecided fees go to holders, and so do new fees until the team posts again |

**What counts as a post**

- A written update of up to 500 characters, signed by the team's public wallet and saved on Solana. Emoji and
  non-Latin letters can use up more than one.
- Only the latest post matters. Posting five times today is worth the same as posting once.
- The program doesn't judge the text. Posting never releases money or coins by itself, because the price still has to
  hold up.

**After 4 days**

- If the team is late at any point in a day, that whole day unlocks nothing. Posting later doesn't bring the day back.
- Fees aren't affected yet.

**After 7 days**

- Fees that had already passed the price check stay the team's, even if nobody has paid them out yet. What counts is
  when the checked day ended, not when someone asked the program to look.
- Everything else goes to holders, including fees still sitting in the pool.
- A late post can't save those fees. They go to holders first, then the timer resets.

**Coming back.** A team can return at any time by posting. New fees and unlocks work as normal from then on. A team that is
finished with a coin can simply stop posting, and holders get the fees.

**Backup wallet.** Before the opening, a team can name a second wallet that is only able to post. It can't touch money or
coins, and it can't be changed later. The team can keep its main wallet somewhere safe, and losing one wallet doesn't
stop the posts.

A post shows that someone is there. It doesn't show that they are working on anything.

## 6. Holder payouts

Forfeited fees are split among the coins in the [holder vault](holder-vault.md).

- Share = coins × time in the vault, out of everyone's.
- Opening buyers start in the vault. Anyone else can put coins in, which can start earning after 21 days†.
- Everyone can take their coins out at any time.
- Coins taken out stop earning, but SOL already earned stays claimable.
- The team's locked bag, its public wallet and the liquidity pool are excluded. Hidden wallets can't be.
- Splitting coins across wallets never pays more.

## Rules never change

Once a window opens, that coin's rules are final. No one can change them, including Stay Put.

- Each version of the program is published with its upgrade authority removed, which on Solana is permanent.
- Improvements go into a new version at a new address. Only coins created after that use it.
- Each coin page shows which version the coin runs on, so anyone can check that it is locked.

The cost is that a bug can't be fixed for coins already on that version. [Keeping the money safe](verification.md)
covers how that risk is handled. If coins trade in another company's pool, that pool's rules are outside this
promise. See [Trading pool](pool.md).

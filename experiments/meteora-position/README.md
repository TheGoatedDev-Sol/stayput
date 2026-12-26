# Meteora tests

All four tests run Meteora's real program in [LiteSVM](https://www.litesvm.com/), a local Solana engine. No real money.

## 1. Can our program own a Meteora position?

**Yes.** Meteora's docs don't say whether a program can hold a locked pool position and collect its fees, and the
whole fee design depends on it. [`test.mjs`](test.mjs) uses a coin with half its supply and 50 SOL in the pool.

| Check | Result |
|---|---|
| Create a pool with our program as the position owner | Works |
| Lock all the liquidity permanently | Works |
| Collect fees into our program's account, whoever triggers it | Works |
| Share of a 1.50% fee we receive | 80%, all in SOL |
| A stranger collects the fees, directly or through our program | Rejected |
| Our own program tries to take the locked liquidity out | Rejected. The same call worked before locking |
| Collect earned fees after Meteora switches the pool off | Works |

## 2. Does a whole launch work?

**Yes.** [`launch.mjs`](launch.mjs) runs a 48-hour window with 43 buyers and 142 SOL. Then one transaction creates the
coin, creates the pool, puts all the SOL in it and locks it. Anyone can send that transaction.

| Check | Result |
|---|---|
| Wallet cap and team cap during the window, including topping up | Enforced |
| Buying after the window closes, or launching before it does | Rejected |
| All the SOL and half the coins end up in the pool, locked, at the price everyone paid | Yes |
| Every buyer gets exactly their share, once, in the [holder vault](../../docs/holder-vault.md) | Yes |
| The team's coins go to a locked address | Yes |
| Trading works and our program collects its 1.20% | Yes |
| Launches of 0.01 SOL, 1 SOL and 20,000 SOL | Work |
| Trading opens exactly 10 minutes after launch, and coins can be handed out before that | Yes |

Attempts to block or cheat a launch:

| Attempt | Result |
|---|---|
| Whoever triggers the launch sets a price 1% too high or too low | Rejected |
| A stranger sends SOL to the launch's addresses beforehand | Launch still works |
| Launch twice, or collect coins twice | Rejected |
| Redirect the fees | Rejected |
| Create the coin's pool first, to block the launch | Not possible in this design. See below |

**Why the coin must not exist before launch.** Meteora allows one pool of this type per pair. Creating it takes at least
one unit of the coin, and in the test a stranger with a single unit could take the spot. So the coin is created in the
same transaction as its pool, and nobody can hold any before then.

**The emergency refund.** The test replaces Meteora's program with a broken one, so the launch fails:

| Check | Result |
|---|---|
| The failed launch leaves all the SOL in place | Yes |
| Refunds one second before the 3 days are up | Rejected |
| Everyone gets back exactly the SOL they bought with, in any order | Yes |
| Taking someone else's refund, or a second one | Rejected |
| Launching once refunds are open | Rejected |
| Meteora recovers in time and the coin launches in the last second | Works |
| Refunding a coin that launched | Rejected |

## 3. Does the price check work on a real pool?

**Yes, as long as someone honest is recording.** [`pricecheck.mjs`](pricecheck.mjs) runs 60 SOL coins for up to two weeks,
with a reading every two minutes. The logic is in [`crates/price-check`](../../crates/price-check/README.md).

| Coin | Result |
|---|---|
| Holds its price | The team gets half the fees after day 1 and the rest after day 7 |
| Falls to 40% and stays there | Holders get the first half of the fees on the fifth bad day, and the rest about six days later |
| Falls, then recovers | The team is paid after three good days in a row |
| Price faked for 13 hours, with an honest recorder running | The day still counts as bad. It cost the cheater 201 SOL |
| Price faked for 13 hours, with nobody else recording | **It works.** It cost 100 SOL in trading fees, and better timing would halve that |
| Price spiked so an honest team's fees get a mark it can't meet | The mark doesn't move and the team is paid, even if the spike covers the only reading in a slot |
| Team dips its price to give its own fees a low mark, or collects right after a fast start | Refused, or the mark stays high. After a crash, holders get the fees |

| Attempt | Result |
|---|---|
| Another coin's pool, price record or fee record, or a copy of the pool | Rejected |
| Fees or payments sent to a stranger | Rejected |
| Settling early, twice, or against another coin | Rejected |
| An empty position planted to lower the mark | Rejected |
| SOL sent in to look like fees | Ignored |
| Meteora changes its pool layout | The price is refused, not guessed. Fees can still be collected |
| Meteora stops working | Fees already collected are settled. With no readings they go to holders |

**How we checked the checks.** We planted 38 bugs in the logic and 21 security holes in the program, one at a time, and the
tests caught them all. A separate review by an AI model broke two earlier versions of the rule: one quick spike could cost
an honest team its fees, and one dip could protect a dishonest team's. Both attacks are now tests, and its
third pass found no more bugs in the code. This isn't a substitute for an outside audit.

## 4. Do holders get paid, and can anyone cheat the vault?

**Holders get paid, and no attack we tried worked.** [`holders.mjs`](holders.mjs) follows real fees from trading, through a
crash and the price check, to holders' wallets. A separate, simpler ledger works out what each person should get. The logic
is in [`crates/holder-vault`](../../crates/holder-vault/README.md).

| Holder | Result |
|---|---|
| Kept everything | Paid by coins × time, within 2 lamports of the ledger |
| Sold half | Keeps earning on the other half |
| Sold everything before the payout, or bought in after the crash | Nothing |
| Put coins in later | Nothing for 21 days, then their full time counts |
| 700 random moves by 20 wallets | Every deposit's total is within 20 lamports of the ledger, and everyone can leave with all their coins |

| Attempt | Result |
|---|---|
| Take someone else's coins, or more than your own | Rejected |
| Forged deposits, or another coin's deposit, vault or price check | Rejected |
| Deposit someone else's coins, or join as the team | Rejected |
| Redirect a payment, claim twice, or get opening coins twice | Rejected, or pays nothing more |
| Send coins or SOL straight to the vault's accounts | Ignored |
| Put coins in a second before fees are shared | Earns nothing |
| Claim for someone else over and over | Costs them nothing |
| Be the last one left, with under 1% of the supply | Fees keep waiting |
| Set up someone's deposit so its storage can't be refunded, to block their last payout | Rejected, and a failed refund no longer blocks a payout |
| **Break Meteora, the price check and the clock at once** | **Everyone still gets every coin out, and the SOL already shared** |

We planted 30 security holes in the vault part of the program, one at a time, and the tests caught them all. The first
round missed one, a deposit sent to a friend's account instead of the vault. The program already blocked it, but no test
checked, so we added one.

A separate security review by an AI model found one real bug: for about 0.002 SOL, a stranger could make a holder's last
payout fail forever. No coins were at risk and nothing could be stolen. It is fixed and is now a test. This isn't a
substitute for an outside audit.

## What these don't show

- **Not covered:** refunds when a team's minimum isn't met, releasing team coins, and weekly check-ins.
- A launch with no buyers can't create a pool.
- Meteora can upgrade its program, so these have to be rerun against the live version.
- LiteSVM is not mainnet, and its settings can differ slightly.
- `program/` and `launch-program/` are tests, not drafts of the real program. They have had no outside audit.

## Running it

Needs Linux, macOS or WSL, plus Node and the Solana tools.

```
mkdir -p local
solana program dump -u mainnet-beta cpamdpZCGKUy5JxQXB4dcpGPiikHawvSWAd6mEn1sGG local/cp_amm.so
cargo build-sbf --manifest-path program/Cargo.toml --sbf-out-dir local
cargo build-sbf --manifest-path launch-program/Cargo.toml --sbf-out-dir local
npm ci --ignore-scripts
npm test
```

Last run on 26 December 2026. SHA-256 of the Meteora program file used:
`d4fc8fcaab6d71d1515be7350324d5b767ccc3a68d16fd272809503b79e3c72f`. The file isn't included here.

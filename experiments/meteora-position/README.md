# Meteora tests

Both tests run Meteora's real program in [LiteSVM](https://www.litesvm.com/), a local Solana engine. No real money.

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
| Every buyer gets exactly their share, once, in their own wallet | Yes |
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
| Redirect a buyer's coins, or the fees | Rejected |
| Create the coin's pool first, to block the launch | Not possible in this design. See below |

**Why the coin must not exist before launch.** Meteora allows one pool of this type per pair. Creating it takes at least
one unit of the coin, and in the test a stranger with a single unit could take the spot. So the coin is created in the
same transaction as its pool, and nobody can hold any before then.

**The emergency refund.** The test replaces Meteora's program with a broken one, so the launch fails:

| Check | Result |
|---|---|
| The failed launch leaves all the SOL in place | Yes |
| Refunds one second before the 3 days are up | Rejected |
| Everyone gets back exactly what they put in, in any order | Yes |
| Taking someone else's refund, or a second one | Rejected |
| Launching once refunds are open | Rejected |
| Meteora recovers in time and the coin launches in the last second | Works |
| Refunding a coin that launched | Rejected |

## What these don't show

- **Not covered:** refunds when a team's minimum isn't met, the price check, releasing team coins and paying holders.
- A launch with no buyers can't create a pool.
- Meteora can upgrade its program, so these have to be rerun against the live version.
- LiteSVM is not mainnet, and its settings can differ slightly.
- `program/` and `launch-program/` are tests, not drafts of the real program. They have had no security review.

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

Last run on 24 December 2026. SHA-256 of the Meteora program file used:
`d4fc8fcaab6d71d1515be7350324d5b767ccc3a68d16fd272809503b79e3c72f`. The file isn't included here.

# Can our program own a Meteora position?

**Yes.** Meteora's docs don't say whether a program can hold a locked pool position and collect its fees, and the
whole fee design depends on it. This test runs Meteora's real program in [LiteSVM](https://www.litesvm.com/), a
local Solana engine, with a coin that has half its supply and 50 SOL in the pool.

| Check | Result |
|---|---|
| Create a pool with our program as the position owner | Works |
| Lock all the liquidity permanently | Works |
| Collect fees into our program's account, whoever triggers it | Works |
| Share of a 1.50% fee we receive | 80%, all in SOL |
| A stranger collects the fees, directly or through our program | Rejected |
| Our own program tries to take the locked liquidity out | Rejected. The same call worked before locking |
| Collect earned fees after Meteora switches the pool off | Works |

## What it doesn't show

- An ordinary wallet created the pool here. In a real launch our program should do it.
- Meteora can upgrade its program, so this has to be rerun against the live version.
- LiteSVM is not mainnet, and its settings can differ slightly.
- `program/` is a test, not a draft of the real program. It has had no security review.

## Running it

Needs Linux, macOS or WSL, plus Node and the Solana tools.

```
mkdir -p local
solana program dump -u mainnet-beta cpamdpZCGKUy5JxQXB4dcpGPiikHawvSWAd6mEn1sGG local/cp_amm.so
cargo build-sbf --manifest-path program/Cargo.toml --sbf-out-dir local
npm ci --ignore-scripts
npm test
```

Last run on 24 December 2026. SHA-256 of the Meteora program file used:
`d4fc8fcaab6d71d1515be7350324d5b767ccc3a68d16fd272809503b79e3c72f`. The file isn't included here.

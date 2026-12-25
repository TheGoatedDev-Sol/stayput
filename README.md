# Stay Put

**Devs stay put, or you get paid.**

Stay Put is a design for a Solana token launchpad where a team's fees are locked and only released
while the coin holds up. If the coin collapses or the team goes silent, the locked fees go to holders.

> **Status: design stage.** There is no Solana program, website or audit yet. This repo holds the
> rules, machine-checked proofs of the money math, and a test against real pump.fun coins.

## How it works

1. **One price for everyone.** Each coin opens with a timed sale. No sniping, no cheaper early price.
   If it misses its minimum, everyone is refunded.
2. **The team's bag is public and locked.** The team buys in the same sale at the same price, up to
   20% of supply. Nothing unlocks for 14 days, then 2% of the bag per good day.
3. **Fees are held back.** Half of the team's fees are checked after 24 hours, half after 7 days.
   They are released if the price is still at least 50% of what it was when the fees were earned.
4. **Five chances.** A failed check rolls over to the next day. Five failures in a row and those fees
   go to holders.
5. **Silence counts as leaving.** Miss two weekly check-ins in a row and all unpaid fees go to holders.

## Where the 1.25% trading fee goes

| Share of volume | Goes to |
|---|---|
| 0.80% | Team and holders (see below) |
| 0.20% | Permanent liquidity |
| 0.25% | Platform |

The team's part of the 0.80% depends on how much supply it publicly locks. Holders get the rest.

| Publicly locked | Team | Holders |
|---|---|---|
| Under 5% | 0.20% | 0.60% |
| 5% to under 10% | 0.50% | 0.30% |
| 10% or more | 0.80% | 0% (plus any fees the team forfeits) |

## What it doesn't do

It makes rugging pay less. It does not make it impossible. A team with a large enough hidden bag can
still profit from dumping, and payouts soften a loss rather than cover it. See [Risks](docs/risks.md).

## In this repo

| | |
|---|---|
| [How it works](docs/how-it-works.md) | The full rules, step by step |
| [Economics](docs/economics.md) | Who earns what, with worked numbers |
| [Risks](docs/risks.md) | Known attacks and gaps |
| [Backtest](docs/backtest.md) | The rules replayed on 127 real coins |
| [Open decisions](docs/open-decisions.md) | What still has to be settled before building |
| [Proofs](proofs/README.md) | Lean 4 proofs of the accounting |
| `research/` | Scripts and coin lists behind the backtest |

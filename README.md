# Stay Put

**Devs stay put, or you get paid.**

Stay Put is a design for a Solana token launchpad where a team's fees are locked and only released
while the coin holds up. If the coin collapses or the team goes silent, the locked fees go to holders.

> **Status: design stage.** There is no Solana program, website or audit yet. This repo holds the
> rules, machine-checked proofs of the money math, and a test against real pump.fun coins.

## How it works

1. **One price for everyone.** Each coin starts with a 48-hour window where everyone gets the same price.
   No sniping, no cheaper early price. Then it launches, whether a lot of people joined or only a few.
   All the SOL people spend goes into the trading pool and stays there. The team never receives it.
2. **The team can buy, but it's public and locked.** Teams can buy anywhere from 0% to 20% of supply,
   in the same opening at the same price. They choose the lock length, at least 30 days. After that it
   releases slowly, at most 5% of the bag a week, and only while the price holds up and the team keeps
   posting updates.
3. **Fees are held back.** Half of the team's fees are checked after 24 hours, half after 7 days.
   They are paid if the coin spent at least 12 hours of the day at or above half the price at which
   those fees were earned.
4. **Second chances.** A failed check rolls over. After a failure it takes three good days in a row to be
   paid. Five failures and those fees go to holders.
5. **Silence counts as leaving.** After 4 days without an update the team's bag stops unlocking. After 7 days, all
   fees still being checked go to holders, and so do new ones until the team posts again.
6. **The rules never change.** Once a coin's window opens, nobody can change its rules, including us.
   Improvements only apply to future launches.

## Where the 1.50% trading fee goes

| Share of volume | Goes to |
|---|---|
| 1.00% | Team, or holders if the team forfeits it |
| 0.20% | Platform |
| 0.30% | Meteora, whose pool the coin trades in |

Every team gets the same share, whether it buys supply or not.

## What it doesn't do

It makes rugging pay less. It does not make it impossible. A team with a large enough hidden bag can
still profit from dumping, and payouts soften a loss rather than cover it. See [Risks](docs/risks.md).

## In this repo

| | |
|---|---|
| [How it works](docs/how-it-works.md) | The full rules, step by step |
| [Price check](docs/price-check.md) | How the daily check runs and how it resists manipulation |
| [Holder vault](docs/holder-vault.md) | How holders earn the fees a team loses |
| [Trading pool](docs/pool.md) | Meteora or our own pool, and what each allows |
| [Keeping the money safe](docs/verification.md) | What gets locked, proven, tested and audited |
| [Economics](docs/economics.md) | Who earns what, with worked numbers |
| [Risks](docs/risks.md) | Known attacks and gaps |
| [Backtest](docs/backtest.md) | The rules replayed on 127 real coins |
| [Open decisions](docs/open-decisions.md) | What still has to be settled before building |
| [Proofs](proofs/README.md) | Lean 4 proofs of the accounting |
| [Meteora test](experiments/meteora-position/README.md) | A whole launch run locally against Meteora's real program |
| `research/` | Scripts and coin lists behind the backtest |

## Contributing

Ideas, attacks and pull requests are welcome. See [Contributing](CONTRIBUTING.md).

## License

[MIT](LICENSE)

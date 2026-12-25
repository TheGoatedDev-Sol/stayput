# Proofs

Lean 4 proofs that Stay Put's accounting does what the rules say. Whole lamports, rounding included.
No Mathlib.

```
cd proofs
lake build
```

| Rule | File | Main theorems |
|---|---|---|
| Every lamport of the 1.25% fee is accounted for | `Fees.lean` | `fee_conserved` |
| The daily half alone is at least a 0.30% creator fee | `Fees.lean` | `daily_half_beats_30bps` |
| The vault always balances, and money can't get stuck | `Vault.lean` | `vault_solvent`, `always_settles` |
| A crash that lasts through the checks pays holders | `Vault.lean` | `lasting_crash_pays_holders` |
| A coin that recovers in time pays the team | `Vault.lean` | `recovery_pays_team` |
| The daily half settles by day 5 and the held half by day 11 | `Vault.lean` | `daily_half_settles_by_day_5`, `held_half_settles_by_day_11` |
| Payouts can't exceed the pot; rounding dust is at most 1 lamport per holder | `ProRata.lean` | `never_overpays`, `dust_at_most_one_each` |
| Splitting a bag across wallets never pays more | `ProRata.lean` | `splitting_wallets_never_helps` |
| The one-price opening can't oversell; a failed opening refunds in full | `ProRata.lean` | `sale_never_oversells`, `failed_sale_refunds_in_full` |
| Dumping a bag right at launch always loses money | `Opening.lean` | `dump_at_launch_loses` |
| If the team received the opening SOL, its own bag would be free | `Opening.lean` | `paying_team_makes_its_bag_free` |
| Team bag: whatever terms a team picks, nothing unlocks in the first 30 days | `TeamLock.lean` | `always_locked_30_days`, `locked_until_chosen_day` |
| Release is slow (at most 2% of the bag per good day), pauses on bad days, and does finish | `TeamLock.lean` | `release_is_slow`, `bad_day_pauses`, `fully_unlocks` |

## What this does not prove

`Limits.lean` proves some of the gaps on purpose:

- A big enough hidden bag can still make a dump profitable (`no_lock_stops_every_dump`).
- A price spike on the fifth check pays the team in full (`late_spike_pays_team`).

Also outside the proofs: whether the price feed is honest, whether wallets are linked, whether
anyone uses the launchpad, and whether a future Solana program matches this model.
The percentages are design choices, not proven to be the best ones.

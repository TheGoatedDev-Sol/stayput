# Proofs

Lean 4 proofs that Stay Put's accounting does what the rules say. Whole lamports, rounding included.
No Mathlib.

```
cd proofs
lake build
```

| Rule | File | Main theorems |
|---|---|---|
| Every lamport of the 1.50% fee is accounted for | `Fees.lean` | `fee_conserved` |
| Everything received after Meteora's cut is accounted for, however Meteora rounds | `Fees.lean` | `received_conserved` |
| The team always gets at least five sixths of what is received | `Fees.lean` | `team_gets_at_least_five_sixths` |
| The vault always balances, and money can't get stuck | `Vault.lean` | `vault_solvent`, `always_settles` |
| A crash that lasts through the checks pays holders | `Vault.lean` | `lasting_crash_pays_holders` |
| A healthy coin pays the team at its first check; after strikes, three good days in a row do | `Vault.lean` | `healthy_coin_pays_first_check`, `three_good_days_pay_team` |
| The daily half settles by day 13 and the held half by day 19 | `Vault.lean` | `daily_half_settles_by_day_13`, `held_half_settles_by_day_19` |
| Faking less than half a day can't pass a crashed coin, at any price | `PriceCheck.lean` | `short_spike_cannot_pass` |
| Pushing a healthy coin down for half a day or less can't fail it | `PriceCheck.lean` | `short_dip_cannot_fail` |
| Wash trades can't release fees earned before a crash | `PriceCheck.lean` | `wash_cannot_release_old_fees` |
| The price can't fall below 25% of the opening price | `Opening.lean` | `price_floor_is_a_quarter` |
| Payouts can't exceed the pot; rounding dust is at most 1 lamport per holder | `ProRata.lean` | `never_overpays`, `dust_at_most_one_each` |
| Splitting a bag across wallets never pays more | `ProRata.lean` | `splitting_wallets_never_helps` |
| The one-price opening can't oversell; if a team sets a minimum and misses it, refunds are in full | `ProRata.lean` | `sale_never_oversells`, `failed_sale_refunds_in_full` |
| The rising wallet cap holds after any sequence of buys, so at most 2% of supply per wallet once 50 SOL is in | `Window.lean` | `caps_always_hold`, `no_wallet_over_2_percent` |
| The team's public wallet never gets over 20% of supply | `Window.lean` | `team_never_over_20_percent` |
| Launching and emergency refunds never overlap, and one of them is always possible after the window | `Refund.lean` | `launch_and_refund_never_overlap`, `always_a_way_forward` |
| Refunds are covered in full, in any order | `Refund.lean` | `refund_always_covered` |
| Price spikes count for nothing if another reading in the same two-minute slot sees a normal price | `Recorder.lean` | `spikes_count_nothing` |
| Extra readings can't count more than the day's own slots, and one low reading costs at most one slot | `Recorder.lean` | `never_more_than_the_day`, `one_dip_costs_at_most_one_slot` |
| No single slot can raise a fee's mark, and lowering it takes a dip in all but one of the slots since the last collection | `Recorder.lean` | `one_slot_cannot_raise_the_mark`, `lowering_the_mark_takes_all_but_one` |
| Price bands are never stricter than 50% or looser than about 46% | `Recorder.lean` | `half_price_always_passes`, `passing_price_is_above_46_percent`, `cut_points_are_exact` |
| Every fee is decided within 13 checks, and later days never change the decision (for the 1,024 days the program remembers) | `Recorder.lean` | `thirteen_days_always_decide`, `decision_is_final` |
| Every lamport collected is pending, or owed to the team, holders or platform | `Recorder.lean` | `no_lamport_lost_or_created` |
| The holder vault always has every coin that was put in, and its owner can take out any amount at any time | `HolderVault.lean` | `coins_all_there`, `put_in_is_credited`, `can_always_take_out` |
| Only the owner can take coins out of a seat, nobody can change its time or lose its earnings, and it never changes owner | `HolderVault.lean` | `only_the_owner`, `owner_never_changes`, `refused_changes_nothing` |
| The holder vault never owes more SOL than it has, every fee is recorded, SOL only leaves through a claim, and claiming twice pays once | `HolderVault.lean` | `never_owes_more_than_it_has`, `every_lamport_accounted_for`, `every_fee_recorded`, `money_only_moves_by`, `claim_pays_exactly` |
| Each sharing gives a seat its coins × seconds out of everyone's, to within 4 lamports | `HolderVault.lean` | `sharing_adds`, `weight_is_everyones`, `share_is_exact` |
| Every opening buyer is in the vault from the start | `HolderVault.lean` | `opening_credits` |
| Coins put in later earn nothing until they have waited and been started, then their full time counts | `HolderVault.lean` | `no_shortcut`, `newcomers_earn_nothing`, `full_time_counts` |
| No number in the vault can overflow for 136 years | `HolderVault.lean` | `numbers_fit` |
| Dumping a bag right at launch always loses money | `Opening.lean` | `dump_at_launch_loses` |
| If the team received the opening SOL, its own bag would be free | `Opening.lean` | `paying_team_makes_its_bag_free` |
| Team bag: whatever terms a team picks, nothing unlocks in the first 30 days | `TeamLock.lean` | `always_locked_30_days`, `locked_until_chosen_day` |
| Any seven days unlock at most 5% of the bag, which is at most 1% of supply | `TeamLock.lean` | `at_most_5_percent_a_week`, `at_most_1_percent_of_supply_a_week` |
| Bad days and late check-ins unlock nothing, however long they last | `TeamLock.lean` | `bad_day_pauses`, `missed_check_in_pauses`, `nothing_unlocks_while_paused` |
| The whole bag does unlock in the end, but never before day 170 | `TeamLock.lean` | `fully_unlocks`, `not_fully_unlocked_before_day_170` |
| After 7 days without a post, every undecided fee is the holders', and a late post can't save it | `CheckIn.lean` | `silence_leaves_nothing_undecided`, `silence_pays_holders`, `late_post_saves_nothing` |
| A fee that passed in time stays the team's, whoever asks for it and whenever | `CheckIn.lean` | `passed_in_time_stays_the_teams`, `decided_is_final_forever` |
| Posting in time never pays anyone, strangers can't post, and posts can't be saved up | `CheckIn.lean` | `post_in_time_changes_no_fee`, `strangers_cannot_post`, `posts_cannot_be_saved_up` |
| A day with no post in the 4 days before any second of it unlocks nothing, and later posts can't repair it | `CheckIn.lean` | `late_day_unlocks_nothing`, `later_posts_repair_nothing` |

`bash second-check.sh` has two other programs check the same theorems. One of them, nanoda, was written separately from
Lean.

## What this does not prove

`Limits.lean` proves some of the gaps on purpose:

- A big enough hidden bag can still make a dump profitable (`no_lock_stops_every_dump`).
- Holding the price up for three whole days still pays the team (`three_faked_days_still_pay`).

`PriceCheck.lean` also proves the earlier rule was broken (`average_mark_is_broken`).

Also outside the proofs: whether the price feed is honest, whether wallets are linked, whether
anyone uses the launchpad, and whether a future Solana program matches this model.
The percentages are design choices, not proven to be the best ones.

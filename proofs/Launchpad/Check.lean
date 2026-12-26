import Launchpad.Fees
import Launchpad.Vault
import Launchpad.ProRata
import Launchpad.TeamLock
import Launchpad.CheckIn
import Launchpad.Opening
import Launchpad.Window
import Launchpad.Refund
import Launchpad.Recorder
import Launchpad.HolderVault
import Launchpad.PriceCheck
import Launchpad.Limits
/-! Prints what each main theorem rests on, plus worked numbers from the design. -/
open Launchpad
#print axioms fee_conserved
#print axioms received_conserved
#print axioms team_gets_at_least_five_sixths
#print axioms vault_solvent
#print axioms always_settles
#print axioms lasting_crash_pays_holders
#print axioms healthy_coin_pays_first_check
#print axioms three_good_days_pay_team
#print axioms held_half_settles_by_day_19
#print axioms short_spike_cannot_pass
#print axioms short_dip_cannot_fail
#print axioms wash_cannot_release_old_fees
#print axioms average_mark_is_broken
#print axioms price_floor_is_a_quarter
#print axioms abandon_pays_holders
#print axioms never_overpays
#print axioms dust_at_most_one_each
#print axioms splitting_wallets_never_helps
#print axioms sale_never_oversells
#print axioms always_locked_30_days
#print axioms release_is_slow
#print axioms fully_unlocks
#print axioms at_most_5_percent_a_week
#print axioms at_most_1_percent_of_supply_a_week
#print axioms missed_check_in_pauses
#print axioms nothing_unlocks_while_paused
#print axioms good_day_counts
#print axioms not_fully_unlocked_before_day_170
#print axioms CheckIn.silence_leaves_nothing_undecided
#print axioms CheckIn.silence_pays_holders
#print axioms CheckIn.decided_is_final
#print axioms CheckIn.decided_is_final_forever
#print axioms CheckIn.late_post_saves_nothing
#print axioms CheckIn.passed_in_time_stays_the_teams
#print axioms CheckIn.post_in_time_changes_no_fee
#print axioms CheckIn.coming_back_works
#print axioms CheckIn.strangers_cannot_post
#print axioms CheckIn.posts_cannot_be_saved_up
#print axioms CheckIn.late_day_unlocks_nothing
#print axioms CheckIn.posting_every_4_days_is_enough
#print axioms CheckIn.later_posts_repair_nothing
#print axioms CheckIn.warning_comes_first
#print axioms CheckIn.run_sound
#print axioms CheckIn.opening_sound
#print axioms dump_at_launch_loses
#print axioms one_honest_reading_is_enough
#print axioms spikes_count_nothing
#print axioms never_more_than_the_day
#print axioms one_dip_costs_at_most_one_slot
#print axioms mark_needs_two_slots
#print axioms one_slot_cannot_raise_the_mark
#print axioms lowering_the_mark_takes_all_but_one
#print axioms day_band_answers_every_line
#print axioms half_price_always_passes
#print axioms passing_price_is_above_46_percent
#print axioms cut_points_are_exact
#print axioms thirteen_days_always_decide
#print axioms decision_is_final
#print axioms silence_pays_holders
#print axioms no_lamport_lost_or_created
#print axioms launch_and_refund_never_overlap
#print axioms no_launch_after_refunds_open
#print axioms always_a_way_forward
#print axioms refund_always_covered
#print axioms caps_always_hold
#print axioms no_wallet_over_2_percent
#print axioms team_never_over_20_percent
#print axioms pool_never_emptied
#print axioms paying_team_makes_its_bag_free
#print axioms no_lock_stops_every_dump
-- $200,000 of volume: fee, platform, liquidity, daily half, held half
#eval let f := fee 200000; let r := received f; (f, meteoraCut f, platformCut r, dailyHalf r, heldHalf r)
-- $50,000 opening, half the supply in the pool: dumping a 20% bag that cost $20,000
#eval dumpProceeds 50000 50 20
-- bag of 1,000,000 locked 30 days, released over 140 good days: after 0, 1, 7, 70, 140 and 200 good days
#eval let t : LockTerms := ⟨10000000, 1000000, 30, 140, by omega, by omega, by omega⟩
  [0, 1, 7, 70, 140, 200].map (unlocked t)
#print axioms Launchpad.HolderVault.run_sound
#print axioms Launchpad.HolderVault.coins_all_there
#print axioms Launchpad.HolderVault.put_in_is_credited
#print axioms Launchpad.HolderVault.can_always_take_out
#print axioms Launchpad.HolderVault.only_the_owner
#print axioms Launchpad.HolderVault.never_owes_more_than_it_has
#print axioms Launchpad.HolderVault.every_lamport_accounted_for
#print axioms Launchpad.HolderVault.claims_are_always_covered
#print axioms Launchpad.HolderVault.claim_pays_exactly
#print axioms Launchpad.HolderVault.taking_out_keeps_earnings
#print axioms Launchpad.HolderVault.sharing_adds
#print axioms Launchpad.HolderVault.otherwise_it_waits
#print axioms Launchpad.HolderVault.weight_is_everyones
#print axioms Launchpad.HolderVault.share_is_exact
#print axioms Launchpad.HolderVault.century_of_dust
#print axioms Launchpad.HolderVault.no_shortcut
#print axioms Launchpad.HolderVault.newcomers_earn_nothing
#print axioms Launchpad.HolderVault.full_time_counts
#print axioms Launchpad.HolderVault.splitting_changes_nothing
#print axioms Launchpad.HolderVault.numbers_fit
#print axioms Launchpad.HolderVault.opening_credits
#print axioms Launchpad.HolderVault.owner_never_changes
#print axioms Launchpad.HolderVault.refused_changes_nothing
#print axioms Launchpad.HolderVault.money_only_moves_by
#print axioms Launchpad.HolderVault.every_fee_recorded
#print axioms Launchpad.HolderVault.wait_outlasts_the_price_check

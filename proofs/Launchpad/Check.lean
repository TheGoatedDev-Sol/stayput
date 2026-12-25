import Launchpad.Fees
import Launchpad.Vault
import Launchpad.ProRata
import Launchpad.TeamLock
import Launchpad.Opening
import Launchpad.Limits
/-! Prints what each main theorem rests on, plus worked numbers from the design. -/
open Launchpad
#print axioms fee_conserved
#print axioms daily_half_beats_30bps
#print axioms vault_solvent
#print axioms always_settles
#print axioms lasting_crash_pays_holders
#print axioms recovery_pays_team
#print axioms abandon_pays_holders
#print axioms never_overpays
#print axioms dust_at_most_one_each
#print axioms splitting_wallets_never_helps
#print axioms sale_never_oversells
#print axioms always_locked_30_days
#print axioms release_is_slow
#print axioms fully_unlocks
#print axioms dump_at_launch_loses
#print axioms pool_never_emptied
#print axioms paying_team_makes_its_bag_free
#print axioms no_lock_stops_every_dump
-- $200,000 of volume: fee, platform, liquidity, daily half, held half
#eval let f := fee 200000; (f, platformCut f, liquidityCut f, dailyHalf f, heldHalf f)
-- $50,000 opening, half the supply in the pool: dumping a 20% bag that cost $20,000
#eval dumpProceeds 50000 50 20
-- bag of 1,000,000 locked 30 days, released over 50 good days: after 0, 1, 25, 50 and 80 good days
#eval let t : LockTerms := ⟨10000000, 1000000, 30, 50, by omega, by omega, by omega⟩
  [0, 1, 25, 50, 80].map (unlocked t)

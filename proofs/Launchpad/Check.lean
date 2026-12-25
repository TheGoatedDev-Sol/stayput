import Launchpad.Fees
import Launchpad.Vault
import Launchpad.ProRata
import Launchpad.TeamLock
import Launchpad.Limits
/-! Prints what each main theorem rests on, plus worked numbers from the design. -/
open Launchpad
#print axioms fee_conserved
#print axioms daily_half_beats_30bps
#print axioms lock_more_never_earns_less
#print axioms vault_solvent
#print axioms always_settles
#print axioms lasting_crash_pays_holders
#print axioms recovery_pays_team
#print axioms abandon_pays_holders
#print axioms never_overpays
#print axioms dust_at_most_one_each
#print axioms splitting_wallets_never_helps
#print axioms sale_never_oversells
#print axioms cliff
#print axioms fully_unlocks
#print axioms no_lock_stops_every_dump
-- $200,000 of volume, 10% locked: fee, platform, liquidity, daily half, held half
#eval let f := fee 200000; (f, platformCut f, liquidityCut f, dailyHalf f 1000, heldHalf f 1000)
-- same volume, 5% and 0% locked: team part, holder part
#eval let f := fee 200000; (teamPart f 500, holderPart f 500, teamPart f 0, holderPart f 0)

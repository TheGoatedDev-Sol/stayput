import Launchpad.Vault
/-! # What the rules do NOT guarantee
Machine-checked counterexamples, so nobody oversells the design. -/
namespace Launchpad

/-- The rejected rule: compare each day with the day before. -/
def dayBeforePasses (today yesterday : Nat) : Prop := yesterday ≤ today

/-- After a 90% dump (100 → 10), one tick up to 11 passes the rejected rule
but fails the rule we use. -/
theorem day_before_rule_is_broken : dayBeforePasses 11 10 ∧ ¬ passes 11 100 := by
  unfold dayBeforePasses passes; omega

/-- What an insider nets by dumping: sale proceeds from hidden wallets, minus fees forfeited. -/
def dumpProfit (hiddenSale lockedFees : Nat) : Int := (hiddenSale : Int) - lockedFees

/-- However much is locked, a big enough hidden bag still makes dumping profitable.
Locked fees raise the cost of a rug; they cannot rule one out. -/
theorem no_lock_stops_every_dump (lockedFees : Nat) :
    ∃ hiddenSale, 0 < dumpProfit hiddenSale lockedFees :=
  ⟨lockedFees + 1, by unfold dumpProfit; omega⟩

/-- A drop to exactly half still pays the team. -/
theorem half_price_still_pays : passes 50 100 := by unfold passes; omega

/-- A brief spike above the cutoff on the fifth check pays the team in full. -/
theorem late_spike_pays_team :
    ((Bucket.mk 1000 100 0 0 .pending).run [10, 10, 10, 10, 50]).status = .team := by decide

end Launchpad

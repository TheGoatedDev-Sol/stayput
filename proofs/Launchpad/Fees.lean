/-! # Fee split
Whole lamports, rounding down, as an on-chain program would do it.
Total fee 1.25% of volume on a Meteora pool: 0.25% Meteora, 0.20% platform, 0.80% team.
Meteora takes its cut first. Stay Put splits whatever it receives, so the result does not depend
on how Meteora rounds. The team's share is the same however much supply it buys. -/
namespace Launchpad

def fee (volume : Nat) : Nat := volume * 125 / 10000
def meteoraCut (f : Nat) : Nat := f * 20 / 100
def received (f : Nat) : Nat := f - meteoraCut f
/-- `r` is what Stay Put receives after Meteora's cut. -/
def platformCut (r : Nat) : Nat := r * 20 / 100
/-- The team part takes the remainder, so rounding never loses money. -/
def teamPart (r : Nat) : Nat := r - platformCut r
def dailyHalf (r : Nat) : Nat := teamPart r / 2
def heldHalf (r : Nat) : Nat := teamPart r - dailyHalf r

/-- Every lamport Stay Put receives goes to exactly one place, whatever Meteora sends. -/
theorem received_conserved (r : Nat) : platformCut r + dailyHalf r + heldHalf r = r := by
  unfold heldHalf dailyHalf teamPart platformCut
  omega

/-- Every lamport of the fee goes to exactly one of the four destinations. -/
theorem fee_conserved (f : Nat) :
    meteoraCut f + platformCut (received f) + dailyHalf (received f) + heldHalf (received f) = f := by
  have h := received_conserved (received f)
  have : meteoraCut f + received f = f := by unfold received meteoraCut; omega
  omega

/-- The fee never exceeds the trade. -/
theorem fee_le_volume (v : Nat) : fee v ≤ v := by unfold fee; omega

/-- The team always gets at least 80% of what Stay Put receives. -/
theorem team_gets_at_least_80_percent (r : Nat) : 80 * r ≤ 100 * teamPart r := by
  unfold teamPart platformCut; omega

end Launchpad

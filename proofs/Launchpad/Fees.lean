/-! # Fee split
Whole lamports, rounding down, as an on-chain program would do it.
Total fee 1.50% of volume on a Meteora pool: 0.30% Meteora, 0.20% platform, 1.00% team.
Meteora takes its cut first. Stay Put splits whatever it receives, so the result does not depend
on how Meteora rounds. The team's share is the same however much supply it buys. -/
namespace Launchpad

def fee (volume : Nat) : Nat := volume * 150 / 10000
def meteoraCut (f : Nat) : Nat := f * 20 / 100
def received (f : Nat) : Nat := f - meteoraCut f
/-- `r` is what Stay Put receives after Meteora's cut: 1.20% of volume, of which 0.20% is one sixth. -/
def platformCut (r : Nat) : Nat := r / 6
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

/-- The team always gets at least five sixths of what Stay Put receives. -/
theorem team_gets_at_least_five_sixths (r : Nat) : 5 * r ≤ 6 * teamPart r := by
  unfold teamPart platformCut; omega

end Launchpad

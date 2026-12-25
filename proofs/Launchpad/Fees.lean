/-! # Fee split
Whole lamports, rounding down, as an on-chain program would do it.
Total fee 1.25% of volume: 0.25% platform, 0.20% liquidity, 0.80% team.
The team's share is the same however much supply it buys. -/
namespace Launchpad

def fee (volume : Nat) : Nat := volume * 125 / 10000
def platformCut (f : Nat) : Nat := f * 20 / 100
def liquidityCut (f : Nat) : Nat := f * 16 / 100
/-- The team part takes the remainder, so rounding never loses money. -/
def teamPart (f : Nat) : Nat := f - platformCut f - liquidityCut f
def dailyHalf (f : Nat) : Nat := teamPart f / 2
def heldHalf (f : Nat) : Nat := teamPart f - dailyHalf f

/-- Every lamport of the fee goes to exactly one of the four destinations. -/
theorem fee_conserved (f : Nat) :
    platformCut f + liquidityCut f + dailyHalf f + heldHalf f = f := by
  unfold heldHalf dailyHalf teamPart platformCut liquidityCut
  omega

/-- The fee never exceeds the trade. -/
theorem fee_le_volume (v : Nat) : fee v ≤ v := by unfold fee; omega

/-- The daily half alone is at least a 0.30% creator fee,
for every trade size, rounding included. -/
theorem daily_half_beats_30bps (v : Nat) : v * 30 / 10000 ≤ dailyHalf (fee v) := by
  unfold dailyHalf teamPart platformCut liquidityCut fee
  omega

end Launchpad

/-! # Fee split
Whole lamports, rounding down, as an on-chain program would do it.
Total fee 1.25% of volume: 0.25% platform, 0.20% liquidity, 0.80% pool. -/
namespace Launchpad

def fee (volume : Nat) : Nat := volume * 125 / 10000
def platformCut (f : Nat) : Nat := f * 20 / 100
def liquidityCut (f : Nat) : Nat := f * 16 / 100
/-- The pool takes the remainder, so rounding never loses money. -/
def pool (f : Nat) : Nat := f - platformCut f - liquidityCut f

/-- Team rate in basis points of volume, from the publicly locked share of supply (bps). -/
def teamRate (lockedBps : Nat) : Nat :=
  if lockedBps < 500 then 20 else if lockedBps < 1000 then 50 else 80

def teamPart (f lockedBps : Nat) : Nat := pool f * teamRate lockedBps / 80
def holderPart (f lockedBps : Nat) : Nat := pool f - teamPart f lockedBps
def dailyHalf (f lockedBps : Nat) : Nat := teamPart f lockedBps / 2
def heldHalf (f lockedBps : Nat) : Nat := teamPart f lockedBps - dailyHalf f lockedBps

/-- The team never gets more than the pool. -/
theorem teamPart_le_pool (f l : Nat) : teamPart f l ≤ pool f := by
  unfold teamPart teamRate; split <;> (try split) <;> omega

/-- Every lamport of the fee goes to exactly one of the five destinations. -/
theorem fee_conserved (f l : Nat) :
    platformCut f + liquidityCut f + holderPart f l + dailyHalf f l + heldHalf f l = f := by
  have h := teamPart_le_pool f l
  unfold holderPart heldHalf dailyHalf
  unfold pool platformCut liquidityCut at *
  omega

/-- The fee never exceeds the trade. -/
theorem fee_le_volume (v : Nat) : fee v ≤ v := by unfold fee; omega

/-- Publicly locking more never lowers the team's fee share. -/
theorem lock_more_never_earns_less (f a b : Nat) (h : a ≤ b) :
    teamPart f a ≤ teamPart f b := by
  unfold teamPart
  apply Nat.div_le_div_right
  apply Nat.mul_le_mul_left
  unfold teamRate
  repeat' split
  all_goals omega

/-- With 10% or more locked, the daily half alone is at least a 0.30% creator fee,
for every trade size, rounding included. -/
theorem daily_half_beats_30bps (v l : Nat) (h : 1000 ≤ l) :
    v * 30 / 10000 ≤ dailyHalf (fee v) l := by
  have hr : teamRate l = 80 := by unfold teamRate; split <;> (try split) <;> omega
  unfold dailyHalf teamPart
  rw [hr]
  unfold pool platformCut liquidityCut fee
  omega

end Launchpad

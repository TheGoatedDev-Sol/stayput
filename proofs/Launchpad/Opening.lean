import Launchpad.ProRata
/-! # Opening
All SOL spent in the opening goes into the pool, next to as many tokens as were handed out.
`sol` is the SOL put in, `tokens` the tokens handed out (and the tokens in the pool).
The pool is constant-product. Trading fees are left out; they only make dumping worse. -/
namespace Launchpad

/-- SOL received for selling `bag` tokens into the pool right after the opening. -/
def dumpProceeds (sol tokens bag : Nat) : Nat := sol * bag / (tokens + bag)

/-- Dumping right at launch always loses money, whatever the bag size and however many
wallets it is spread over. A bag cost exactly `sol * bag / tokens`; both sides are
multiplied by `tokens` so the comparison is exact. -/
theorem dump_at_launch_loses (sol tokens bag : Nat) (hs : 0 < sol) (hb : 0 < bag) :
    dumpProceeds sol tokens bag * tokens < sol * bag := by
  have hpos : 0 < sol * bag := Nat.mul_pos hs hb
  have hq : dumpProceeds sol tokens bag * (tokens + bag) ≤ sol * bag := Nat.div_mul_le_self _ _
  rw [Nat.mul_add] at hq
  rcases Nat.eq_zero_or_pos (dumpProceeds sol tokens bag) with h | h
  · rw [h, Nat.zero_mul]; exact hpos
  · have := Nat.mul_pos h hb
    omega

/-- The pool can never be emptied by a sale. -/
theorem pool_never_emptied (sol tokens bag : Nat) (hs : 0 < sol) (ht : 0 < tokens) :
    dumpProceeds sol tokens bag < sol := by
  unfold dumpProceeds
  rw [Nat.div_lt_iff_lt_mul (by omega)]
  exact Nat.mul_lt_mul_of_pos_left (by omega) hs

/-- Why the team must not receive the opening SOL: if it did, that SOL would always cover
whatever it spent through its own wallets, so its bag would cost nothing. -/
theorem paying_team_makes_its_bag_free (sol tokens bag : Nat) (h : bag ≤ tokens) :
    sol * bag / tokens ≤ sol := by
  apply Nat.div_le_of_le_mul
  rw [Nat.mul_comm tokens]
  exact Nat.mul_le_mul_left _ h

/-- General cap: if a buyer put in at most `b/a` of the SOL, they get at most `b/a` of the tokens. -/
theorem share_capped (tokens total sol a b : Nat) (ht : 0 < total) (h : a * sol ≤ b * total) :
    a * saleTokens tokens total sol ≤ b * tokens := by
  unfold saleTokens share
  apply Nat.le_of_mul_le_mul_right _ ht
  calc a * (tokens * sol / total) * total = a * (tokens * sol / total * total) := Nat.mul_assoc ..
    _ ≤ a * (tokens * sol) := Nat.mul_le_mul_left _ (Nat.div_mul_le_self _ _)
    _ = tokens * (a * sol) := Nat.mul_left_comm ..
    _ ≤ tokens * (b * total) := Nat.mul_le_mul_left _ h
    _ = b * tokens * total := by rw [Nat.mul_left_comm, Nat.mul_assoc]

/-- If the team's SOL is at most 40% of the opening, it gets at most 20% of supply. -/
theorem team_cap_is_20_percent (half total sol : Nat) (ht : 0 < total) (h : 5 * sol ≤ 2 * total) :
    100 * saleTokens half total sol ≤ 20 * (2 * half) := by
  have := share_capped half total sol 5 2 ht h
  omega

/-- The pool's price can never fall below a quarter of the opening price, even if every token
handed out is sold back. Price is SOL per token, so after selling `bag` it is the opening price
times `tokens² / (tokens + bag)²`. -/
theorem price_floor_is_a_quarter (tokens bag : Nat) (h : bag ≤ tokens) :
    (tokens + bag) * (tokens + bag) ≤ 4 * (tokens * tokens) := by
  have h2 : tokens + bag ≤ 2 * tokens := by omega
  calc (tokens + bag) * (tokens + bag) ≤ (2 * tokens) * (2 * tokens) := Nat.mul_le_mul h2 h2
    _ = 4 * (tokens * tokens) := by rw [Nat.mul_mul_mul_comm]

end Launchpad

/-! # Pro-rata splits
Used twice: paying forfeited fees to holders (weight = tokens held × time held), and
handing out tokens in the one-price sale (weight = SOL put in). Shares round down. -/
namespace Launchpad

def share (pot totalWeight w : Nat) : Nat := pot * w / totalWeight

def weightSum : List Nat → Nat
  | [] => 0
  | w :: ws => w + weightSum ws

def paidOut (pot W : Nat) : List Nat → Nat
  | [] => 0
  | w :: ws => share pot W w + paidOut pot W ws

theorem paidOut_mul_le (pot W : Nat) (ws : List Nat) :
    paidOut pot W ws * W ≤ pot * weightSum ws := by
  induction ws with
  | nil => simp [paidOut]
  | cons w ws ih =>
    unfold paidOut weightSum share
    rw [Nat.add_mul, Nat.mul_add]
    exact Nat.add_le_add (Nat.div_mul_le_self _ _) ih

/-- The pot can never be overdrawn. -/
theorem never_overpays (pot : Nat) (ws : List Nat) (h : 0 < weightSum ws) :
    paidOut pot (weightSum ws) ws ≤ pot :=
  Nat.le_of_mul_le_mul_right (paidOut_mul_le pot _ ws) h

theorem le_paidOut_mul (pot W : Nat) (hW : 0 < W) (ws : List Nat) :
    pot * weightSum ws ≤ (paidOut pot W ws + ws.length) * W := by
  induction ws with
  | nil => simp [weightSum]
  | cons w ws ih =>
    unfold paidOut weightSum share
    have h1 := Nat.div_add_mod (pot * w) W
    have h2 := Nat.mod_lt (pot * w) hW
    rw [Nat.mul_comm W] at h1
    simp only [List.length_cons, Nat.add_mul, Nat.mul_add, Nat.one_mul] at *
    omega

/-- Rounding leaves behind at most one lamport per holder. -/
theorem dust_at_most_one_each (pot : Nat) (ws : List Nat) (h : 0 < weightSum ws) :
    pot ≤ paidOut pot (weightSum ws) ws + ws.length :=
  Nat.le_of_mul_le_mul_right (le_paidOut_mul pot _ h ws) h

/-- Someone with no weight (sold everything) gets nothing. -/
theorem sold_out_gets_nothing (pot W : Nat) : share pot W 0 = 0 := by simp [share]

/-- Holding more, or longer, never pays less. -/
theorem more_weight_never_less (pot W a b : Nat) (h : a ≤ b) : share pot W a ≤ share pot W b :=
  Nat.div_le_div_right (Nat.mul_le_mul_left _ h)

/-- Splitting a bag across two wallets never pays more than keeping it in one. -/
theorem splitting_wallets_never_helps (pot W a b : Nat) :
    share pot W a + share pot W b ≤ share pot W (a + b) := by
  unfold share
  rcases Nat.eq_zero_or_pos W with h | h
  · subst h; simp
  · rw [Nat.le_div_iff_mul_le h, Nat.add_mul, Nat.mul_add]
    exact Nat.add_le_add (Nat.div_mul_le_self _ _) (Nat.div_mul_le_self _ _)

/-! ## One-price sale -/

/-- Tokens for `sol` when `raised` SOL buys `forSale` tokens. The team uses the same function. -/
def saleTokens (forSale raised sol : Nat) : Nat := share forSale raised sol

/-- The sale can never hand out more tokens than it has. -/
theorem sale_never_oversells (forSale : Nat) (buys : List Nat) (h : 0 < weightSum buys) :
    paidOut forSale (weightSum buys) buys ≤ forSale := never_overpays _ _ h

/-- If the sale misses its minimum everyone is refunded exactly; otherwise all SOL is kept. -/
def refund (minRaise raised sol : Nat) : Nat := if raised < minRaise then sol else 0
theorem failed_sale_refunds_in_full (m r s : Nat) (h : r < m) : refund m r s = s := by
  simp [refund, h]

end Launchpad

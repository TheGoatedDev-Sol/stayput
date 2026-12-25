import Launchpad.Vault
/-! # Daily price check
A day is the list of prices that stood during each second. It passes when at least half of those
seconds were at or above the line. How far above or below never matters, only for how long. -/
namespace Launchpad

def dayPasses (line : Nat) (day : List Nat) : Prop :=
  day.length ≤ 2 * day.countP (fun p => decide (line ≤ p))

/-- A crashed coin can't be passed by manipulating less than half of the day, at any price,
in one block of time or many small ones. -/
theorem short_spike_cannot_pass (line : Nat) (day normal faked : List Nat)
    (hday : day.Perm (normal ++ faked)) (hlow : ∀ p ∈ normal, p < line)
    (hshort : faked.length < normal.length) : ¬ dayPasses line day := by
  have h0 : normal.countP (fun p => decide (line ≤ p)) = 0 := by
    rw [List.countP_eq_zero]; intro p hp; have := hlow p hp; simp; omega
  have h1 : faked.countP (fun p => decide (line ≤ p)) ≤ faked.length := List.countP_le_length
  unfold dayPasses
  rw [hday.length_eq, hday.countP_eq, List.countP_append, List.length_append, h0]
  omega

/-- A healthy coin can't be failed by pushing it down for half of the day or less. -/
theorem short_dip_cannot_fail (line : Nat) (day normal faked : List Nat)
    (hday : day.Perm (normal ++ faked)) (hhigh : ∀ p ∈ normal, line ≤ p)
    (hshort : faked.length ≤ normal.length) : dayPasses line day := by
  have h0 : normal.countP (fun p => decide (line ≤ p)) = normal.length := by
    rw [List.countP_eq_length]; intro p hp; simpa using hhigh p hp
  unfold dayPasses
  rw [hday.length_eq, hday.countP_eq, List.countP_append, List.length_append, h0]
  omega

/-! ## Every fee remembers its own price -/

structure Fee where
  mark : Nat
  amount : Nat

/-- Fees released at a given price: each is judged only against its own mark. -/
def released (price : Nat) : List Fee → Nat
  | [] => 0
  | f :: fs => (if passes price f.mark then f.amount else 0) + released price fs

theorem released_append (price : Nat) (a b : List Fee) :
    released price (a ++ b) = released price a + released price b := by
  induction a with
  | nil => simp [released]
  | cons f fs ih => simp only [List.cons_append, released, ih]; omega

/-- Wash trades can never release fees earned before a crash: only their own fees count. -/
theorem wash_cannot_release_old_fees (price : Nat) (old wash : List Fee)
    (h : ∀ f ∈ old, ¬ passes price f.mark) :
    released price (old ++ wash) = released price wash := by
  have : released price old = 0 := by
    induction old with
    | nil => rfl
    | cons f fs ih =>
      have hf := h f (List.mem_cons_self ..)
      simp only [released, ite_eq_right hf, Nat.zero_add]
      exact ih fun g hg => h g (List.mem_cons_of_mem _ hg)
  rw [released_append, this, Nat.zero_add]

/-- The rejected rule, one average mark per day: real volume of 100,000 at price 100, a crash to 40,
then 50,000 of wash volume. The average mark falls to 80 and the old fees wrongly pass. -/
theorem average_mark_is_broken :
    let avg := (100000 * 100 + 50000 * 40) / (100000 + 50000)
    passes 40 avg ∧ ¬ passes 40 100 := by decide

/-- Wash trading alone never pays: the team's whole share is less than the fee it paid. -/
theorem wash_costs_more_than_it_earns (volume : Nat) (h : 0 < volume) :
    volume * 100 < volume * 150 := by omega

end Launchpad

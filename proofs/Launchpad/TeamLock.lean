/-! # Team bag
Nothing unlocks for 14 days, then 2% of the bag per good day. Bad days pause it. -/
namespace Launchpad

/-- Unlocked amount after `good` passing days since the 14-day cliff. -/
def unlocked (bag good : Nat) : Nat := bag * (min good 50) / 50

/-- Good days counted from a day-by-day record, skipping the first 14 days. -/
def goodDays (days : List Bool) : Nat := (days.drop 14).count true

theorem unlocked_le_bag (bag g : Nat) : unlocked bag g ≤ bag := by
  unfold unlocked
  apply Nat.div_le_of_le_mul
  rw [Nat.mul_comm 50]
  exact Nat.mul_le_mul_left _ (Nat.min_le_right _ _)

/-- The cliff holds: nothing is unlocked in the first 14 days. -/
theorem cliff (bag : Nat) (days : List Bool) (h : days.length ≤ 14) :
    unlocked bag (goodDays days) = 0 := by
  unfold goodDays; rw [List.drop_eq_nil_of_le h]; simp [unlocked]

/-- Unlocked tokens never get re-locked. -/
theorem unlock_monotone (bag a b : Nat) (h : a ≤ b) : unlocked bag a ≤ unlocked bag b := by
  unfold unlocked
  exact Nat.div_le_div_right (Nat.mul_le_mul_left _ (by omega))

/-- A bad day unlocks nothing new. -/
theorem bad_day_pauses (bag : Nat) (days : List Bool) (h : 14 ≤ days.length) :
    unlocked bag (goodDays (days ++ [false])) = unlocked bag (goodDays days) := by
  unfold goodDays; rw [List.drop_append_of_le_length h]; simp

/-- An honest team gets its whole bag after 50 good days. -/
theorem fully_unlocks (bag g : Nat) (h : 50 ≤ g) : unlocked bag g = bag := by
  unfold unlocked; rw [Nat.min_eq_right h]; exact Nat.mul_div_cancel _ (by omega)

/-- One day releases at most 2% of the bag, plus one unit of rounding. -/
theorem daily_unlock_small (bag g : Nat) :
    unlocked bag (g + 1) ≤ unlocked bag g + bag / 50 + 1 := by
  unfold unlocked
  rcases Nat.lt_or_ge g 50 with h | h
  · rw [Nat.min_eq_left (by omega), Nat.min_eq_left (by omega), Nat.mul_add]
    omega
  · rw [Nat.min_eq_right (by omega), Nat.min_eq_right h]; omega

end Launchpad

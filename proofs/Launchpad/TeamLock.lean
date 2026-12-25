/-! # Team bag
Buying is optional, from 0% to 20% of supply. Whatever the team buys is locked for a period it
chooses (at least 30 days), then released over a number of good days it chooses (at least 50,
so at most 2% of the bag a day). Bad days pause the release. -/
namespace Launchpad

/-- Lock terms the program would accept. Weaker terms cannot be constructed. -/
structure LockTerms where
  supply : Nat
  bag : Nat
  lockDays : Nat
  releaseDays : Nat
  bag_cap : bag * 100 ≤ supply * 20
  lock_min : 30 ≤ lockDays
  release_min : 50 ≤ releaseDays

/-- Unlocked amount after `good` passing days since the lock ended. -/
def unlocked (t : LockTerms) (good : Nat) : Nat := t.bag * min good t.releaseDays / t.releaseDays

/-- Good days counted from a day-by-day record, skipping the lock period. -/
def goodDays (t : LockTerms) (days : List Bool) : Nat := (days.drop t.lockDays).count true

/-- Not buying is allowed, whatever the supply. -/
def noTeamBuy (supply : Nat) : LockTerms := ⟨supply, 0, 30, 50, by omega, by omega, by omega⟩

theorem unlocked_le_bag (t : LockTerms) (g : Nat) : unlocked t g ≤ t.bag := by
  unfold unlocked
  apply Nat.div_le_of_le_mul
  rw [Nat.mul_comm t.releaseDays]
  exact Nat.mul_le_mul_left _ (Nat.min_le_right _ _)

/-- Nothing is unlocked during the lock the team chose. -/
theorem locked_until_chosen_day (t : LockTerms) (days : List Bool) (h : days.length ≤ t.lockDays) :
    unlocked t (goodDays t days) = 0 := by
  unfold goodDays; rw [List.drop_eq_nil_of_le h]; simp [unlocked]

/-- Whatever terms a team picks, nothing is unlocked in the first 30 days. -/
theorem always_locked_30_days (t : LockTerms) (days : List Bool) (h : days.length ≤ 30) :
    unlocked t (goodDays t days) = 0 :=
  locked_until_chosen_day t days (Nat.le_trans h t.lock_min)

/-- Unlocked tokens never get re-locked. -/
theorem unlock_monotone (t : LockTerms) (a b : Nat) (h : a ≤ b) : unlocked t a ≤ unlocked t b := by
  unfold unlocked
  exact Nat.div_le_div_right (Nat.mul_le_mul_left _ (by omega))

/-- A bad day unlocks nothing new. -/
theorem bad_day_pauses (t : LockTerms) (days : List Bool) (h : t.lockDays ≤ days.length) :
    unlocked t (goodDays t (days ++ [false])) = unlocked t (goodDays t days) := by
  unfold goodDays; rw [List.drop_append_of_le_length h]; simp

/-- An honest team gets its whole bag once it has had enough good days. -/
theorem fully_unlocks (t : LockTerms) (g : Nat) (h : t.releaseDays ≤ g) : unlocked t g = t.bag := by
  have := t.release_min
  unfold unlocked; rw [Nat.min_eq_right h]; exact Nat.mul_div_cancel _ (by omega)

/-- Slow release: any `k` good days free at most `k` × 2% of the bag, plus one unit of rounding. -/
theorem release_is_slow (t : LockTerms) (g k : Nat) :
    unlocked t (g + k) ≤ unlocked t g + t.bag * k / 50 + 1 := by
  have hr := t.release_min
  have hpos : 0 < t.releaseDays := by omega
  have h1 : unlocked t (g + k) ≤ (t.bag * min g t.releaseDays + t.bag * k) / t.releaseDays := by
    unfold unlocked
    apply Nat.div_le_div_right
    rw [← Nat.mul_add]
    exact Nat.mul_le_mul_left _ (by omega)
  have h2 : (t.bag * min g t.releaseDays + t.bag * k) / t.releaseDays
      ≤ unlocked t g + t.bag * k / t.releaseDays + 1 := by
    unfold unlocked
    generalize t.bag * min g t.releaseDays = x
    generalize t.bag * k = y
    have hx := Nat.div_add_mod x t.releaseDays
    have hy := Nat.div_add_mod y t.releaseDays
    have mx := Nat.mod_lt x hpos
    have my := Nat.mod_lt y hpos
    apply Nat.le_of_lt_succ
    rw [Nat.div_lt_iff_lt_mul hpos]
    simp only [Nat.succ_eq_add_one, Nat.add_mul, Nat.one_mul]
    rw [Nat.mul_comm (x / _), Nat.mul_comm (y / _)]
    omega
  have h3 : t.bag * k / t.releaseDays ≤ t.bag * k / 50 := Nat.div_le_div_left hr (by omega)
  omega

end Launchpad

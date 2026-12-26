/-! # Team bag
Buying is optional, from 0% to 20% of supply. Whatever the team buys is locked for a period it
chooses (at least 30 days), then released in equal daily parts over a number of days it chooses (at least
140, so at most 5% of the bag a week). A day only counts if the price held up and the team isn't behind on
its check-ins (see `CheckIn.lean`). All other days unlock nothing. -/
namespace Launchpad

/-- One day of a coin's life, as far as the team's bag is concerned. -/
structure BagDay where
  goodPrice : Bool
  /-- The team was never more than 4 days behind on its check-ins that day. -/
  upToDate : Bool

/-- Lock terms the program would accept. Weaker terms cannot be constructed. -/
structure LockTerms where
  supply : Nat
  bag : Nat
  lockDays : Nat
  releaseDays : Nat
  bag_cap : bag * 100 ≤ supply * 20
  lock_min : 30 ≤ lockDays
  release_min : 140 ≤ releaseDays

/-- Unlocked amount once `good` days have counted since the lock ended. -/
def unlocked (t : LockTerms) (good : Nat) : Nat := t.bag * min good t.releaseDays / t.releaseDays

def BagDay.counts (d : BagDay) : Bool := d.goodPrice && d.upToDate

/-- Days that count, from a day-by-day record, skipping the lock period. -/
def goodDays (t : LockTerms) (days : List BagDay) : Nat := (days.drop t.lockDays).countP BagDay.counts

/-- Not buying is allowed, whatever the supply. -/
def noTeamBuy (supply : Nat) : LockTerms := ⟨supply, 0, 30, 140, by omega, by omega, by omega⟩

theorem unlocked_le_bag (t : LockTerms) (g : Nat) : unlocked t g ≤ t.bag := by
  unfold unlocked
  apply Nat.div_le_of_le_mul
  rw [Nat.mul_comm t.releaseDays]
  exact Nat.mul_le_mul_left _ (Nat.min_le_right _ _)

/-- Nothing is unlocked during the lock the team chose. -/
theorem locked_until_chosen_day (t : LockTerms) (days : List BagDay) (h : days.length ≤ t.lockDays) :
    unlocked t (goodDays t days) = 0 := by
  unfold goodDays; rw [List.drop_eq_nil_of_le h]; simp [unlocked]

/-- Whatever terms a team picks, nothing is unlocked in the first 30 days. -/
theorem always_locked_30_days (t : LockTerms) (days : List BagDay) (h : days.length ≤ 30) :
    unlocked t (goodDays t days) = 0 :=
  locked_until_chosen_day t days (Nat.le_trans h t.lock_min)

/-- Unlocked tokens never get re-locked. -/
theorem unlock_monotone (t : LockTerms) (a b : Nat) (h : a ≤ b) : unlocked t a ≤ unlocked t b := by
  unfold unlocked
  exact Nat.div_le_div_right (Nat.mul_le_mul_left _ (by omega))

/-- A stretch of days where none count unlocks nothing new, however long it is. -/
theorem nothing_unlocks_while_paused (t : LockTerms) (days pause : List BagDay) (h : t.lockDays ≤ days.length)
    (hp : ∀ d ∈ pause, d.counts = false) :
    unlocked t (goodDays t (days ++ pause)) = unlocked t (goodDays t days) := by
  have : pause.countP BagDay.counts = 0 := List.countP_eq_zero.mpr fun d hd => by simp [hp d hd]
  unfold goodDays; rw [List.drop_append_of_le_length h, List.countP_append, this]; rfl

/-- A bad price day unlocks nothing new, whether the team posted or not. -/
theorem bad_day_pauses (t : LockTerms) (days : List BagDay) (h : t.lockDays ≤ days.length) (posted : Bool) :
    unlocked t (goodDays t (days ++ [⟨false, posted⟩])) = unlocked t (goodDays t days) :=
  nothing_unlocks_while_paused t days _ h (by simp [BagDay.counts])

/-- While the team is behind on its check-ins, nothing new unlocks, whatever the price does. -/
theorem missed_check_in_pauses (t : LockTerms) (days : List BagDay) (h : t.lockDays ≤ days.length) (good : Bool) :
    unlocked t (goodDays t (days ++ [⟨good, false⟩])) = unlocked t (goodDays t days) :=
  nothing_unlocks_while_paused t days _ h (by simp [BagDay.counts])

/-- Once the lock is over, a day with a good price and an up-to-date team does count. -/
theorem good_day_counts (t : LockTerms) (days : List BagDay) (h : t.lockDays ≤ days.length) :
    goodDays t (days ++ [⟨true, true⟩]) = goodDays t days + 1 := by
  unfold goodDays; rw [List.drop_append_of_le_length h, List.countP_append]; rfl

/-- An honest team gets its whole bag once it has had enough good days. -/
theorem fully_unlocks (t : LockTerms) (g : Nat) (h : t.releaseDays ≤ g) : unlocked t g = t.bag := by
  have := t.release_min
  unfold unlocked; rw [Nat.min_eq_right h]; exact Nat.mul_div_cancel _ (by omega)

/-- Slow release: any `k` good days free at most `k` / 140 of the bag, plus one unit of rounding. -/
theorem release_is_slow (t : LockTerms) (g k : Nat) :
    unlocked t (g + k) ≤ unlocked t g + t.bag * k / 140 + 1 := by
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
  have h3 : t.bag * k / t.releaseDays ≤ t.bag * k / 140 := Nat.div_le_div_left hr (by omega)
  omega

/-- **Any seven days in a row unlock at most 5% of the bag,** plus one unit of rounding, whatever happened before. -/
theorem at_most_5_percent_a_week (t : LockTerms) (days week : List BagDay) (h : week.length ≤ 7) :
    unlocked t (goodDays t (days ++ week)) ≤ unlocked t (goodDays t days) + t.bag * 5 / 100 + 1 := by
  have h1 : goodDays t (days ++ week) ≤ goodDays t days + 7 := by
    unfold goodDays; rw [List.drop_append, List.countP_append]
    have a := List.countP_le_length (p := BagDay.counts) (l := week.drop (t.lockDays - days.length))
    rw [List.length_drop] at a; omega
  have h2 := unlock_monotone t _ _ h1
  have h3 := release_is_slow t (goodDays t days) 7
  omega

/-- The bag is at most 20% of the supply, so a week unlocks at most 1% of the supply. -/
theorem at_most_1_percent_of_supply_a_week (t : LockTerms) (days week : List BagDay) (h : week.length ≤ 7) :
    unlocked t (goodDays t (days ++ week)) ≤ unlocked t (goodDays t days) + t.supply / 100 + 1 := by
  have h1 := at_most_5_percent_a_week t days week h
  have h2 := t.bag_cap
  omega

/-- No team can have its whole bag before day 170. -/
theorem not_fully_unlocked_before_day_170 (t : LockTerms) (days : List BagDay) (hb : 0 < t.bag)
    (h : unlocked t (goodDays t days) = t.bag) : 170 ≤ days.length := by
  have hl := t.lock_min; have hr := t.release_min
  have h1 : t.bag * t.releaseDays ≤ t.bag * min (goodDays t days) t.releaseDays := by
    have := Nat.div_mul_le_self (t.bag * min (goodDays t days) t.releaseDays) t.releaseDays
    unfold unlocked at h; rw [h] at this; exact this
  have h2 := Nat.le_of_mul_le_mul_left h1 hb
  have h3 : goodDays t days ≤ days.length - t.lockDays := by
    unfold goodDays; rw [← List.length_drop]; exact List.countP_le_length
  omega

/-- The limits are reachable: on the shortest terms, a coin that is good every day releases exactly 5% in its first
week after the lock and everything by day 170. -/
example : let t : LockTerms := ⟨10_000_000, 1_400_000, 30, 140, by omega, by omega, by omega⟩
    [30, 37, 100, 169, 170].map (fun n => unlocked t (goodDays t (List.replicate n ⟨true, true⟩))) =
      [0, 70_000, 700_000, 1_390_000, 1_400_000] := by decide +kernel

end Launchpad

import Launchpad.Vault
/-! # Reading the price once a minute
Meteora can't run our code on every trade, so anyone may record the pool's price at any time.
A reading is a time in seconds and a price. Between two readings only the lower price counts, and
one gap adds at most 120 seconds. -/
namespace Launchpad

structure Reading where
  time : Nat
  price : Nat

/-- Seconds counted for the gap between two readings. -/
def credit (a b : Reading) : Nat := min (b.time - a.time) 120

/-- Seconds counted at or above the line. -/
def secondsAbove (line : Nat) : List Reading → Nat
  | a :: b :: rest => (if line ≤ min a.price b.price then credit a b else 0) + secondsAbove line (b :: rest)
  | _ => 0

/-- Seconds counted at any price. -/
def secondsCounted : List Reading → Nat
  | a :: b :: rest => credit a b + secondsCounted (b :: rest)
  | _ => 0

/-- No two neighbouring readings are both at or above the line. -/
def neverTwiceInARow (line : Nat) : List Reading → Prop
  | a :: b :: rest => (a.price < line ∨ b.price < line) ∧ neverTwiceInARow line (b :: rest)
  | _ => True

/-- Spikes count for nothing if someone records a normal price between them, however high they go. -/
theorem separated_spikes_count_nothing (line : Nat) (rs : List Reading) (h : neverTwiceInARow line rs) :
    secondsAbove line rs = 0 := by
  induction rs with
  | nil => rfl
  | cons a rest ih =>
    cases rest with
    | nil => rfl
    | cons b rest =>
      obtain ⟨h1, h2⟩ := h
      have hm : ¬ line ≤ min a.price b.price := by omega
      simp only [secondsAbove, hm, ite_false, Nat.zero_add]
      exact ih h2

/-- Readings in time order. -/
def ordered : List Reading → Prop
  | a :: b :: rest => a.time ≤ b.time ∧ ordered (b :: rest)
  | _ => True

/-- The time counted never exceeds the time that passed, so recording more often can't add time. -/
theorem counted_never_exceeds_elapsed (a : Reading) (rs : List Reading) (h : ordered (a :: rs)) :
    a.time + secondsCounted (a :: rs) ≤ ((a :: rs).getLast (List.cons_ne_nil _ _)).time := by
  induction rs generalizing a with
  | nil => simp [secondsCounted]
  | cons b rest ih =>
    obtain ⟨h1, h2⟩ := h
    have := ih b h2
    rw [List.getLast_cons (List.cons_ne_nil _ _)]
    simp only [secondsCounted, credit]
    omega

/-- An extra low reading, pushed in between two good ones, costs the team at most two minutes. -/
theorem one_dip_costs_at_most_two_minutes (line : Nat) (a dip b : Reading) (rest : List Reading) :
    secondsAbove line (a :: b :: rest) ≤ secondsAbove line (a :: dip :: b :: rest) + 120 := by
  simp only [secondsAbove, credit]
  split <;> omega

/-! ## Marks -/

/-- Fees are marked at the highest price read since they were last collected. -/
def markOf (atLastCollect : Nat) (since : List Nat) : Nat := since.foldl max atLastCollect

theorem mark_at_least_start (start : Nat) (ps : List Nat) : start ≤ markOf start ps := by
  induction ps generalizing start with
  | nil => exact Nat.le_refl _
  | cons p ps ih => exact Nat.le_trans (Nat.le_max_left start p) (ih (max start p))

/-- Nobody can get a mark below a price that was read, by waiting for a crash or pushing the price down. -/
theorem mark_never_below_a_reading (start : Nat) (ps : List Nat) (p : Nat) (h : p ∈ ps) :
    p ≤ markOf start ps := by
  induction ps generalizing start with
  | nil => cases h
  | cons q ps ih =>
    cases h with
    | head => exact Nat.le_trans (Nat.le_max_right start p) (mark_at_least_start _ ps)
    | tail _ h => exact ih (max start q) h

/-! ## One number per day -/

/-- The highest band where at least `need` seconds were spent at or above it. 0 means none. -/
def dayBand (above : Nat → Nat) (need : Nat) : Nat → Nat
  | 0 => 0
  | n + 1 => if need ≤ above (n + 1) then n + 1 else dayBand above need n

/-- That one number answers "was the day good?" for every line at once. -/
theorem day_band_answers_every_line (above : Nat → Nat) (need top line : Nat)
    (hdown : ∀ x y, x ≤ y → above y ≤ above x) (h1 : 1 ≤ line) (h2 : line ≤ top) :
    line ≤ dayBand above need top ↔ need ≤ above line := by
  induction top with
  | zero => omega
  | succ n ih =>
    unfold dayBand
    split
    · rename_i h
      have := hdown line (n + 1) h2
      constructor <;> intro <;> omega
    · rename_i h
      by_cases hl : line ≤ n
      · exact ih hl
      · have he : line = n + 1 := by omega
        subst he
        constructor
        · intro hle
          have : ∀ m, dayBand above need m ≤ m := by
            intro m; induction m with
            | zero => exact Nat.le_refl _
            | succ m im => unfold dayBand; split <;> omega
          have := this n; omega
        · intro hh; exact absurd hh h

/-! ## Bands
Meteora stores the square root of the price. Band `j` holds the roots `s` with `2^j ≤ s^16 < 2^(j+1)`, which is
8 bands per doubling of the price. -/

def inBand (s j : Nat) : Prop := 2 ^ j ≤ s ^ 16 ∧ s ^ 16 < 2 ^ (j + 1)

/-- Never stricter than 50%: a price of at least half the mark is at most 8 bands below it. -/
theorem half_price_always_passes (mark price m p : Nat) (hm : inBand mark m) (hp : inBand price p)
    (half : mark ^ 2 ≤ 2 * price ^ 2) : m ≤ p + 8 := by
  have h1 : (mark ^ 2) ^ 8 ≤ (2 * price ^ 2) ^ 8 := Nat.pow_le_pow_left half 8
  rw [Nat.mul_pow, ← Nat.pow_mul, ← Nat.pow_mul] at h1
  simp only [Nat.reduceMul] at h1
  have h2 : 2 ^ m < 2 ^ (p + 1 + 8) := by
    rw [Nat.pow_add 2 (p + 1) 8]
    have := hm.1; have := hp.2; omega
  have := (Nat.pow_lt_pow_iff_right (by decide : 1 < 2)).mp h2
  omega

/-- Never looser than about 46%: anything that passes satisfies `(price / mark)^8 > 1 / 2^9`. -/
theorem passing_price_is_above_46_percent (mark price m p : Nat) (hm : inBand mark m) (hp : inBand price p)
    (pass : m ≤ p + 8) : mark ^ 16 < 2 ^ 9 * price ^ 16 := by
  have h1 : 2 ^ (m + 1) ≤ 2 ^ (p + 9) := Nat.pow_le_pow_right (by decide) (by omega)
  rw [Nat.pow_add 2 p 9] at h1
  have := hm.2; have := hp.1; omega

/-- `(1 / 2^9)^(1/8)` is more than 45.8%. -/
theorem forty_six_percent : 458 ^ 8 * 2 ^ 9 < 1000 ^ 8 ∧ 1000 ^ 8 < 459 ^ 8 * 2 ^ 9 := by decide

/-- The 15 cut points the program compares against, for a root scaled to 128 bits. Each is the smallest
whole number in its band. -/
def cutPoints : List Nat := [
  177673977198940748734846910156470796723,
  185540276208459938995127072211809418385,
  193754846028835562878586879676558002649,
  202333105926173297125496651828617737975,
  211291157835811571604829080310840425938,
  220645816586670650115817656573116837916,
  230414641463747966403128794248390520517,
  240615969168004511545033772477625056928,
  251268948235510060089083770641341984635,
  262393574980454143267275523703833468728,
  274010731029490069825493413672447559406,
  286142222517866327586855861304318312415,
  298810821020918978684200823256618578891,
  312040306297756043528438546211487503611,
  325855510927366467338765757798166302660]

set_option exponentiation.threshold 3000 in
theorem cut_points_are_exact :
    ∀ k ∈ List.range 15, 2 ^ (16 * 127 + (k + 1)) ≤ cutPoints[k]! ^ 16 ∧
      (cutPoints[k]! - 1) ^ 16 < 2 ^ (16 * 127 + (k + 1)) := by decide +kernel

/-! ## Deciding a fee
The program looks at the finished days after a fee was earned. A day is good when its band is at most 8 below the
fee's band. A day nobody recorded has band 0 and is bad. The decision itself is the vault rule in `Vault.lean`. -/

def goodDay (dayBand mark : Nat) : Bool := 0 < dayBand && mark ≤ dayBand + 8

def decideFee (mark : Nat) (dayBands : List Nat) : Status :=
  ((Bucket.mk 0 1 0 0 0 .pending).run (dayBands.map fun d => if goodDay d mark then 1 else 0)).status

/-- Thirteen finished days are always enough, so no fee can wait forever. -/
theorem thirteen_days_always_decide (mark : Nat) (days : List Nat) (h : 13 ≤ days.length) :
    decideFee mark days ≠ .pending := by
  apply always_settles
  · decide
  · decide
  · simpa [Bucket.checksLeft] using h

/-- More days never change a decision, so it doesn't matter when someone settles. -/
theorem decision_is_final (mark : Nat) (days more : List Nat) (h : decideFee mark days ≠ .pending) :
    decideFee mark (days ++ more) = decideFee mark days := by
  unfold decideFee at *
  rw [List.map_append]
  show (List.foldl Bucket.tick _ (_ ++ _)).status = _
  rw [List.foldl_append]
  exact congrArg Bucket.status (settled_is_final _ _ h)

/-- If nobody records anything for five days, the fees go to holders. -/
theorem silence_pays_holders (mark : Nat) : decideFee mark [0, 0, 0, 0, 0] = .holders := by
  simp [decideFee, goodDay, Bucket.run, Bucket.tick, passes]

/-! ## Where the money is -/

/-- Pending fees, and what is owed to the team, holders and platform. -/
structure Ledger where
  pending : Nat
  team : Nat
  holders : Nat
  platform : Nat

def Ledger.total (l : Ledger) : Nat := l.pending + l.team + l.holders + l.platform

inductive Move
  | collect (received : Nat)
  | toTeam (amount : Nat)
  | toHolders (amount : Nat)

/-- A move that asks for more than is pending changes nothing. -/
def Ledger.step (l : Ledger) : Move → Ledger
  | .collect r => { l with pending := l.pending + (r - r / 6), platform := l.platform + r / 6 }
  | .toTeam x => if x ≤ l.pending then { l with pending := l.pending - x, team := l.team + x } else l
  | .toHolders x => if x ≤ l.pending then { l with pending := l.pending - x, holders := l.holders + x } else l

def collected : List Move → Nat
  | [] => 0
  | .collect r :: ms => r + collected ms
  | _ :: ms => collected ms

/-- Every lamport collected is in exactly one place, after any sequence of moves. -/
theorem no_lamport_lost_or_created (l : Ledger) (ms : List Move) :
    (ms.foldl Ledger.step l).total = l.total + collected ms := by
  induction ms generalizing l with
  | nil => rfl
  | cons m ms ih =>
    rw [List.foldl_cons, ih]
    cases m with
    | collect r => simp only [Ledger.step, Ledger.total, collected]; omega
    | toTeam x => simp only [Ledger.step, collected]; split <;> simp only [Ledger.total] <;> omega
    | toHolders x => simp only [Ledger.step, collected]; split <;> simp only [Ledger.total] <;> omega

end Launchpad

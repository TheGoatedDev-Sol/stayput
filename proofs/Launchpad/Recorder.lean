import Launchpad.Vault
/-! # Reading the price once a minute
Meteora can't run our code on every trade, so anyone may record the pool's price at any time.
Time is cut into fixed two-minute slots. A slot counts at the lowest price anyone recorded in it.
A slot nobody recorded counts for nothing. -/
namespace Launchpad

/-- The prices recorded in one two-minute slot. -/
abbrev Slot := List Nat

/-- A slot is good when someone recorded it and every reading was at or above the line. -/
def slotGood (line : Nat) (s : Slot) : Bool := !s.isEmpty && s.all (line ≤ ·)

/-- How many slots of the day were good. -/
def goodSlots (line : Nat) (day : List Slot) : Nat := day.countP (slotGood line)

/-- One honest reading below the line spoils its slot, whatever else was recorded in it. -/
theorem one_honest_reading_is_enough (line p : Nat) (s : Slot) (h : p ∈ s) (low : p < line) :
    slotGood line s = false := by
  cases hb : slotGood line s with
  | false => rfl
  | true =>
    simp only [slotGood, Bool.and_eq_true, List.all_eq_true, decide_eq_true_eq] at hb
    have := hb.2 p h; omega

/-- If every slot has one reading that saw a price below the line, the day has no good slots at all.
It doesn't matter how many spikes there are, how high they go or how they are timed. What this can't
rule out is a cheater holding the price up at the very moment every honest reading lands. -/
theorem spikes_count_nothing (line : Nat) (day : List Slot) (honest : ∀ s ∈ day, ∃ p ∈ s, p < line) :
    goodSlots line day = 0 := by
  unfold goodSlots
  rw [List.countP_eq_zero]
  intro s hs
  obtain ⟨p, hp, hl⟩ := honest s hs
  simp [one_honest_reading_is_enough line p s hp hl]

/-- A day never counts more than its own slots, however often people record. -/
theorem never_more_than_the_day (line : Nat) (day : List Slot) : goodSlots line day ≤ day.length :=
  List.countP_le_length

/-- One bad reading, wherever it is pushed in, costs the team at most one slot. -/
theorem one_dip_costs_at_most_one_slot (line dip : Nat) (before after : List Slot) (s : Slot) :
    goodSlots line (before ++ s :: after) ≤ goodSlots line (before ++ (dip :: s) :: after) + 1 := by
  unfold goodSlots
  simp only [List.countP_append, List.countP_cons]
  split <;> split <;> omega

/-! ## Marks
A slot's own price is its lowest reading. Fees are marked at the second-highest slot price since the last
collection, so no single slot can decide it. The slot still in progress doesn't count yet. -/

/-- Keeps the highest and second-highest slot, exactly as the program does. -/
def topTwo (t : Nat × Nat) (low : Nat) : Nat × Nat :=
  if t.1 ≤ low then (low, t.1) else (t.1, max t.2 low)

/-- With fewer than two slots this gives 0. The program keeps the last mark instead. -/
def markOf (lows : List Nat) : Nat := (lows.foldl topTwo (0, 0)).2

theorem top_two_counts (v : Nat) (lows : List Nat) : ∀ (t : Nat × Nat) (c : Nat),
    (v ≤ t.1 ↔ 1 ≤ c) → (v ≤ t.2 ↔ 2 ≤ c) →
    (v ≤ (lows.foldl topTwo t).2 ↔ 2 ≤ c + lows.countP (v ≤ ·)) := by
  induction lows with
  | nil => intro t c _ h2; simpa using h2
  | cons low lows ih =>
    intro t c h1 h2
    rw [List.foldl_cons, List.countP_cons]
    have key := ih (topTwo t low) (c + if v ≤ low then 1 else 0)
      (by unfold topTwo; split <;> split <;> simp only <;> omega)
      (by unfold topTwo; split <;> split <;> simp only <;> omega)
    rw [key]
    simp only [decide_eq_true_eq]
    omega

/-- The mark is at least `v` exactly when at least two slots were. -/
theorem mark_needs_two_slots (v : Nat) (hv : 0 < v) (lows : List Nat) :
    v ≤ markOf lows ↔ 2 ≤ lows.countP (v ≤ ·) := by
  have := top_two_counts v lows (0, 0) 0 (by simp only; omega) (by simp only; omega)
  simpa [markOf] using this

/-- One faked, blocked or missed slot can't raise the mark above what the other slots reached. -/
theorem one_slot_cannot_raise_the_mark (top fake : Nat) (before after : List Nat)
    (normal : ∀ p ∈ before ++ after, p ≤ top) : markOf (before ++ fake :: after) ≤ top := by
  apply Nat.le_of_not_lt
  intro h
  have h2 := (mark_needs_two_slots (top + 1) (by omega) _).mp h
  have zero : ∀ l : List Nat, (∀ p ∈ l, p ≤ top) → l.countP (top + 1 ≤ ·) = 0 := by
    intro l hl
    rw [List.countP_eq_zero]
    intro p hp
    have := hl p hp
    simp only [decide_eq_true_eq]; omega
  have hb := zero before fun p hp => normal p (List.mem_append_left _ hp)
  have ha := zero after fun p hp => normal p (List.mem_append_right _ hp)
  simp only [List.countP_append, List.countP_cons, hb, ha] at h2
  split at h2 <;> omega

/-- To push the mark below `price`, all but one of the slots since the last collection must be below it.
A collection normally needs 30 recorded slots, so that is at least 29 of them. (After a whole day it can be fewer,
but only if almost nobody was recording.) One trade can cover two neighbouring slots. -/
theorem lowering_the_mark_takes_all_but_one (price : Nat) (hp : 0 < price) (lows : List Nat)
    (h : markOf lows < price) : lows.length ≤ lows.countP (· < price) + 1 := by
  have h1 : ¬ 2 ≤ lows.countP (price ≤ ·) := fun h2 => by
    have := (mark_needs_two_slots price hp lows).mpr h2; omega
  have h3 := List.length_eq_countP_add_countP (price ≤ ·) (l := lows)
  have h4 : lows.countP (fun a => decide ¬ (decide (price ≤ a) = true)) = lows.countP (· < price) := by
    congr 1; funext a; simp
  omega

/-! ## One number per day -/

/-- The highest band where at least `need` slots were at or above it. 0 means none. -/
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

/-- More days never change a decision. The program remembers 1,024 days, so settling later than that is
different: fees that old go to holders. That limit is in the program, not in this model. -/
theorem decision_is_final (mark : Nat) (days more : List Nat) (h : decideFee mark days ≠ .pending) :
    decideFee mark (days ++ more) = decideFee mark days := by
  unfold decideFee at *
  rw [List.map_append]
  show (List.foldl Bucket.tick _ (_ ++ _)).status = _
  rw [List.foldl_append]
  exact congrArg Bucket.status (settled_is_final _ _ h)

/-- Five days with too few readings send the fees to holders. -/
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

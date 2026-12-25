/-! # Locked-fee vault
Each deposit is a bucket: an amount, the price when it was earned (`mark`), days left
before its first check, failed checks so far, and good days since the last failure. One `tick` is one day. -/
namespace Launchpad

inductive Status | pending | team | holders
deriving DecidableEq, Repr

structure Bucket where
  amount : Nat
  mark : Nat
  wait : Nat
  strikes : Nat
  /-- Good days in a row since the last strike. -/
  good : Nat
  status : Status
deriving DecidableEq, Repr

/-- A check passes when the day's price is at least half the mark. -/
def passes (price mark : Nat) : Prop := mark ≤ 2 * price
instance (p m : Nat) : Decidable (passes p m) := by unfold passes; infer_instance

/-- A bucket with no strikes is paid on its first good day. After any strike it needs three good
days in a row. Five strikes send it to holders. -/
def Bucket.tick (b : Bucket) (price : Nat) : Bucket :=
  match b.status with
  | .pending =>
    if b.wait > 0 then { b with wait := b.wait - 1 }
    else if passes price b.mark then
      if b.strikes = 0 ∨ b.good ≥ 2 then { b with status := .team }
      else { b with good := b.good + 1 }
    else if b.strikes ≥ 4 then { b with strikes := b.strikes + 1, good := 0, status := .holders }
    else { b with strikes := b.strikes + 1, good := 0 }
  | _ => b

def Bucket.run (b : Bucket) (prices : List Nat) : Bucket := prices.foldl Bucket.tick b

/-- Missed updates: whatever is still pending goes to holders. -/
def Bucket.abandon (b : Bucket) : Bucket :=
  match b.status with
  | .pending => { b with status := .holders }
  | _ => b

theorem tick_amount (b : Bucket) (p : Nat) : (b.tick p).amount = b.amount := by
  unfold Bucket.tick; repeat' split
  all_goals rfl

theorem abandon_amount (b : Bucket) : b.abandon.amount = b.amount := by
  unfold Bucket.abandon; split <;> rfl

/-- Once settled, no later price can change who was paid. -/
theorem settled_is_final (b : Bucket) (ps : List Nat) (h : b.status ≠ .pending) :
    b.run ps = b := by
  induction ps with
  | nil => rfl
  | cons p ps ih =>
    have : b.tick p = b := by
      unfold Bucket.tick; split
      · contradiction
      · rfl
    unfold Bucket.run at *
    rw [List.foldl_cons, this]; exact ih

/-- Abandoning can never pay the team, and never takes back money already paid. -/
theorem abandon_pays_holders (b : Bucket) (h : b.status = .pending) :
    b.abandon.status = .holders := by unfold Bucket.abandon; rw [h]
theorem abandon_keeps_settled (b : Bucket) (h : b.status ≠ .pending) : b.abandon = b := by
  unfold Bucket.abandon; split
  · contradiction
  · rfl

/-- Most checks a bucket can still need. -/
def Bucket.checksLeft (b : Bucket) : Nat :=
  if b.strikes = 0 then 13 else 3 * (5 - b.strikes) - b.good

/-- Money cannot get stuck: every bucket settles within its wait plus `checksLeft`. -/
theorem always_settles (ps : List Nat) : ∀ b : Bucket, b.strikes < 5 → b.good ≤ 2 →
    b.wait + b.checksLeft ≤ ps.length → (b.run ps).status ≠ .pending := by
  induction ps with
  | nil =>
    intro b hs hg hl
    simp only [Bucket.checksLeft, List.length_nil] at hl
    split at hl <;> omega
  | cons p ps ih =>
    intro b hs hg hl
    by_cases hb : b.status = .pending
    · show ((b.tick p).run ps).status ≠ .pending
      simp only [Bucket.checksLeft, List.length_cons] at hl
      unfold Bucket.tick; rw [hb]; simp only
      by_cases hw : b.wait > 0
      · rw [ite_eq_left hw]
        apply ih <;> simp only [Bucket.checksLeft] <;> (try split at hl) <;> (try split) <;> omega
      · rw [ite_eq_right hw]
        by_cases hp : passes p b.mark
        · rw [ite_eq_left hp]
          by_cases hr : b.strikes = 0 ∨ b.good ≥ 2
          · rw [ite_eq_left hr, settled_is_final _ _ (by simp)]; simp
          · rw [ite_eq_right hr]
            apply ih <;> simp only [Bucket.checksLeft] <;> (try split at hl) <;> (try split) <;> omega
        · rw [ite_eq_right hp]
          by_cases h4 : b.strikes ≥ 4
          · rw [ite_eq_left h4, settled_is_final _ _ (by simp)]; simp
          · rw [ite_eq_right h4]
            apply ih <;> simp only [Bucket.checksLeft] <;> (try split at hl) <;> (try split) <;> omega
    · rw [settled_is_final _ _ hb]; exact hb

/-- Main rug result: if the price stays below half the mark, holders are paid on the fifth check. -/
theorem lasting_crash_pays_holders (ps : List Nat) : ∀ b : Bucket, b.status = .pending →
    b.strikes < 5 → b.wait + (5 - b.strikes) ≤ ps.length →
    (∀ p ∈ ps, ¬ passes p b.mark) → (b.run ps).status = .holders := by
  induction ps with
  | nil => intro b _ hs hl _; simp only [List.length_nil] at hl; omega
  | cons p ps ih =>
    intro b hb hs hl hp
    have hnp := hp p (List.mem_cons_self ..)
    have hrest : ∀ q ∈ ps, ¬ passes q b.mark := fun q hq => hp q (List.mem_cons_of_mem _ hq)
    simp only [List.length_cons] at hl
    show ((b.tick p).run ps).status = .holders
    unfold Bucket.tick; rw [hb]; simp only
    by_cases hw : b.wait > 0
    · rw [ite_eq_left hw]
      exact ih _ rfl hs (by simp only; omega) hrest
    · rw [ite_eq_right hw, ite_eq_right hnp]
      by_cases h4 : b.strikes ≥ 4
      · rw [ite_eq_left h4, settled_is_final _ _ (by simp)]
      · rw [ite_eq_right h4]
        exact ih _ rfl (by simp only; omega) (by simp only; omega) hrest

/-- Honest-team result: a coin that holds up is paid at its first check. -/
theorem healthy_coin_pays_first_check (b : Bucket) (p : Nat) (h0 : b.status = .pending)
    (hw : b.wait = 0) (hs : b.strikes = 0) (hp : passes p b.mark) : (b.tick p).status = .team := by
  unfold Bucket.tick; rw [h0]; simp [hw, hp, hs]

/-- Second chance: after any strikes, three good days in a row pay the team. -/
theorem three_good_days_pay_team (b : Bucket) (p q r : Nat) (h0 : b.status = .pending)
    (hw : b.wait = 0) (hp : passes p b.mark) (hq : passes q b.mark) (hr : passes r b.mark) :
    (b.run [p, q, r]).status = .team := by
  obtain ⟨a, m, w, s, g, st⟩ := b
  simp only at h0 hw hp hq hr
  subst h0 hw
  by_cases hs : s = 0 ∨ 2 ≤ g
  · have : (Bucket.mk a m 0 s g .pending).tick p = ⟨a, m, 0, s, g, .team⟩ := by
      simp [Bucket.tick, hp, hs]
    show ((((Bucket.mk a m 0 s g .pending).tick p).tick q).tick r).status = .team
    rw [this]; rfl
  · have h1 : (Bucket.mk a m 0 s g .pending).tick p = ⟨a, m, 0, s, g + 1, .pending⟩ := by
      simp [Bucket.tick, hp, hs]
    show ((((Bucket.mk a m 0 s g .pending).tick p).tick q).tick r).status = .team
    rw [h1]
    by_cases h2 : 2 ≤ g + 1
    · have : (Bucket.mk a m 0 s (g + 1) .pending).tick q = ⟨a, m, 0, s, g + 1, .team⟩ := by
        simp [Bucket.tick, hq, h2]
      rw [this]; rfl
    · have : (Bucket.mk a m 0 s (g + 1) .pending).tick q = ⟨a, m, 0, s, g + 2, .pending⟩ := by
        have : ¬ s = 0 := fun h => hs (Or.inl h)
        simp [Bucket.tick, hq, h2, this]
      rw [this]; simp [Bucket.tick, hr]

/-- The daily half (first check on day 1) is always settled by day 13. -/
theorem daily_half_settles_by_day_13 (amount mark : Nat) (ps : List Nat) (h : 13 ≤ ps.length) :
    ((Bucket.mk amount mark 0 0 0 .pending).run ps).status ≠ .pending :=
  always_settles ps _ (by simp) (by simp) (by simp [Bucket.checksLeft]; omega)

/-- The held half (first check on day 7) is always settled by day 19. -/
theorem held_half_settles_by_day_19 (amount mark : Nat) (ps : List Nat) (h : 19 ≤ ps.length) :
    ((Bucket.mk amount mark 6 0 0 .pending).run ps).status ≠ .pending :=
  always_settles ps _ (by simp) (by simp) (by simp [Bucket.checksLeft]; omega)

/-! ## Whole vault -/

def sumIf (s : Status) : List Bucket → Nat
  | [] => 0
  | b :: bs => (if b.status = s then b.amount else 0) + sumIf s bs

inductive Op
  | deposit (amount mark wait : Nat)
  | tick (price : Nat)
  | abandon

structure Vault where
  received : Nat
  buckets : List Bucket

def Vault.empty : Vault := ⟨0, []⟩

def Vault.step (v : Vault) : Op → Vault
  | .deposit a m w => ⟨v.received + a, ⟨a, m, w, 0, 0, .pending⟩ :: v.buckets⟩
  | .tick p => ⟨v.received, v.buckets.map (·.tick p)⟩
  | .abandon => ⟨v.received, v.buckets.map Bucket.abandon⟩

def total (bs : List Bucket) : Nat := sumIf .pending bs + sumIf .team bs + sumIf .holders bs

theorem total_cons (b : Bucket) (bs : List Bucket) : total (b :: bs) = b.amount + total bs := by
  simp only [total, sumIf]
  cases h : b.status <;> simp <;> omega

theorem total_map (f : Bucket → Bucket) (hf : ∀ b, (f b).amount = b.amount) (bs : List Bucket) :
    total (bs.map f) = total bs := by
  induction bs with
  | nil => rfl
  | cons b bs ih => rw [List.map_cons, total_cons, total_cons, hf, ih]

/-- Solvency: after any sequence of deposits, days and missed updates,
money in = still locked + paid to team + paid to holders. -/
theorem vault_solvent (ops : List Op) :
    let v := ops.foldl Vault.step Vault.empty
    v.received = sumIf .pending v.buckets + sumIf .team v.buckets + sumIf .holders v.buckets := by
  suffices ∀ v : Vault, v.received = total v.buckets →
      (ops.foldl Vault.step v).received = total (ops.foldl Vault.step v).buckets from
    this Vault.empty rfl
  induction ops with
  | nil => intro v h; exact h
  | cons o ops ih =>
    intro v h
    apply ih
    cases o with
    | deposit a m w => show v.received + a = total (_ :: _); rw [total_cons, h]; simp only; omega
    | tick p => show v.received = total (v.buckets.map _); rw [total_map _ (tick_amount · p)]; exact h
    | abandon => show v.received = total (v.buckets.map _); rw [total_map _ abandon_amount]; exact h

end Launchpad

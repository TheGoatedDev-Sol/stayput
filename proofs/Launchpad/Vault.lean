/-! # Locked-fee vault
Each deposit is a bucket: an amount, the price when it was earned (`mark`), days left
before its first check, and failed checks so far. One `tick` is one day. -/
namespace Launchpad

inductive Status | pending | team | holders
deriving DecidableEq, Repr

structure Bucket where
  amount : Nat
  mark : Nat
  wait : Nat
  strikes : Nat
  status : Status
deriving DecidableEq, Repr

/-- A check passes when the day's average price is at least half the mark. -/
def passes (price mark : Nat) : Prop := mark ≤ 2 * price
instance (p m : Nat) : Decidable (passes p m) := by unfold passes; infer_instance

def Bucket.tick (b : Bucket) (price : Nat) : Bucket :=
  match b.status with
  | .pending =>
    if b.wait > 0 then { b with wait := b.wait - 1 }
    else if passes price b.mark then { b with status := .team }
    else if b.strikes + 1 ≥ 5 then { b with strikes := b.strikes + 1, status := .holders }
    else { b with strikes := b.strikes + 1 }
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

/-- Money cannot get stuck: every bucket settles within its wait plus five checks. -/
theorem always_settles (ps : List Nat) : ∀ b : Bucket, b.strikes < 5 →
    b.wait + (5 - b.strikes) ≤ ps.length → (b.run ps).status ≠ .pending := by
  induction ps with
  | nil => intro b hs hl; simp at hl; omega
  | cons p ps ih =>
    intro b hs hl
    by_cases hb : b.status = .pending
    · show ((b.tick p).run ps).status ≠ .pending
      simp only [List.length_cons] at hl
      unfold Bucket.tick; rw [hb]; simp only
      split
      · apply ih <;> simp only <;> omega
      · split
        · rw [settled_is_final _ _ (by simp)]; simp
        · split
          · rw [settled_is_final _ _ (by simp)]; simp
          · apply ih <;> simp only <;> omega
    · rw [settled_is_final _ _ hb]; exact hb

/-- If the price stays below half the mark, the team is never paid. -/
theorem crash_never_pays_team (ps : List Nat) : ∀ b : Bucket, b.status ≠ .team →
    (∀ p ∈ ps, ¬ passes p b.mark) → (b.run ps).status ≠ .team := by
  induction ps with
  | nil => intro b h _; exact h
  | cons p ps ih =>
    intro b h hp
    have hnp := hp p (List.mem_cons_self ..)
    have hrest : ∀ q ∈ ps, ¬ passes q b.mark := fun q hq => hp q (List.mem_cons_of_mem _ hq)
    show ((b.tick p).run ps).status ≠ .team
    unfold Bucket.tick
    split
    · repeat' split
      · exact ih _ (by simp_all) hrest
      · exact ih _ (by simp) hrest
      · exact ih _ (by simp_all) hrest
    · exact ih _ h hrest

/-- Main rug result: a crash that lasts through the checks pays holders. -/
theorem lasting_crash_pays_holders (b : Bucket) (ps : List Nat)
    (h0 : b.status = .pending) (hs : b.strikes = 0) (hl : b.wait + 5 ≤ ps.length)
    (hp : ∀ p ∈ ps, ¬ passes p b.mark) : (b.run ps).status = .holders := by
  have h1 := always_settles ps b (by omega) (by omega)
  have h2 := crash_never_pays_team ps b (by simp [h0]) hp
  cases h : (b.run ps).status <;> simp_all

/-- Honest-team result: a passing check pays the team that day, after any earlier strikes. -/
theorem recovery_pays_team (b : Bucket) (p : Nat) (h0 : b.status = .pending)
    (hw : b.wait = 0) (hp : passes p b.mark) : (b.tick p).status = .team := by
  unfold Bucket.tick; rw [h0]; simp [hw, hp]

/-- The daily half (first check on day 1) is always settled by day 5. -/
theorem daily_half_settles_by_day_5 (amount mark : Nat) (ps : List Nat) (h : 5 ≤ ps.length) :
    ((Bucket.mk amount mark 0 0 .pending).run ps).status ≠ .pending :=
  always_settles ps _ (by simp) (by simp only; omega)

/-- The held half (first check on day 7) is always settled by day 11. -/
theorem held_half_settles_by_day_11 (amount mark : Nat) (ps : List Nat) (h : 11 ≤ ps.length) :
    ((Bucket.mk amount mark 6 0 .pending).run ps).status ≠ .pending :=
  always_settles ps _ (by simp) (by simp only; omega)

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
  | .deposit a m w => ⟨v.received + a, ⟨a, m, w, 0, .pending⟩ :: v.buckets⟩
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

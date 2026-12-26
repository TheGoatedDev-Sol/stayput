/-! # The holder vault
Coins earn while they sit in the vault, and their owner can take them out at any time. When fees go to holders, each
holder's share is coins × seconds in the vault.

Coins bought in the opening window count from the start. Coins put in later are held separately, one seat per deposit, and
start counting after a waiting time. Then their full time counts. The wait is longer than it takes to decide a fee, so
as long as fees are collected, decided and shared each day, nobody can join after a crash to get that day's fees.

Paying every holder one by one would be impossible on-chain, so the vault keeps two running totals and works out a
holder's share when they next do something. These proofs cover any number of holders and any order of moves, honest or
not. They are about this model. The Solana program is separate code and has to be checked against it. -/
namespace Launchpad.HolderVault

/-- Shares are kept in units of 1 / 2^80 lamport, so rounding costs next to nothing. -/
def scale : Nat := 2 ^ 80

/-- Fixed rules: how long new coins wait, and the least coins and coin-seconds fees can be shared over. -/
structure Rules where
  wait : Nat
  leastCoins : Nat
  leastWeight : Nat

/-- One deposit. `since` is the second it arrived, counted from when trading opened. -/
structure Seat where
  owner : Nat
  coins : Nat
  since : Nat
  counted : Bool
  seen0 : Nat
  seen1 : Nat
  owed : Nat
deriving DecidableEq, Repr

/-- `coins` and `sol` are what the vault's accounts hold. `waiting` is SOL for holders that isn't shared yet. -/
structure Vault where
  now : Nat
  coins : Nat
  counted : Nat
  start : Nat
  index0 : Nat
  index1 : Nat
  waiting : Nat
  sol : Nat
  /-- All the SOL that ever arrived and that was ever paid. Only used in the proofs. -/
  arrived : Nat
  paid : Nat
  seats : List Seat
deriving Repr

def total : List (Nat × Nat) → Nat
  | [] => 0
  | b :: l => b.2 + total l

/-- The vault when trading opens: every opening buyer already has a seat. The list has (owner, coins). -/
def opening (buyers : List (Nat × Nat)) : Vault :=
  ⟨0, total buyers, total buyers, 0, 0, 0, 0, 0, 0, 0, buyers.map fun b => ⟨b.1, b.2, 0, true, 0, 0, 0⟩⟩

/-- Coins × seconds in the vault. Coins still waiting have none yet. -/
def Seat.weight (s : Seat) (now : Nat) : Nat := if s.counted then s.coins * (now - s.since) else 0
def Vault.weight (v : Vault) : Nat := v.counted * v.now - v.start

/-- What a seat has earned since it was last worked out, in units of 1 / 2^80 lamport. -/
def earned (v : Vault) (s : Seat) : Int :=
  if s.counted then s.coins * (((v.index1 : Int) - s.seen1) - s.since * ((v.index0 : Int) - s.seen0)) else 0

def settleUp (v : Vault) (s : Seat) : Seat :=
  { s with owed := s.owed + (earned v s).toNat / scale, seen0 := v.index0, seen1 := v.index1 }

def put (s' : Seat) : List Seat → Nat → List Seat
  | [], _ => []
  | _ :: l, 0 => s' :: l
  | s :: l, i + 1 => s :: put s' l i

inductive Move
  /-- Time passes. -/
  | wait (seconds : Nat)
  /-- Someone puts coins in. They get a new seat that doesn't count yet. -/
  | putIn (who amount : Nat)
  /-- Anyone may start a seat counting once it has waited long enough. -/
  | activate (seat : Nat)
  | takeOut (who seat amount : Nat)
  /-- A team loses fees. -/
  | feesArrive (lamports : Nat)
  /-- Anyone may share out the SOL that is waiting. -/
  | shareOut
  /-- Pays a seat's owner. Anyone may trigger it. -/
  | claim (seat : Nat)
deriving Repr

/-- A move that isn't allowed changes nothing. In the program it fails. -/
def step (r : Rules) (v : Vault) : Move → Vault
  | .wait t => { v with now := v.now + t }
  | .putIn who x =>
    { v with coins := v.coins + x, seats := v.seats ++ [⟨who, x, v.now, false, v.index0, v.index1, 0⟩] }
  | .activate i =>
    match v.seats[i]? with
    | none => v
    | some s =>
      if s.counted = false ∧ s.since + r.wait ≤ v.now then
        { v with counted := v.counted + s.coins, start := v.start + s.coins * s.since,
                 seats := put { s with counted := true, seen0 := v.index0, seen1 := v.index1 } v.seats i }
      else v
  | .takeOut who i x =>
    match v.seats[i]? with
    | none => v
    | some s =>
      if who = s.owner ∧ x ≤ s.coins then
        let s := settleUp v s
        { v with coins := v.coins - x,
                 counted := if s.counted then v.counted - x else v.counted,
                 start := if s.counted then v.start - x * s.since else v.start,
                 seats := put { s with coins := s.coins - x } v.seats i }
      else v
  | .feesArrive p => { v with waiting := v.waiting + p, arrived := v.arrived + p }
  | .shareOut =>
    if r.leastCoins ≤ v.counted ∧ 0 < r.leastWeight ∧ r.leastWeight ≤ v.weight then
      let a := v.waiting * scale / v.weight
      { v with index0 := v.index0 + a, index1 := v.index1 + a * v.now, waiting := 0, sol := v.sol + v.waiting }
    else v
  | .claim i =>
    match v.seats[i]? with
    | none => v
    | some s =>
      let s := settleUp v s
      { v with sol := v.sol - s.owed, paid := v.paid + s.owed, seats := put { s with owed := 0 } v.seats i }

def run (r : Rules) (v : Vault) (ms : List Move) : Vault := ms.foldl (step r) v

/-! ## Sums over all seats -/

def sumOf (f : Seat → Int) : List Seat → Int
  | [] => 0
  | s :: l => f s + sumOf f l

theorem sum_put (f : Seat → Int) (s s' : Seat) (l : List Seat) (i : Nat) (h : l[i]? = some s) :
    sumOf f (put s' l i) = sumOf f l - f s + f s' := by
  induction l generalizing i with
  | nil => simp at h
  | cons a l ih =>
    cases i with
    | zero => simp at h; subst h; simp only [put, sumOf]; omega
    | succ i => simp at h; simp only [put, sumOf, ih i h]; omega

theorem sum_append (f : Seat → Int) (l m : List Seat) : sumOf f (l ++ m) = sumOf f l + sumOf f m := by
  induction l with
  | nil => simp [sumOf]
  | cons a l ih => simp only [List.cons_append, sumOf, ih]; omega

theorem mem_put (s' : Seat) (l : List Seat) (i : Nat) (m : Seat) (h : m ∈ put s' l i) : m = s' ∨ m ∈ l := by
  induction l generalizing i with
  | nil => simp [put] at h
  | cons a l ih =>
    cases i with
    | zero =>
      rcases List.mem_cons.mp h with h | h
      · exact .inl h
      · exact .inr (List.mem_cons_of_mem _ h)
    | succ i =>
      rcases List.mem_cons.mp h with h | h
      · exact .inr (h ▸ List.mem_cons_self ..)
      · exact (ih i h).imp id (List.mem_cons_of_mem _)

theorem put_other (s' : Seat) (l : List Seat) (i j : Nat) (h : j ≠ i) : (put s' l i)[j]? = l[j]? := by
  induction l generalizing i j with
  | nil => simp [put]
  | cons a l ih =>
    cases i with
    | zero => cases j with
      | zero => omega
      | succ j => simp [put]
    | succ i => cases j with
      | zero => simp [put]
      | succ j => simp only [put, List.getElem?_cons_succ]; exact ih i j (by omega)

theorem put_same (s s' : Seat) (l : List Seat) (i : Nat) (h : l[i]? = some s) : (put s' l i)[i]? = some s' := by
  induction l generalizing i with
  | nil => simp at h
  | cons a l ih =>
    cases i with
    | zero => simp [put]
    | succ i => simp at h; simpa [put] using ih i h

theorem sum_nonneg (f : Seat → Int) (l : List Seat) (h : ∀ s ∈ l, 0 ≤ f s) : 0 ≤ sumOf f l := by
  induction l with
  | nil => simp [sumOf]
  | cons a l ih =>
    have h1 := h a (List.mem_cons_self ..)
    have h2 := ih fun s hs => h s (List.mem_cons_of_mem _ hs)
    simp only [sumOf]; omega

theorem one_le_sum (f : Seat → Int) (l : List Seat) (h : ∀ s ∈ l, 0 ≤ f s) (s : Seat) (hs : s ∈ l) :
    f s ≤ sumOf f l := by
  induction l with
  | nil => cases hs
  | cons a l ih =>
    have h1 := h a (List.mem_cons_self ..)
    have h2 := sum_nonneg f l fun s hs => h s (List.mem_cons_of_mem _ hs)
    simp only [sumOf]
    cases hs with
    | head => omega
    | tail _ hs => have := ih (fun s hs => h s (List.mem_cons_of_mem _ hs)) hs; omega

theorem sum_congr (f g : Seat → Int) (l : List Seat) (h : ∀ s ∈ l, f s = g s) : sumOf f l = sumOf g l := by
  induction l with
  | nil => rfl
  | cons a l ih =>
    simp only [sumOf, h a (List.mem_cons_self ..), ih fun s hs => h s (List.mem_cons_of_mem _ hs)]

/-! ## What is always true -/

/-- What the vault owes a seat, worked out or not, in units of 1 / 2^80 lamport. -/
def due (v : Vault) (s : Seat) : Int := earned v s + scale * s.owed

def countedCoins (s : Seat) : Int := if s.counted then s.coins else 0
def countedStart (s : Seat) : Int := if s.counted then s.coins * s.since else 0

structure Sound (v : Vault) : Prop where
  coins : (v.coins : Int) = sumOf (fun s => s.coins) v.seats
  counted : (v.counted : Int) = sumOf countedCoins v.seats
  start : (v.start : Int) = sumOf countedStart v.seats
  /-- No coin arrived in the future. -/
  age : ∀ s ∈ v.seats, s.since ≤ v.now
  fair : ∀ s ∈ v.seats, 0 ≤ earned v s
  /-- Everything the vault owes is covered by SOL it holds. -/
  sol : sumOf (due v) v.seats ≤ scale * v.sol
  /-- Every lamport that arrived is waiting, in the vault, or paid. -/
  money : v.arrived = v.waiting + v.sol + v.paid

theorem opening_sound (buyers : List (Nat × Nat)) : Sound (opening buyers) := by
  have h : ∀ l : List (Nat × Nat), (total l : Int) = sumOf (fun s => s.coins) (l.map fun b => ⟨b.1, b.2, 0, true, 0, 0, 0⟩) ∧
      (total l : Int) = sumOf countedCoins (l.map fun b => ⟨b.1, b.2, 0, true, 0, 0, 0⟩) ∧
      0 = sumOf countedStart (l.map fun b => ⟨b.1, b.2, 0, true, 0, 0, 0⟩) := by
    intro l; induction l with
    | nil => simp [total, sumOf]
    | cons b l ih => simp only [total, List.map_cons, sumOf, countedCoins, countedStart, ite_true] at ih ⊢; push_cast; omega
  have hz : ∀ s ∈ (opening buyers).seats, earned (opening buyers) s = 0 ∧ due (opening buyers) s = 0 ∧ s.since = 0 := by
    intro s hs; simp only [opening, List.mem_map] at hs; obtain ⟨b, _, rfl⟩ := hs
    simp [earned, due, opening]
  refine ⟨(h buyers).1, (h buyers).2.1, (h buyers).2.2, fun s hs => by have := (hz s hs).2.2; omega, fun s hs => by have := (hz s hs).1; omega, ?_, rfl⟩
  have : sumOf (due (opening buyers)) (opening buyers).seats = sumOf (fun _ => 0) (opening buyers).seats :=
    sum_congr _ _ _ fun s hs => (hz s hs).2.1
  rw [this]
  have : ∀ l : List Seat, sumOf (fun _ => 0) l = 0 := by intro l; induction l with
    | nil => rfl
    | cons a l ih => simp only [sumOf, ih]; rfl
  rw [this]; simp [opening]

/-- Working out what a seat earned leaves nothing uncounted, and never adds anything. -/
theorem settled (v : Vault) (s : Seat) (h : 0 ≤ earned v s) :
    due v (settleUp v s) = scale * ((settleUp v s).owed : Int) ∧ due v (settleUp v s) ≤ due v s := by
  have h0 : earned v (settleUp v s) = 0 := by simp [earned, settleUp]
  have h1 : scale * ((earned v s).toNat / scale) ≤ (earned v s).toNat := Nat.mul_div_le _ _
  have h2 : ((scale * ((earned v s).toNat / scale) : Nat) : Int) ≤ earned v s := by omega
  have h3 : due v (settleUp v s) = scale * ((settleUp v s).owed : Int) := by unfold due; rw [h0]; omega
  refine ⟨h3, ?_⟩
  rw [h3]; unfold due
  simp only [settleUp]
  push_cast at h2 ⊢
  rw [Int.mul_add]
  omega

theorem rounding (v : Vault) (s : Seat) : due v s < scale * ((settleUp v s).owed : Int) + scale := by
  have h1 := Nat.lt_mul_div_succ (earned v s).toNat (show 0 < scale by unfold scale; decide)
  rw [Nat.mul_add, Nat.mul_one] at h1
  have h2 : ((earned v s).toNat : Int) < scale * ((earned v s).toNat / scale : Nat) + scale := by exact_mod_cast h1
  simp only [due, settleUp]; push_cast at h2 ⊢; rw [Int.mul_add]; omega

/-- A seat that has just been worked out has nothing uncounted, however many coins are left in it. -/
theorem fresh (v : Vault) (s : Seat) (h0 : s.seen0 = v.index0) (h1 : s.seen1 = v.index1) :
    earned v s = 0 ∧ due v s = scale * (s.owed : Int) := by
  have : earned v s = 0 := by simp [earned, h0, h1]
  exact ⟨this, by unfold due; rw [this]; omega⟩

/-- Replacing one seat, when the vault's own totals change by the same amounts. -/
theorem put_sound (v v' : Vault) (h : Sound v) (s s' : Seat) (i : Nat) (hs : v.seats[i]? = some s)
    (hseats : v'.seats = put s' v.seats i) (hnow : v'.now = v.now) (h0 : v'.index0 = v.index0) (h1 : v'.index1 = v.index1)
    (hc : (v'.coins : Int) = v.coins - s.coins + s'.coins)
    (hct : (v'.counted : Int) = v.counted - countedCoins s + countedCoins s')
    (hst : (v'.start : Int) = v.start - countedStart s + countedStart s')
    (hage : s'.since ≤ v.now) (hfair : 0 ≤ earned v s')
    (hsol : due v s' - due v s ≤ scale * v'.sol - scale * v.sol)
    (hmoney : v'.arrived = v'.waiting + v'.sol + v'.paid) : Sound v' := by
  have he : ∀ s, earned v' s = earned v s := fun s => by simp [earned, h0, h1]
  have hd : due v' = due v := by funext s; simp [due, he]
  refine ⟨?_, ?_, ?_, ?_, ?_, ?_, hmoney⟩
  · rw [hseats, sum_put _ s s' _ _ hs, hc, h.coins]
  · rw [hseats, sum_put _ s s' _ _ hs, hct, h.counted]
  · rw [hseats, sum_put _ s s' _ _ hs, hst, h.start]
  · intro m hm; rw [hseats] at hm; rw [hnow]
    rcases mem_put _ _ _ _ hm with e | e
    · subst e; exact hage
    · exact h.age m e
  · intro m hm; rw [hseats] at hm; rw [he]
    rcases mem_put _ _ _ _ hm with e | e
    · subst e; exact hfair
    · exact h.fair m e
  · rw [hd, hseats, sum_put _ s s' _ _ hs]; have := h.sol; omega

theorem due_nonneg {v : Vault} (h : Sound v) (s : Seat) (hs : s ∈ v.seats) : 0 ≤ due v s := by
  have := h.fair s hs; unfold due
  have := Int.mul_nonneg (Int.natCast_nonneg scale) (Int.natCast_nonneg s.owed); omega

theorem claim_covered {v : Vault} (h : Sound v) (s : Seat) (hm : s ∈ v.seats) : (settleUp v s).owed ≤ v.sol := by
  have ⟨z, d⟩ := settled v s (h.fair s hm)
  have hone := one_le_sum (due v) v.seats (due_nonneg h) s hm
  have hsol := h.sol
  have : (scale : Int) * (settleUp v s).owed ≤ scale * v.sol := by omega
  exact_mod_cast Int.le_of_mul_le_mul_left this (by unfold scale; decide)

theorem countedCoins_nonneg (s : Seat) : 0 ≤ countedCoins s := by unfold countedCoins; split <;> omega
theorem countedStart_nonneg (s : Seat) : 0 ≤ countedStart s := by
  unfold countedStart; split
  · exact Int.mul_nonneg (Int.natCast_nonneg _) (Int.natCast_nonneg _)
  · omega

/-- The weight fees are shared over is exactly everyone's coins × seconds added up. -/
theorem sum_weight (v : Vault) (now : Int) (a : Int) (l : List Seat) :
    sumOf (fun s => due v s + a * (countedCoins s * now - countedStart s)) l =
      sumOf (due v) l + a * (sumOf countedCoins l * now - sumOf countedStart l) := by
  induction l with
  | nil => simp [sumOf]
  | cons s l ih => simp only [sumOf, ih]; grind

theorem seat_weight (s : Seat) (now : Nat) (h : s.since ≤ now) :
    (s.weight now : Int) = countedCoins s * now - countedStart s := by
  unfold Seat.weight countedCoins countedStart
  cases s.counted
  · simp
  · simp only [ite_true]; push_cast [Int.ofNat_sub h]; rw [Int.mul_sub]

theorem sharing (v : Vault) (h : Sound v) (a : Nat) (w sol : Nat) (s : Seat) (hs : s ∈ v.seats) :
    earned { v with index0 := v.index0 + a, index1 := v.index1 + a * v.now, waiting := w, sol := sol } s
      = earned v s + a * s.weight v.now := by
  rw [seat_weight s v.now (h.age s hs)]
  unfold earned countedCoins countedStart
  cases s.counted
  · simp
  · simp only [ite_true]; push_cast; grind

/-- Whatever anyone does, the vault stays sound. -/
theorem step_sound (r : Rules) (v : Vault) (h : Sound v) (m : Move) : Sound (step r v m) := by
  cases m with
  | wait t => exact ⟨h.coins, h.counted, h.start, fun s hs => Nat.le_trans (h.age s hs) (Nat.le_add_right ..), h.fair, h.sol, h.money⟩
  | feesArrive p =>
    exact ⟨h.coins, h.counted, h.start, h.age, h.fair, h.sol, by have := h.money; simp only [step]; omega⟩
  | putIn who x =>
    have hz : earned v ⟨who, x, v.now, false, v.index0, v.index1, 0⟩ = 0 := by simp [earned]
    refine ⟨?_, ?_, ?_, ?_, ?_, ?_, h.money⟩
    · simp only [step, sum_append, sumOf]; have := h.coins; push_cast; omega
    · simp only [step, sum_append, sumOf, countedCoins]; have := h.counted; simpa [countedCoins] using this
    · simp only [step, sum_append, sumOf, countedStart]; have := h.start; simpa [countedStart] using this
    · intro s hs
      rcases List.mem_append.mp hs with hs | hs
      · exact h.age s hs
      · simp only [List.mem_singleton] at hs; subst hs; exact Nat.le_refl _
    · intro s hs
      show 0 ≤ earned v s
      rcases List.mem_append.mp hs with hs | hs
      · exact h.fair s hs
      · simp only [List.mem_singleton] at hs; subst hs; omega
    · have := h.sol
      show sumOf (due v) (v.seats ++ _) ≤ scale * v.sol
      rw [sum_append]
      simp only [sumOf, due, hz]
      simpa [due] using this
  | activate i =>
    simp only [step]; split
    · exact h
    · rename_i s hs
      split
      · rename_i hc
        have hm := List.mem_of_getElem? hs
        have e0 : countedCoins s = 0 := by simp [countedCoins, hc.1]
        have e1 : countedStart s = 0 := by simp [countedStart, hc.1]
        have e2 : earned v s = 0 := by simp [earned, hc.1]
        have ⟨f0, f1⟩ := fresh v { s with counted := true, seen0 := v.index0, seen1 := v.index1 } rfl rfl
        refine put_sound v _ h s _ i hs rfl rfl rfl rfl (by dsimp only; omega) ?_ ?_ (h.age s hm) (by omega) ?_ h.money
        · rw [e0]; simp [countedCoins]
        · rw [e1]; simp [countedStart]
        · rw [f1]; unfold due; rw [e2]; dsimp only; omega
      · exact h
  | takeOut who i x =>
    simp only [step]; split
    · exact h
    · rename_i s hs
      split
      · rename_i hle
        have hm := List.mem_of_getElem? hs
        have ⟨z, d⟩ := settled v s (h.fair s hm)
        have c0 := one_le_sum (fun s => s.coins) v.seats (fun _ _ => by simp) s hm
        have c1 := one_le_sum countedCoins v.seats (fun s _ => countedCoins_nonneg s) s hm
        have c2 := one_le_sum countedStart v.seats (fun s _ => countedStart_nonneg s) s hm
        have hc := h.coins; have hct := h.counted; have hst := h.start
        have ⟨f0, f1⟩ := fresh v { settleUp v s with coins := s.coins - x } rfl rfl
        have hx : x * s.since ≤ s.coins * s.since := Nat.mul_le_mul_right _ hle.2
        have e3 : ((settleUp v s).counted) = s.counted := rfl
        refine put_sound v _ h s { settleUp v s with coins := s.coins - x } i hs rfl rfl rfl rfl ?_ ?_ ?_ (h.age s hm) (by omega) ?_ h.money
        · dsimp only; omega
        · have c1 : countedCoins s ≤ v.counted := by omega
          dsimp only [settleUp]; unfold countedCoins at c1 ⊢
          by_cases hb : s.counted = true
          · simp only [hb, ite_true] at c1 ⊢; omega
          · simp [hb]
        · have c2 : countedStart s ≤ v.start := by omega
          dsimp only [settleUp]; unfold countedStart at c2 ⊢
          by_cases hb : s.counted = true
          · simp only [hb, ite_true] at c2 ⊢
            have h5 : ((x * s.since : Nat) : Int) ≤ (s.coins * s.since : Nat) := by exact_mod_cast hx
            have h7 : ((x * s.since : Nat) : Int) ≤ v.start := by push_cast at h5 ⊢; omega
            have h6 : x * s.since ≤ v.start := by exact_mod_cast h7
            rw [Int.ofNat_sub h6, Int.ofNat_sub hle.2, Int.sub_mul]; push_cast; omega
          · simp [hb]
        · rw [f1]; dsimp only; have : (settleUp v { s with coins := s.coins }).owed = (settleUp v s).owed := rfl
          omega
      · exact h
  | shareOut =>
    simp only [step]; split
    · rename_i hw
      generalize ha : v.waiting * scale / v.weight = a
      have hW : (v.weight : Int) = v.counted * v.now - v.start := by
        have h1 : 0 < v.weight := by omega
        simp only [Vault.weight] at h1 ⊢; push_cast [Int.ofNat_sub (by omega : v.start ≤ v.counted * v.now)]; rfl
      have haW : (a : Int) * v.weight ≤ v.waiting * scale := by
        rw [← ha]; exact_mod_cast Nat.div_mul_le_self (v.waiting * scale) v.weight
      refine ⟨h.coins, h.counted, h.start, h.age, ?_, ?_, by have := h.money; dsimp only; omega⟩
      · intro s hs; rw [sharing v h a _ _ s hs]
        have h1 := h.fair s hs
        have h3 := Int.mul_nonneg (Int.natCast_nonneg a) (Int.natCast_nonneg (s.weight v.now))
        omega
      · rw [sum_congr _ (fun s => due v s + a * (countedCoins s * v.now - countedStart s)) _ (fun s hs => by
          unfold due; rw [sharing v h a _ _ s hs, seat_weight s v.now (h.age s hs)]; omega), sum_weight]
        rw [← h.counted, ← h.start, ← hW]
        have := h.sol
        dsimp only; push_cast; rw [Int.mul_add, Int.mul_comm (scale : Int) v.waiting]; omega
    · exact h
  | claim i =>
    simp only [step]; split
    · exact h
    · rename_i s hs
      have hm := List.mem_of_getElem? hs
      have ⟨z, d⟩ := settled v s (h.fair s hm)
      have hle := claim_covered h s hm
      have ⟨f0, f1⟩ := fresh v { settleUp v s with owed := 0 } rfl rfl
      refine put_sound v _ h s { settleUp v s with owed := 0 } i hs rfl rfl rfl rfl ?_ ?_ ?_ (h.age s hm) (by omega) ?_ ?_
      · dsimp only [settleUp]; omega
      · show (v.counted : Int) = v.counted - countedCoins s + countedCoins s; omega
      · show (v.start : Int) = v.start - countedStart s + countedStart s; omega
      · rw [f1]; dsimp only
        rw [Int.ofNat_sub hle, Int.mul_sub]; simp only [Int.natCast_zero, Int.mul_zero]; omega
      · have := h.money; dsimp only; omega

theorem run_sound (r : Rules) (ms : List Move) : ∀ v, Sound v → Sound (run r v ms) := by
  induction ms with
  | nil => intro v h; exact h
  | cons m ms ih => intro v h; exact ih _ (step_sound r v h m)

/-- Every vault that can ever exist: any opening buyers, then any moves in any order. -/
def Reachable (r : Rules) (v : Vault) : Prop := ∃ buyers ms, v = run r (opening buyers) ms

theorem reachable_sound {r : Rules} {v : Vault} (h : Reachable r v) : Sound v := by
  obtain ⟨b, ms, rfl⟩ := h; exact run_sound r ms _ (opening_sound b)

/-! ## Coins -/

/-- The vault holds exactly the coins of all its seats. Nothing is missing, so everyone can leave at once. -/
theorem coins_all_there {r : Rules} {v : Vault} (h : Reachable r v) :
    (v.coins : Int) = sumOf (fun s => s.coins) v.seats := (reachable_sound h).coins

/-- Every opening buyer has a seat with their coins, counting from the start. -/
theorem opening_credits (bs : List (Nat × Nat)) (i : Nat) :
    (opening bs).seats[i]? = bs[i]?.map fun b => ⟨b.1, b.2, 0, true, 0, 0, 0⟩ := by simp [opening]

/-- Putting coins in gives the owner a seat with exactly those coins, dated now. -/
theorem put_in_is_credited (r : Rules) (v : Vault) (who x : Nat) :
    (step r v (.putIn who x)).coins = v.coins + x ∧
      (step r v (.putIn who x)).seats[v.seats.length]? = some ⟨who, x, v.now, false, v.index0, v.index1, 0⟩ :=
  ⟨rfl, by simp [step]⟩

/-- An owner can take out any amount up to all of it, at any moment. The vault always has enough, and the seat keeps the
rest with its arrival time. -/
theorem can_always_take_out {r : Rules} {v : Vault} (h : Reachable r v) (i x : Nat) (s : Seat)
    (hs : v.seats[i]? = some s) (hx : x ≤ s.coins) :
    x ≤ v.coins ∧ (step r v (.takeOut s.owner i x)).coins = v.coins - x ∧
      ∃ s', (step r v (.takeOut s.owner i x)).seats[i]? = some s' ∧ s'.coins = s.coins - x ∧ s'.since = s.since ∧
        s'.counted = s.counted := by
  have h1 := one_le_sum (fun s => s.coins) v.seats (fun _ _ => by simp) s (List.mem_of_getElem? hs)
  have h2 := coins_all_there h
  refine ⟨by omega, ?_⟩
  simp only [step, hs, hx, and_self, ite_true]
  exact ⟨trivial, _, put_same _ _ _ _ hs, rfl, rfl, rfl⟩

/-- What a move may do to a seat it doesn't take coins from: the owner, coins and arrival time stay the same, it never
stops counting, and nothing it earned is lost (working it out can round down by less than one lamport). -/
structure Kept (v v' : Vault) (s s' : Seat) : Prop where
  owner : s'.owner = s.owner
  coins : s'.coins = s.coins
  since : s'.since = s.since
  counted : s.counted = true → s'.counted = true
  due : due v s < due v' s' + scale

theorem kept_same (v v' : Vault) (s : Seat) (h : due v s ≤ due v' s) : Kept v v' s s :=
  ⟨rfl, rfl, rfl, id, by have : (0 : Int) < scale := by unfold scale; decide
                         omega⟩

/-- **Only the owner can take coins out of a seat, and nobody can take away what it earned.** A claim is the one move
that lowers what a seat is owed, by paying its owner (`claim_pays_exactly`). -/
theorem only_the_owner (r : Rules) (v : Vault) (h : Sound v) (m : Move) (i : Nat) (s : Seat) (hs : v.seats[i]? = some s)
    (hc : m ≠ .claim i) (ht : ∀ x, m ≠ .takeOut s.owner i x) :
    ∃ s', (step r v m).seats[i]? = some s' ∧ Kept v (step r v m) s s' := by
  have hm := List.mem_of_getElem? hs
  have pos : (0 : Int) < scale := by unfold scale; decide
  have same : ∀ v', v'.index0 = v.index0 → v'.index1 = v.index1 → due v' s = due v s := by
    intro v' a b; simp [due, earned, a, b]
  cases m with
  | wait t => exact ⟨s, hs, kept_same _ _ _ (Int.le_of_eq (same _ rfl rfl).symm)⟩
  | feesArrive p => exact ⟨s, hs, kept_same _ _ _ (Int.le_of_eq (same _ rfl rfl).symm)⟩
  | putIn who x =>
    have := (List.getElem?_eq_some_iff.mp hs).1
    refine ⟨s, ?_, kept_same _ _ _ (Int.le_of_eq (same _ rfl rfl).symm)⟩
    simp only [step]; rw [List.getElem?_append_left this]; exact hs
  | activate j =>
    simp only [step]; split
    · exact ⟨s, hs, kept_same _ _ _ (Int.le_refl _)⟩
    · rename_i t hj
      split
      · rename_i hw
        by_cases e : i = j
        · subst e; rw [hs] at hj; cases hj
          refine ⟨_, put_same _ _ _ _ hs, rfl, rfl, rfl, fun _ => rfl, ?_⟩
          have f := (fresh v { s with counted := true, seen0 := v.index0, seen1 := v.index1 } rfl rfl).2
          have g : earned v s = 0 := by simp [earned, hw.1]
          show due v s < due v { s with counted := true, seen0 := v.index0, seen1 := v.index1 } + scale
          rw [f]; unfold due; rw [g]; dsimp only; omega
        · refine ⟨s, ?_, kept_same _ _ _ (Int.le_of_eq (same _ rfl rfl).symm)⟩
          dsimp only; rw [put_other _ _ _ _ e]; exact hs
      · exact ⟨s, hs, kept_same _ _ _ (Int.le_refl _)⟩
  | takeOut who j x =>
    simp only [step]; split
    · exact ⟨s, hs, kept_same _ _ _ (Int.le_refl _)⟩
    · rename_i t hj
      split
      · rename_i hw
        have e : i ≠ j := by
          intro e; subst e; rw [hs] at hj; cases hj; exact ht x (by rw [hw.1])
        refine ⟨s, ?_, kept_same _ _ _ (Int.le_of_eq (same _ rfl rfl).symm)⟩
        dsimp only; rw [put_other _ _ _ _ e]; exact hs
      · exact ⟨s, hs, kept_same _ _ _ (Int.le_refl _)⟩
  | shareOut =>
    simp only [step]; split
    · refine ⟨s, hs, kept_same _ _ _ ?_⟩
      unfold due; rw [sharing v h _ _ _ s hm]
      have := Int.mul_nonneg (Int.natCast_nonneg (v.waiting * scale / v.weight)) (Int.natCast_nonneg (s.weight v.now))
      omega
    · exact ⟨s, hs, kept_same _ _ _ (Int.le_refl _)⟩
  | claim j =>
    have e : i ≠ j := fun e => hc (e ▸ rfl)
    simp only [step]; split
    · exact ⟨s, hs, kept_same _ _ _ (Int.le_refl _)⟩
    · refine ⟨s, ?_, kept_same _ _ _ (Int.le_of_eq (same _ rfl rfl).symm)⟩
      dsimp only; rw [put_other _ _ _ _ e]; exact hs

/-- No move, by anyone, ever gives a seat to someone else. -/
theorem owner_never_changes (r : Rules) (v : Vault) (m : Move) (i : Nat) (s : Seat) (hs : v.seats[i]? = some s) :
    ∃ s', (step r v m).seats[i]? = some s' ∧ s'.owner = s.owner := by
  have key : ∀ (j : Nat) (t t' : Seat), v.seats[j]? = some t → t'.owner = t.owner →
      ∃ s', (put t' v.seats j)[i]? = some s' ∧ s'.owner = s.owner := by
    intro j t t' ht e
    by_cases h : i = j
    · subst h; rw [hs] at ht; cases ht; exact ⟨_, put_same _ _ _ _ hs, e⟩
    · exact ⟨s, by rw [put_other _ _ _ _ h]; exact hs, rfl⟩
  cases m with
  | wait | feesArrive => exact ⟨s, hs, rfl⟩
  | putIn who x =>
    have := (List.getElem?_eq_some_iff.mp hs).1
    exact ⟨s, by simp only [step]; rw [List.getElem?_append_left this]; exact hs, rfl⟩
  | shareOut => simp only [step]; split <;> exact ⟨s, hs, rfl⟩
  | activate j | takeOut _ j _ =>
    simp only [step]; split
    · exact ⟨s, hs, rfl⟩
    · rename_i t ht; split
      · exact key j t _ ht rfl
      · exact ⟨s, hs, rfl⟩
  | claim j =>
    simp only [step]; split
    · exact ⟨s, hs, rfl⟩
    · rename_i t ht; exact key j t _ ht rfl

/-- Asking for someone else's coins, or for more than the seat has, changes nothing at all. -/
theorem refused_changes_nothing (r : Rules) (v : Vault) (who i x : Nat) (s : Seat) (hs : v.seats[i]? = some s)
    (h : who ≠ s.owner ∨ s.coins < x) : step r v (.takeOut who i x) = v := by
  have : ¬ (who = s.owner ∧ x ≤ s.coins) := by rintro ⟨a, b⟩; rcases h with h | h; exact h a; omega
  simp only [step, hs, this, ite_false]

/-! ## Money -/

/-- All that holders are owed, added up, is never more than the SOL in the vault. -/
theorem never_owes_more_than_it_has {r : Rules} {v : Vault} (h : Reachable r v) :
    sumOf (due v) v.seats ≤ scale * v.sol := (reachable_sound h).sol

/-- Every lamport that ever arrived is waiting to be shared, in the vault, or was paid by a claim. -/
theorem every_lamport_accounted_for {r : Rules} {v : Vault} (h : Reachable r v) :
    v.arrived = v.waiting + v.sol + v.paid := (reachable_sound h).money

/-- SOL only leaves through a claim, and SOL that waits only moves when it is shared. -/
theorem money_only_moves_by (r : Rules) (v : Vault) (m : Move) :
    ((∀ i, m ≠ .claim i) → (step r v m).paid = v.paid) ∧
    ((∀ p, m ≠ .feesArrive p) → m ≠ .shareOut → (step r v m).waiting = v.waiting) := by
  constructor
  · intro h; cases m with
    | claim i => exact absurd rfl (h i)
    | wait | putIn | feesArrive => rfl
    | shareOut => simp only [step]; split <;> rfl
    | activate | takeOut => simp only [step]; split <;> (try split) <;> rfl
  · intro h1 h2; cases m with
    | feesArrive p => exact absurd rfl (h1 p)
    | shareOut => exact absurd rfl h2
    | wait | putIn => rfl
    | claim => simp only [step]; split <;> rfl
    | activate | takeOut => simp only [step]; split <;> (try split) <;> rfl

/-- What the fees in a list of moves add up to. -/
def fees : List Move → Nat
  | [] => 0
  | .feesArrive p :: ms => p + fees ms
  | _ :: ms => fees ms

/-- The vault records every lamport of fees it was given. -/
theorem every_fee_recorded (r : Rules) (buyers : List (Nat × Nat)) (ms : List Move) :
    (run r (opening buyers) ms).arrived = fees ms := by
  have : ∀ (ms : List Move) (v : Vault), (run r v ms).arrived = v.arrived + fees ms := by
    intro ms; induction ms with
    | nil => intro v; rfl
    | cons m ms ih =>
      intro v; show (run r (step r v m) ms).arrived = _; rw [ih]
      cases m with
      | feesArrive p => simp only [step, fees]; omega
      | wait | putIn => rfl
      | shareOut => simp only [step, fees]; split <;> rfl
      | claim => simp only [step, fees]; split <;> rfl
      | activate | takeOut => simp only [step, fees]; split <;> (try split) <;> rfl
  rw [this]; simp [opening]

/-- A claim is always covered, whoever claimed before. -/
theorem claims_are_always_covered {r : Rules} {v : Vault} (h : Reachable r v) (i : Nat) (s : Seat)
    (hs : v.seats[i]? = some s) : (settleUp v s).owed ≤ v.sol :=
  claim_covered (reachable_sound h) s (List.mem_of_getElem? hs)

/-- A claim pays out what the seat is owed, to within one lamport, and leaves its coins and time alone. Claiming again
pays nothing. -/
theorem claim_pays_exactly {r : Rules} {v : Vault} (h : Reachable r v) (i : Nat) (s : Seat) (hs : v.seats[i]? = some s) :
    let v' := step r v (.claim i)
    v'.paid = v.paid + (settleUp v s).owed ∧ scale * ((settleUp v s).owed : Int) ≤ due v s ∧
      due v s < scale * ((settleUp v s).owed : Int) + scale ∧ v'.coins = v.coins ∧
      ∃ s', v'.seats[i]? = some s' ∧ s'.coins = s.coins ∧ s'.since = s.since ∧ s'.counted = s.counted ∧ due v' s' = 0 := by
  have ⟨z, d⟩ := settled v s ((reachable_sound h).fair s (List.mem_of_getElem? hs))
  have f := (fresh v { settleUp v s with owed := 0 } rfl rfl).2
  simp only [step, hs]
  exact ⟨trivial, by omega, rounding v s, trivial, _, put_same _ _ _ _ hs, rfl, rfl, rfl, by
    show due v { settleUp v s with owed := 0 } = 0
    rw [f]; simp⟩

/-- Taking coins out never costs SOL already earned (less than one lamport of rounding each time). -/
theorem taking_out_keeps_earnings (r : Rules) (v : Vault) (i x : Nat) (s : Seat) (hs : v.seats[i]? = some s)
    (hx : x ≤ s.coins) :
    ∃ s', (step r v (.takeOut s.owner i x)).seats[i]? = some s' ∧ due v s < due (step r v (.takeOut s.owner i x)) s' + scale := by
  have hr := rounding v s
  simp only [step, hs, hx, and_self, ite_true]
  refine ⟨_, put_same _ _ _ _ hs, ?_⟩
  simp [due, earned, settleUp] at hr ⊢; exact hr

/-! ## Fair shares -/

/-- What each coin-second gets when `p` lamports are shared, the same for everybody. -/
def perWeight (v : Vault) (p : Nat) : Nat := p * scale / v.weight

def canShare (r : Rules) (v : Vault) : Prop := r.leastCoins ≤ v.counted ∧ 0 < r.leastWeight ∧ r.leastWeight ≤ v.weight

/-- Sharing pays out everything that was waiting, and each seat gets its coins × seconds. -/
theorem sharing_adds (r : Rules) (v : Vault) (h : Sound v) (s : Seat) (hs : s ∈ v.seats) (hw : canShare r v) :
    due (step r v .shareOut) s = due v s + perWeight v v.waiting * s.weight v.now ∧
      (step r v .shareOut).waiting = 0 ∧ (step r v .shareOut).sol = v.sol + v.waiting := by
  unfold canShare at hw
  simp only [step, hw, and_self, ite_true]
  refine ⟨?_, trivial⟩
  unfold due; rw [sharing v h _ _ _ s hs]; unfold perWeight; omega

/-- If the vault is too empty to share, the SOL keeps waiting. -/
theorem otherwise_it_waits (r : Rules) (v : Vault) (hw : ¬ canShare r v) : step r v .shareOut = v := by
  unfold canShare at hw; simp only [step, hw, ite_false]

/-- The weight fees are shared over is exactly everyone's weight added up, so the shares add up to the whole. -/
theorem weight_is_everyones {r : Rules} {v : Vault} (h : Reachable r v) :
    (v.weight : Int) = sumOf (fun s => (s.weight v.now : Int)) v.seats := by
  have h := reachable_sound h
  have e : sumOf (fun s => (s.weight v.now : Int)) v.seats = v.counted * v.now - v.start := by
    rw [sum_congr _ (fun s => countedCoins s * v.now - countedStart s) _ fun s hs => seat_weight s v.now (h.age s hs)]
    rw [h.counted, h.start]
    generalize v.seats = l
    induction l with
    | nil => simp [sumOf]
    | cons s l ih => simp only [sumOf, ih]; grind
  have hn : 0 ≤ sumOf (fun s => (s.weight v.now : Int)) v.seats := sum_nonneg _ _ fun _ _ => Int.natCast_nonneg _
  have h2 : v.start ≤ v.counted * v.now := by
    have : (v.start : Int) ≤ ((v.counted * v.now : Nat) : Int) := by push_cast; omega
    exact_mod_cast this
  rw [e]; unfold Vault.weight; push_cast [Int.ofNat_sub h2]; rfl

/-- Nobody gets more than their exact share, coins × seconds out of everyone's, and they get at most
1 / 2^80 lamport less per coin-second. For the whole supply held for a century that is under 4 lamports for each sharing. -/
theorem share_is_exact (v : Vault) (p w : Nat) (hW : 0 < v.weight) :
    perWeight v p * w * v.weight ≤ p * scale * w ∧
    p * scale * w ≤ perWeight v p * w * v.weight + w * v.weight := by
  have h1 := Nat.div_add_mod (p * scale) v.weight
  have h2 := Nat.mod_lt (p * scale) hW
  unfold perWeight
  generalize p * scale / v.weight = a at *
  constructor
  · have h3 : v.weight * a ≤ p * scale := by omega
    calc a * w * v.weight = v.weight * a * w := by rw [Nat.mul_comm (a * w), Nat.mul_assoc]
      _ ≤ p * scale * w := Nat.mul_le_mul_right _ h3
  · have h3 : p * scale ≤ v.weight * a + v.weight := by omega
    calc p * scale * w ≤ (v.weight * a + v.weight) * w := Nat.mul_le_mul_right _ h3
      _ = a * w * v.weight + w * v.weight := by rw [Nat.add_mul, Nat.mul_comm (a * w), Nat.mul_assoc, Nat.mul_comm w]

theorem century_of_dust : 1_000_000_000_000_000 * (100 * 366 * 86400) < 4 * scale := by unfold scale; decide

/-! ## Gaming it -/

/-- Nobody but an opening buyer can have a seat that counts before it has waited. -/
theorem no_shortcut {r : Rules} {v : Vault} (h : Reachable r v) :
    ∀ s ∈ v.seats, s.counted = true → s.since = 0 ∨ s.since + r.wait ≤ v.now := by
  obtain ⟨b, ms, rfl⟩ := h
  have : ∀ (ms : List Move) (v : Vault), (∀ s ∈ v.seats, s.counted = true → s.since = 0 ∨ s.since + r.wait ≤ v.now) →
      ∀ s ∈ (run r v ms).seats, s.counted = true → s.since = 0 ∨ s.since + r.wait ≤ (run r v ms).now := by
    intro ms; induction ms with
    | nil => intro v h; exact h
    | cons m ms ih =>
      intro v h; refine ih _ ?_
      cases m with
      | wait t => intro s hs hc; have := h s hs hc; simp only [step]; omega
      | feesArrive p => exact h
      | putIn who x =>
        intro s hs hc
        rcases List.mem_append.mp hs with hs | hs
        · exact h s hs hc
        · simp only [List.mem_singleton] at hs; subst hs; simp at hc
      | activate i =>
        simp only [step]; split
        · exact h
        · split
          · rename_i hw; intro s hs hc
            rcases mem_put _ _ _ _ hs with e | e
            · subst e; exact Or.inr hw.2
            · exact h s e hc
          · exact h
      | takeOut who i x =>
        simp only [step]; split
        · exact h
        · rename_i t ht; split
          · intro s hs hc
            rcases mem_put _ _ _ _ hs with e | e
            · subst e; exact h t (List.mem_of_getElem? ht) hc
            · exact h s e hc
          · exact h
      | shareOut => simp only [step]; split <;> exact h
      | claim i =>
        simp only [step]; split
        · exact h
        · rename_i t ht; intro s hs hc
          rcases mem_put _ _ _ _ hs with e | e
          · subst e; exact h t (List.mem_of_getElem? ht) hc
          · exact h s e hc
  refine this ms (opening b) ?_
  intro s hs _; simp only [opening, List.mem_map] at hs; obtain ⟨_, _, rfl⟩ := hs; exact Or.inl rfl

/-- **Coins put in after trading opened earn nothing from fees shared during their wait.** -/
theorem newcomers_earn_nothing {r : Rules} {v : Vault} (h : Reachable r v) (s : Seat) (hs : s ∈ v.seats)
    (late : 0 < s.since) (early : v.now < s.since + r.wait) : due (step r v .shareOut) s = due v s := by
  by_cases hw : canShare r v
  · have e := (sharing_adds r v (reachable_sound h) s hs hw).1
    have : s.counted = false := by
      cases hc : s.counted
      · rfl
      · have := no_shortcut h s hs hc; omega
    simp [e, Seat.weight, this]
  · rw [otherwise_it_waits r v hw]

/-- After the wait, anyone can start a seat counting, and its full time counts. -/
theorem full_time_counts (r : Rules) (v : Vault) (i : Nat) (s : Seat) (hs : v.seats[i]? = some s)
    (hc : s.counted = false) (hw : s.since + r.wait ≤ v.now) :
    ∃ s', (step r v (.activate i)).seats[i]? = some s' ∧ s'.weight v.now = s.coins * (v.now - s.since) := by
  simp only [step, hs, hc, hw, and_self, ite_true]
  exact ⟨_, put_same _ _ _ _ hs, by simp [Seat.weight]⟩

/-- Two seats that arrived together weigh the same as one seat with both their coins, so splitting coins over wallets
gains nothing. -/
theorem splitting_changes_nothing (s : Seat) (a b now : Nat) :
    Seat.weight { s with coins := a } now + Seat.weight { s with coins := b } now = Seat.weight { s with coins := a + b } now := by
  unfold Seat.weight; dsimp only; split
  · rw [Nat.add_mul]
  · rfl

/-! ## The numbers fit -/

structure Fits (r : Rules) (v : Vault) : Prop where
  index0 : v.index0 * r.leastWeight + scale * v.waiting ≤ scale * v.arrived
  index1 : v.index1 ≤ v.index0 * v.now

theorem run_fits (r : Rules) (ms : List Move) : ∀ v, Fits r v → Fits r (run r v ms) := by
  induction ms with
  | nil => intro v h; exact h
  | cons m ms ih =>
    intro v h; refine ih _ ?_
    cases m with
    | wait t => exact ⟨h.index0, Nat.le_trans h.index1 (Nat.mul_le_mul_left _ (Nat.le_add_right ..))⟩
    | putIn who x => exact ⟨h.index0, h.index1⟩
    | feesArrive p =>
      refine ⟨?_, h.index1⟩
      have := h.index0; simp only [step, Nat.mul_add]; omega
    | activate i => simp only [step]; split <;> (try split) <;> exact ⟨h.index0, h.index1⟩
    | takeOut who i x => simp only [step]; split <;> (try split) <;> exact ⟨h.index0, h.index1⟩
    | claim i => simp only [step]; split <;> exact ⟨h.index0, h.index1⟩
    | shareOut =>
      simp only [step]; split
      · rename_i hw
        constructor
        · dsimp only
          have h1 : v.waiting * scale / v.weight * r.leastWeight ≤ scale * v.waiting :=
            Nat.le_trans (Nat.mul_le_mul_left _ hw.2.2)
              (Nat.le_trans (Nat.div_mul_le_self _ _) (Nat.le_of_eq (Nat.mul_comm _ _)))
          rw [Nat.add_mul]; have := h.index0; omega
        · dsimp only; rw [Nat.add_mul]; have := h.index1; omega
      · exact h

/-- The rules for every coin: three weeks' wait, at least 1% of the supply counting, worth at least a day of it. -/
def launchRules : Rules := ⟨21 * 86_400, 10_000_000_000_000, 10_000_000_000_000 * 86_400⟩

/-- `docs/price-check.md`: a fee is decided by the end of day 19 after it was collected. The wait is longer. -/
theorem wait_outlasts_the_price_check : 20 * 86_400 < launchRules.wait := by decide

/-- **No number the program works with can overflow, so arithmetic can't lock anyone's coins in.** Stored numbers fit in
64 or 128 bits and in-between results in 256. This holds for 136 years after trading opens, for as much SOL as a token
account can hold and up to 2^50 coin units (the supply is 10^15, which is less). -/
theorem numbers_fit {v : Vault} (h : Reachable launchRules v) (hsol : v.arrived < 2 ^ 64) (ht : v.now < 2 ^ 32)
    (hc : v.coins < 2 ^ 50) :
    v.index0 < 2 ^ 96 ∧ v.index1 < 2 ^ 128 ∧ v.waiting * scale < 2 ^ 144 ∧ v.counted * v.now < 2 ^ 82 ∧ v.start < 2 ^ 82 ∧
    ∀ s ∈ v.seats, s.coins * v.index1 < 2 ^ 178 ∧ s.coins * s.since * v.index0 < 2 ^ 178 ∧ (settleUp v s).owed < 2 ^ 64 := by
  have hs := reachable_sound h
  have hf : Fits launchRules v := by
    obtain ⟨b, ms, rfl⟩ := h
    exact run_fits _ ms _ ⟨by simp [opening], by simp [opening]⟩
  have h0 : v.index0 < 2 ^ 96 := by
    have h1 := hf.index0
    have h2 : scale * v.arrived ≤ scale * 2 ^ 64 := Nat.mul_le_mul_left _ (by omega)
    unfold launchRules at h1; unfold scale at *; dsimp only at h1; omega
  have lt : ∀ a b x y : Nat, a < x → b < y → a * b < x * y := fun a b x y p q =>
    Nat.lt_of_le_of_lt (Nat.mul_le_mul_right _ (Nat.le_of_lt p)) (Nat.mul_lt_mul_of_pos_left q (by omega))
  have h1 : v.index1 < 2 ^ 128 := Nat.lt_of_le_of_lt hf.index1 (lt _ _ (2 ^ 96) (2 ^ 32) h0 ht)
  have hle : ∀ l : List Seat, sumOf countedCoins l ≤ sumOf (fun s => s.coins) l := by
    intro l; induction l with
    | nil => exact Int.le_refl _
    | cons s l ih =>
      have : countedCoins s ≤ s.coins := by unfold countedCoins; split <;> omega
      simp only [sumOf]; omega
  have h2 : v.counted < 2 ^ 50 := by have := hle v.seats; have := hs.counted; have := hs.coins; omega
  have h3 := lt _ _ (2 ^ 50) (2 ^ 32) h2 ht
  have h4 : v.start ≤ v.counted * v.now := by
    have a := weight_is_everyones h
    have key : sumOf countedStart v.seats ≤ sumOf countedCoins v.seats * v.now := by
      have : ∀ l : List Seat, (∀ s ∈ l, s.since ≤ v.now) → sumOf countedStart l ≤ sumOf countedCoins l * v.now := by
        intro l; induction l with
        | nil => intro _; simp [sumOf]
        | cons s l ih =>
          intro hl
          have p := ih fun s hs => hl s (List.mem_cons_of_mem _ hs)
          have q := seat_weight s v.now (hl s List.mem_cons_self)
          simp only [sumOf, Int.add_mul]; omega
      exact this _ hs.age
    rw [← hs.start, ← hs.counted] at key; exact_mod_cast key
  have hw : v.waiting < 2 ^ 64 := by have := hs.money; omega
  refine ⟨h0, h1, by unfold scale; omega,
    by omega, by omega, fun s hm => ?_⟩
  have c : s.coins < 2 ^ 50 := by
    have := one_le_sum (fun s => s.coins) v.seats (fun _ _ => by simp) s hm; have := hs.coins; omega
  have t : s.since < 2 ^ 32 := by have := hs.age s hm; omega
  refine ⟨by have := lt _ _ (2 ^ 50) (2 ^ 128) c h1; omega, ?_, ?_⟩
  · have := lt _ _ (2 ^ 50 * 2 ^ 32) (2 ^ 96) (lt _ _ (2 ^ 50) (2 ^ 32) c t) h0; omega
  · have := claim_covered hs s hm; have := hs.money; omega

/-- A worked example. Two opening buyers (owners 1 and 2) have 100 coins each. Owner 1 takes half out on day 10. Owner 3
puts 1,000 coins in on day 10 and owner 4 puts 1,000 in on day 20. On day 40, 10 SOL is shared. Weights are 50 × 40, 100 × 40 and
1,000 × 30, so they get 0.56, 1.11 and 8.33 SOL. Owner 4 has only waited 20 days and gets nothing, and no one else can
take owner 2's coins. -/
example :
    let day := 86_400
    let v := run ⟨21 * day, 100, 100 * day⟩ (opening [(1, 100), (2, 100)]) [.wait (10 * day), .takeOut 1 0 50, .putIn 3 1000,
      .wait (10 * day), .putIn 4 1000, .feesArrive 10_000_000_000, .takeOut 4 1 100, .wait (20 * day), .activate 2, .activate 3,
      .shareOut]
    v.seats.map (fun s => (s.coins, (settleUp v s).owed)) =
      [(50, 555_555_555), (100, 1_111_111_111), (1000, 8_333_333_333), (1000, 0)] := by decide +kernel

end Launchpad.HolderVault

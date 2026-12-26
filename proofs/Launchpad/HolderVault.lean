/-! # The holder vault
Coins earn while they sit in the vault, and their owner can take them out at any time. When fees go to holders, each
holder's share is coins × seconds in the vault.

Paying every holder one by one would be impossible on-chain, so the vault keeps two running totals and works out a
holder's share when they next do something. These proofs cover any number of holders and any order of moves, honest or
not. This is a model of the program. `crates/holder-vault` checks the program's logic against it on random inputs. -/
namespace Launchpad.HolderVault

/-- Shares are kept in units of 1 / 2^80 lamport, so rounding costs next to nothing. -/
def scale : Nat := 2 ^ 80

/-- One holder's place in the vault. `start` is the sum of coins × the second they arrived. -/
structure Seat where
  coins : Nat
  start : Nat
  seen0 : Nat
  seen1 : Nat
  owed : Nat
deriving DecidableEq, Repr

/-- `coins` and `sol` are what the vault's accounts really hold. -/
structure Vault where
  now : Nat
  coins : Nat
  start : Nat
  index0 : Nat
  index1 : Nat
  sol : Nat
  /-- All the SOL ever shared out. Only used in the proofs. -/
  given : Nat
  seats : List Seat
deriving Repr

def empty : Vault := ⟨0, 0, 0, 0, 0, 0, 0, []⟩

/-- Coins × seconds in the vault. -/
def Seat.weight (s : Seat) (now : Nat) : Nat := s.coins * now - s.start
def Vault.weight (v : Vault) : Nat := v.coins * v.now - v.start

/-- What a seat has earned since it was last worked out, in units of 1 / 2^80 lamport. -/
def earned (v : Vault) (s : Seat) : Int :=
  s.coins * ((v.index1 : Int) - s.seen1) - s.start * ((v.index0 : Int) - s.seen0)

def settleUp (v : Vault) (s : Seat) : Seat :=
  { s with owed := s.owed + (earned v s).toNat / scale, seen0 := v.index0, seen1 := v.index1 }

def put (s' : Seat) : List Seat → Nat → List Seat
  | [], _ => []
  | _ :: l, 0 => s' :: l
  | s :: l, i + 1 => s :: put s' l i

inductive Move
  /-- Time passes. -/
  | wait (seconds : Nat)
  /-- A new holder gets an empty seat. -/
  | join
  /-- Coins arrive. `since` is now, or the launch for coins bought in the opening window. -/
  | putIn (seat amount since : Nat)
  | takeOut (seat amount : Nat)
  /-- Forfeited fees arrive for everyone in the vault. -/
  | shareOut (lamports : Nat)
  | claim (seat : Nat)
deriving Repr

/-- `least` is the smallest total weight fees can be shared over. A move that isn't allowed changes nothing. -/
def step (least : Nat) (v : Vault) : Move → Vault
  | .wait t => { v with now := v.now + t }
  | .join => { v with seats := v.seats ++ [⟨0, 0, v.index0, v.index1, 0⟩] }
  | .putIn i x since =>
    match v.seats[i]? with
    | none => v
    | some s =>
      if since ≤ v.now then
        let s := settleUp v s
        { v with coins := v.coins + x, start := v.start + x * since,
                 seats := put { s with coins := s.coins + x, start := s.start + x * since } v.seats i }
      else v
  | .takeOut i x =>
    match v.seats[i]? with
    | none => v
    | some s =>
      if x ≤ s.coins then
        let s := settleUp v s
        let cut := s.start * x / s.coins
        { v with coins := v.coins - x, start := v.start - cut,
                 seats := put { s with coins := s.coins - x, start := s.start - cut } v.seats i }
      else v
  | .shareOut p =>
    if 0 < least ∧ least ≤ v.weight then
      let a := p * scale / v.weight
      { v with index0 := v.index0 + a, index1 := v.index1 + a * v.now, sol := v.sol + p, given := v.given + p }
    else v
  | .claim i =>
    match v.seats[i]? with
    | none => v
    | some s =>
      let s := settleUp v s
      { v with sol := v.sol - s.owed, seats := put { s with owed := 0 } v.seats i }

def run (least : Nat) (v : Vault) (ms : List Move) : Vault := ms.foldl (step least) v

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

/-! ## What is always true -/

/-- What the vault owes a seat, worked out or not, in units of 1 / 2^80 lamport. -/
def due (v : Vault) (s : Seat) : Int := earned v s + scale * s.owed

structure Sound (v : Vault) : Prop where
  coins : (v.coins : Int) = sumOf (fun s => s.coins) v.seats
  start : (v.start : Int) = sumOf (fun s => s.start) v.seats
  /-- No coin arrived in the future. -/
  age : ∀ s ∈ v.seats, s.start ≤ s.coins * v.now
  fair : ∀ s ∈ v.seats, 0 ≤ earned v s
  /-- Everything the vault owes is covered by SOL it holds. -/
  sol : sumOf (due v) v.seats ≤ scale * v.sol

theorem empty_sound : Sound empty := by
  constructor <;> simp [empty, sumOf]

/-- Working out what a seat earned leaves nothing uncounted, and never adds anything. -/
theorem settled (v : Vault) (s : Seat) (h : 0 ≤ earned v s) (coins start : Nat) :
    earned v { settleUp v s with coins := coins, start := start } = 0 ∧
    due v { settleUp v s with coins := coins, start := start } ≤ due v s := by
  have h0 : earned v { settleUp v s with coins := coins, start := start } = 0 := by
    simp [earned, settleUp]
  refine ⟨h0, ?_⟩
  unfold due
  rw [h0]
  have h1 : scale * ((earned v s).toNat / scale) ≤ (earned v s).toNat := Nat.mul_div_le _ _
  have h2 : ((scale * ((earned v s).toNat / scale) : Nat) : Int) ≤ earned v s := by omega
  simp only [settleUp]
  push_cast at h2 ⊢
  rw [Int.mul_add]
  omega

/-- Taking coins out never makes the coins left behind look older than they are. -/
theorem cut_is_fair (c x start now : Nat) (hx : x ≤ c) (h : start ≤ c * now) :
    start - start * x / c ≤ (c - x) * now := by
  rcases Nat.eq_zero_or_pos c with hc | hc
  · subst hc; simp at h; simp [h]
  · have hd := Nat.div_add_mod (start * x) c
    have hr := Nat.mod_lt (start * x) hc
    obtain ⟨k, rfl⟩ := Nat.exists_eq_add_of_le hx
    have e : x + k - x = k := by omega
    rw [e]
    apply Nat.le_of_not_lt
    intro hlt
    have h1 : (x + k) * (k * now + 1) ≤ (x + k) * (start - start * x / (x + k)) := Nat.mul_le_mul_left _ hlt
    rw [Nat.mul_sub] at h1
    have h2 : k * start ≤ k * ((x + k) * now) := Nat.mul_le_mul_left _ h
    have h3 : (x + k) * start = start * x + k * start := by rw [Nat.add_mul, Nat.mul_comm x]
    have h4 : (x + k) * (k * now + 1) = k * ((x + k) * now) + (x + k) := by
      rw [Nat.mul_add, Nat.mul_one, Nat.mul_left_comm]
    omega

theorem cut_le (c x start : Nat) (hx : x ≤ c) : start * x / c ≤ start := by
  rcases Nat.eq_zero_or_pos c with hc | hc
  · subst hc; simp
  · exact Nat.div_le_of_le_mul (by rw [Nat.mul_comm c]; exact Nat.mul_le_mul_left _ hx)

theorem sum_share (v : Vault) (a : Int) (now : Int) (l : List Seat) :
    sumOf (fun s => due v s + a * (s.coins * now - s.start)) l =
      sumOf (due v) l + a * (sumOf (fun s => s.coins) l * now - sumOf (fun s => s.start) l) := by
  induction l with
  | nil => simp [sumOf]
  | cons s l ih => simp only [sumOf, ih]; grind

theorem sum_congr (f g : Seat → Int) (l : List Seat) (h : ∀ s ∈ l, f s = g s) : sumOf f l = sumOf g l := by
  induction l with
  | nil => rfl
  | cons a l ih =>
    simp only [sumOf, h a (List.mem_cons_self ..), ih fun s hs => h s (List.mem_cons_of_mem _ hs)]

/-- Replacing one seat, when the vault's own totals change by the same amounts. -/
theorem put_sound (v v' : Vault) (h : Sound v) (s s' : Seat) (i : Nat) (hs : v.seats[i]? = some s)
    (hseats : v'.seats = put s' v.seats i) (hnow : v'.now = v.now) (h0 : v'.index0 = v.index0) (h1 : v'.index1 = v.index1)
    (hc : (v'.coins : Int) = v.coins - s.coins + s'.coins) (hst : (v'.start : Int) = v.start - s.start + s'.start)
    (hage : s'.start ≤ s'.coins * v.now) (hfair : 0 ≤ earned v s')
    (hsol : due v s' - due v s ≤ scale * v'.sol - scale * v.sol) : Sound v' := by
  have he : ∀ s, earned v' s = earned v s := fun s => by simp [earned, h0, h1]
  have hd : due v' = due v := by funext s; simp [due, he]
  refine ⟨?_, ?_, ?_, ?_, ?_⟩
  · rw [hseats, sum_put _ s s' _ _ hs, hc, h.coins]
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

/-- Whatever anyone does, the vault stays sound. -/
theorem step_sound (least : Nat) (v : Vault) (h : Sound v) (m : Move) : Sound (step least v m) := by
  cases m with
  | wait t =>
    exact ⟨h.coins, h.start, fun s hs => Nat.le_trans (h.age s hs) (Nat.mul_le_mul_left _ (Nat.le_add_right ..)), h.fair, h.sol⟩
  | join =>
    have e : ∀ s, earned (step least v .join) s = earned v s := fun s => rfl
    have hz : earned v ⟨0, 0, v.index0, v.index1, 0⟩ = 0 := by simp [earned]
    refine ⟨?_, ?_, ?_, ?_, ?_⟩
    · simp only [step, sum_append, sumOf]; have := h.coins; simpa using this
    · simp only [step, sum_append, sumOf]; have := h.start; simpa using this
    · intro s hs
      rcases List.mem_append.mp hs with hs | hs
      · exact h.age s hs
      · simp at hs; subst hs; simp
    · intro s hs; rw [e]
      rcases List.mem_append.mp hs with hs | hs
      · exact h.fair s hs
      · simp only [List.mem_singleton] at hs; subst hs; omega
    · have := h.sol
      show sumOf (due v) (v.seats ++ _) ≤ scale * v.sol
      rw [sum_append]
      simp only [sumOf, due, hz]
      simpa [due] using this
  | putIn i x since =>
    simp only [step]; split
    · exact h
    · rename_i s hs
      split
      · rename_i hle
        have hm := List.mem_of_getElem? hs
        have ⟨z, d⟩ := settled v s (h.fair s hm) (s.coins + x) (s.start + x * since)
        dsimp only [settleUp] at z d ⊢
        refine put_sound v _ h s _ i hs rfl rfl rfl rfl ?_ ?_ ?_ (by rw [z]; omega) (by dsimp only; omega)
        · dsimp only; push_cast; omega
        · dsimp only; push_cast; omega
        · dsimp only; rw [Nat.add_mul]
          exact Nat.add_le_add (h.age s hm) (Nat.mul_le_mul_left _ hle)
      · exact h
  | takeOut i x =>
    simp only [step]; split
    · exact h
    · rename_i s hs
      split
      · rename_i hle
        have hm := List.mem_of_getElem? hs
        have ⟨z, d⟩ := settled v s (h.fair s hm) (s.coins - x) (s.start - s.start * x / s.coins)
        dsimp only [settleUp] at z d ⊢
        have hcut := cut_le s.coins x s.start hle
        have c1 := one_le_sum (fun s => s.coins) v.seats (fun _ _ => by simp) s hm
        have c2 := one_le_sum (fun s => s.start) v.seats (fun _ _ => by simp) s hm
        have hc := h.coins; have hst := h.start
        refine put_sound v _ h s _ i hs rfl rfl rfl rfl ?_ ?_ ?_ (by rw [z]; omega) (by dsimp only; omega)
        · dsimp only; omega
        · dsimp only; omega
        · exact cut_is_fair _ _ _ _ hle (h.age s hm)
      · exact h
  | shareOut p =>
    simp only [step]; split
    · rename_i hw
      generalize ha : p * scale / v.weight = a
      have hW : (v.weight : Int) = v.coins * v.now - v.start := by
        have h1 : 0 < v.weight := by omega
        simp only [Vault.weight] at h1 ⊢; push_cast [Int.ofNat_sub (by omega : v.start ≤ v.coins * v.now)]; rfl
      have haW : (a : Int) * v.weight ≤ p * scale := by
        rw [← ha]; exact_mod_cast Nat.div_mul_le_self (p * scale) v.weight
      have he : ∀ s, earned { v with index0 := v.index0 + a, index1 := v.index1 + a * v.now, sol := v.sol + p, given := v.given + p } s
          = earned v s + a * (s.coins * v.now - s.start) := by
        intro s; simp only [earned]; push_cast; grind
      refine ⟨h.coins, h.start, h.age, ?_, ?_⟩
      · intro s hs; rw [he]
        have h1 := h.fair s hs
        have h2 : (0 : Int) ≤ s.coins * v.now - s.start := by
          have h4 : (s.start : Int) ≤ s.coins * v.now := by exact_mod_cast h.age s hs
          omega
        have h3 := Int.mul_nonneg (Int.natCast_nonneg a) h2
        omega
      · rw [sum_congr _ (fun s => due v s + a * (s.coins * v.now - s.start)) _ (fun s _ => by simp only [due, he]; omega), sum_share]
        rw [← h.coins, ← h.start, ← hW]
        have := h.sol
        simp only; push_cast; rw [Int.mul_add, Int.mul_comm (scale : Int) p]; omega
    · exact h
  | claim i =>
    simp only [step]; split
    · exact h
    · rename_i s hs
      have hm := List.mem_of_getElem? hs
      have ⟨z, d⟩ := settled v s (h.fair s hm) s.coins s.start
      have hall : ∀ s ∈ v.seats, 0 ≤ due v s := fun s hs => by
        have := h.fair s hs; unfold due
        have := Int.mul_nonneg (Int.natCast_nonneg scale) (Int.natCast_nonneg s.owed); omega
      have hone := one_le_sum (due v) v.seats hall s hm
      have hsol := h.sol
      have hd : due v { settleUp v s with coins := s.coins, start := s.start } = scale * ((settleUp v s).owed : Int) := by
        unfold due; rw [z]; simp
      have hle : (settleUp v s).owed ≤ v.sol := by
        have : (scale : Int) * (settleUp v s).owed ≤ scale * v.sol := by omega
        exact_mod_cast Int.le_of_mul_le_mul_left this (by unfold scale; decide)
      have hz : earned v { settleUp v s with owed := 0 } = 0 := by simp [earned, settleUp]
      refine put_sound v _ h s _ i hs rfl rfl rfl rfl ?_ ?_ ?_ (by rw [hz]; omega) ?_
      · simp only [settleUp]; omega
      · simp only [settleUp]; omega
      · exact h.age s hm
      · have e0 : due v { settleUp v s with owed := 0 } = 0 := by unfold due; rw [hz]; simp
        rw [e0]; simp only
        rw [Int.ofNat_sub hle, Int.mul_sub]; omega

theorem run_sound (least : Nat) (ms : List Move) : ∀ v, Sound v → Sound (run least v ms) := by
  induction ms with
  | nil => intro v h; exact h
  | cons m ms ih => intro v h; exact ih _ (step_sound least v h m)

/-- Every vault that can ever exist: any holders, any moves, any order. -/
def Reachable (least : Nat) (v : Vault) : Prop := ∃ ms, v = run least empty ms

theorem reachable_sound {least : Nat} {v : Vault} (h : Reachable least v) : Sound v := by
  obtain ⟨ms, rfl⟩ := h; exact run_sound least ms _ empty_sound

/-! ## Coins -/

/-- The vault holds exactly the coins its holders put in. Nothing is missing, so everyone can leave at once. -/
theorem coins_all_there {least : Nat} {v : Vault} (h : Reachable least v) :
    (v.coins : Int) = sumOf (fun s => s.coins) v.seats := (reachable_sound h).coins

/-- A holder can take out any amount up to all of it, at any moment, and nothing can refuse it. -/
theorem can_always_take_out {least : Nat} {v : Vault} (h : Reachable least v) (i x : Nat) (s : Seat)
    (hs : v.seats[i]? = some s) (hx : x ≤ s.coins) :
    x ≤ v.coins ∧ (step least v (.takeOut i x)).coins = v.coins - x ∧
      ∃ s', (step least v (.takeOut i x)).seats[i]? = some s' ∧ s'.coins = s.coins - x := by
  have h1 := one_le_sum (fun s => s.coins) v.seats (fun _ _ => by simp) s (List.mem_of_getElem? hs)
  have h2 := coins_all_there h
  refine ⟨by omega, ?_⟩
  simp only [step, hs, hx, ite_true]
  exact ⟨trivial, _, put_same _ _ _ _ hs, rfl⟩

/-- The seat a move belongs to. In the program, `takeOut` needs its owner's signature. -/
def Move.seat : Move → Option Nat
  | .putIn i _ _ | .takeOut i _ | .claim i => some i
  | _ => none

/-- Nobody else can touch a holder's coins or what was already worked out for them. -/
theorem others_cannot_touch_it (least : Nat) (v : Vault) (m : Move) (i : Nat) (s : Seat)
    (hs : v.seats[i]? = some s) (hm : m.seat ≠ some i) : (step least v m).seats[i]? = some s := by
  have ne : ∀ j, some j ≠ some i → i ≠ j := fun j h e => h (e ▸ rfl)
  cases m with
  | wait t => exact hs
  | join =>
    have := (List.getElem?_eq_some_iff.mp hs).1
    simp only [step]; rw [List.getElem?_append_left this]; exact hs
  | putIn j x t =>
    simp only [step]; split
    · exact hs
    · split
      · dsimp only; rw [put_other _ _ _ _ (ne j hm)]; exact hs
      · exact hs
  | takeOut j x =>
    simp only [step]; split
    · exact hs
    · split
      · dsimp only; rw [put_other _ _ _ _ (ne j hm)]; exact hs
      · exact hs
  | shareOut p => simp only [step]; split <;> exact hs
  | claim j =>
    simp only [step]; split
    · exact hs
    · dsimp only; rw [put_other _ _ _ _ (ne j hm)]; exact hs

/-! ## Money -/

/-- All that holders are owed, added up, is never more than the SOL in the vault. -/
theorem never_owes_more_than_it_has {least : Nat} {v : Vault} (h : Reachable least v) :
    sumOf (due v) v.seats ≤ scale * v.sol := (reachable_sound h).sol

theorem due_nonneg {v : Vault} (h : Sound v) (s : Seat) (hs : s ∈ v.seats) : 0 ≤ due v s := by
  have := h.fair s hs; unfold due
  have := Int.mul_nonneg (Int.natCast_nonneg scale) (Int.natCast_nonneg s.owed); omega

/-- A claim is always covered, whoever claimed before. -/
theorem claims_are_always_covered {least : Nat} {v : Vault} (h : Reachable least v) (i : Nat) (s : Seat)
    (hs : v.seats[i]? = some s) : (settleUp v s).owed ≤ v.sol := by
  have h := reachable_sound h
  have hm := List.mem_of_getElem? hs
  have ⟨z, d⟩ := settled v s (h.fair s hm) s.coins s.start
  have hone := one_le_sum (due v) v.seats (due_nonneg h) s hm
  have hsol := h.sol
  have hd : due v { settleUp v s with coins := s.coins, start := s.start } = scale * ((settleUp v s).owed : Int) := by
    unfold due; rw [z]; simp
  have : (scale : Int) * (settleUp v s).owed ≤ scale * v.sol := by omega
  exact_mod_cast Int.le_of_mul_le_mul_left this (by unfold scale; decide)

/-- Right after claiming, nothing is left to claim. -/
theorem claiming_twice_pays_once (least : Nat) (v : Vault) (i : Nat) (s : Seat) (hs : v.seats[i]? = some s) :
    ∃ s', (step least v (.claim i)).seats[i]? = some s' ∧ due (step least v (.claim i)) s' = 0 := by
  simp only [step, hs]
  exact ⟨_, put_same _ _ _ _ hs, by simp [due, earned, settleUp]⟩

/-- A claim pays out exactly what was worked out for that seat, and leaves its coins alone. -/
theorem claim_pays_exactly (least : Nat) (v : Vault) (i : Nat) (s : Seat) (hs : v.seats[i]? = some s) :
    (step least v (.claim i)).sol = v.sol - (settleUp v s).owed ∧ (step least v (.claim i)).coins = v.coins ∧
      ∃ s', (step least v (.claim i)).seats[i]? = some s' ∧ s'.coins = s.coins ∧ s'.start = s.start := by
  simp only [step, hs]
  exact ⟨trivial, trivial, _, put_same _ _ _ _ hs, rfl, rfl⟩

theorem rounding (v : Vault) (s : Seat) : due v s < scale * ((settleUp v s).owed : Int) + scale := by
  have h1 := Nat.lt_mul_div_succ (earned v s).toNat (show 0 < scale by unfold scale; decide)
  rw [Nat.mul_add, Nat.mul_one] at h1
  have h2 : ((earned v s).toNat : Int) < scale * ((earned v s).toNat / scale : Nat) + scale := by exact_mod_cast h1
  simp only [due, settleUp]; push_cast at h2 ⊢; rw [Int.mul_add]; omega

/-- Taking coins out, or putting more in, never costs the holder SOL they already earned (less than one lamport can
be lost to rounding each time). -/
theorem moving_coins_keeps_earnings (least : Nat) (v : Vault) (i x since : Nat) (s : Seat) (hs : v.seats[i]? = some s)
    (m : Move) (hm : m = .takeOut i x ∨ m = .putIn i x since) :
    ∃ s', (step least v m).seats[i]? = some s' ∧ due v s < due (step least v m) s' + scale := by
  have hr := rounding v s
  have pos : (0 : Int) < scale := by unfold scale; decide
  rcases hm with rfl | rfl
  · simp only [step, hs]; split
    · refine ⟨_, put_same _ _ _ _ hs, ?_⟩
      simp [due, earned, settleUp] at hr ⊢; exact hr
    · exact ⟨s, hs, by omega⟩
  · simp only [step, hs]; split
    · refine ⟨_, put_same _ _ _ _ hs, ?_⟩
      simp [due, earned, settleUp] at hr ⊢; exact hr
    · exact ⟨s, hs, by omega⟩

/-- All the SOL ever paid out, `given - sol`, comes from fees that were shared out. -/
theorem sol_only_from_fees {least : Nat} {v : Vault} (h : Reachable least v) : v.sol ≤ v.given := by
  obtain ⟨ms, rfl⟩ := h
  have : ∀ (ms : List Move) (v : Vault), v.sol ≤ v.given → (run least v ms).sol ≤ (run least v ms).given := by
    intro ms; induction ms with
    | nil => intro v h; exact h
    | cons m ms ih =>
      intro v h; refine ih _ ?_
      cases m with
      | wait | join => exact h
      | putIn | takeOut => simp only [step]; split <;> (try split) <;> exact h
      | shareOut p => simp only [step]; split <;> (try dsimp only) <;> omega
      | claim => simp only [step]; split <;> (try dsimp only) <;> omega
  exact this ms empty (by simp [empty])

/-- What one sharing adds to a seat: the same amount per coin-second for everybody. -/
def perWeight (v : Vault) (p : Nat) : Nat := p * scale / v.weight

theorem sharing_adds (least : Nat) (v : Vault) (h : Sound v) (p : Nat) (s : Seat) (hs : s ∈ v.seats)
    (hw : 0 < least ∧ least ≤ v.weight) :
    due (step least v (.shareOut p)) s = due v s + perWeight v p * s.weight v.now := by
  have h1 : (s.weight v.now : Int) = s.coins * v.now - s.start := by
    unfold Seat.weight; push_cast [Int.ofNat_sub (h.age s hs)]; rfl
  simp only [step, hw, and_self, ite_true, due, earned, perWeight, h1]
  push_cast; grind

/-- Nobody gets more than their exact share, coins × seconds out of everyone's, and they get at most
1 / 2^80 lamport less per coin-second. For the whole supply held for a century that is under 4 lamports. -/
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

/-- Coins put in now count as the holder's straight away but add no weight, so putting coins in just before fees are
shared earns nothing. -/
theorem new_coins_add_no_weight (least : Nat) (v : Vault) (i x : Nat) (s : Seat) (hs : v.seats[i]? = some s) :
    ∃ s', (step least v (.putIn i x v.now)).seats[i]? = some s' ∧ s'.coins = s.coins + x ∧
      s'.weight v.now = s.weight v.now := by
  simp only [step, hs, Nat.le_refl, ite_true]
  refine ⟨_, put_same _ _ _ _ hs, rfl, ?_⟩
  simp only [Seat.weight, settleUp, Nat.add_mul]; omega

/-- Taking coins out takes at least their part of the weight with them. Coins that move to another wallet start
again from zero, so the same coins can't be counted twice. -/
theorem taking_out_loses_weight (least : Nat) (v : Vault) (i x : Nat) (s : Seat) (hs : v.seats[i]? = some s)
    (hx : x ≤ s.coins) : ∃ s', (step least v (.takeOut i x)).seats[i]? = some s' ∧
      s.coins * s'.weight v.now ≤ (s.coins - x) * s.weight v.now := by
  simp only [step, hs, hx, ite_true]
  refine ⟨_, put_same _ _ _ _ hs, ?_⟩
  simp only [Seat.weight, settleUp]
  have hd := Nat.div_mul_le_self (s.start * x) s.coins
  generalize s.start * x / s.coins = cut at *
  rw [Nat.mul_sub, Nat.mul_sub, Nat.mul_sub]
  have h1 : (s.coins - x) * s.start = s.coins * s.start - s.start * x := by
    rw [Nat.sub_mul, Nat.mul_comm x]
  have h2 : (s.coins - x) * (s.coins * v.now) = s.coins * ((s.coins - x) * v.now) := Nat.mul_left_comm ..
  rw [Nat.mul_comm cut] at hd
  omega

/-- Splitting coins over several wallets earns exactly the same per sharing as keeping them in one. -/
theorem splitting_changes_nothing (v : Vault) (p a b : Nat) :
    perWeight v p * a + perWeight v p * b = perWeight v p * (a + b) := (Nat.mul_add ..).symm

/-! ## The numbers fit -/

structure Fits (least : Nat) (v : Vault) : Prop where
  index0 : v.index0 * least ≤ scale * v.given
  index1 : v.index1 ≤ v.index0 * v.now

theorem step_fits (least : Nat) (v : Vault) (h : Fits least v) (m : Move) : Fits least (step least v m) := by
  cases m with
  | wait t => exact ⟨h.index0, Nat.le_trans h.index1 (Nat.mul_le_mul_left _ (Nat.le_add_right ..))⟩
  | join => exact ⟨h.index0, h.index1⟩
  | putIn i x since => simp only [step]; split; · exact h
                       split <;> exact ⟨h.index0, h.index1⟩
  | takeOut i x => simp only [step]; split; · exact h
                   split <;> exact ⟨h.index0, h.index1⟩
  | shareOut p =>
    simp only [step]; split
    · rename_i hw
      constructor
      · dsimp only
        have h1 : p * scale / v.weight * least ≤ p * scale :=
          Nat.le_trans (Nat.mul_le_mul_left _ hw.2) (Nat.div_mul_le_self _ _)
        rw [Nat.add_mul, Nat.mul_add, Nat.mul_comm scale p]; have := h.index0; omega
      · dsimp only; rw [Nat.add_mul]; have := h.index1; omega
    · exact h
  | claim i => simp only [step]; split; · exact h
               exact ⟨h.index0, h.index1⟩

theorem run_fits (least : Nat) (ms : List Move) : ∀ v, Fits least v → Fits least (run least v ms) := by
  induction ms with
  | nil => intro v h; exact h
  | cons m ms ih => intro v h; exact ih _ (step_fits least v h m)

/-- The smallest weight fees are shared over: 1% of the supply for a day. -/
def leastWeight : Nat := 10_000_000_000_000 * 86_400

/-- The running totals stay inside the program's 128-bit numbers for 136 years and any amount of SOL that fits in a
token account, so the arithmetic can't overflow and lock anyone's coins in. -/
theorem totals_fit {v : Vault} (h : Reachable leastWeight v) (hg : v.given < 2 ^ 64) (ht : v.now < 2 ^ 32) :
    v.index0 < 2 ^ 96 ∧ v.index1 < 2 ^ 128 := by
  obtain ⟨ms, rfl⟩ := h
  have hf := run_fits leastWeight ms empty ⟨by simp [empty], by simp [empty]⟩
  generalize run leastWeight empty ms = v at *
  have h0 : v.index0 < 2 ^ 96 := by
    have h1 := hf.index0
    have h2 : scale * v.given ≤ scale * 2 ^ 64 := Nat.mul_le_mul_left _ (by omega)
    unfold leastWeight scale at *
    omega
  refine ⟨h0, Nat.lt_of_le_of_lt hf.index1 ?_⟩
  calc v.index0 * v.now ≤ 2 ^ 96 * v.now := Nat.mul_le_mul_right _ (by omega)
    _ < 2 ^ 96 * 2 ^ 32 := Nat.mul_lt_mul_of_pos_left ht (by decide)
    _ = 2 ^ 128 := by decide

/-- A worked example: 100 coins for 30 days against 100 coins for 10 days share 10 SOL as 7.5 and 2.5. A third holder
who puts 1,000 coins in at the last moment gets nothing. (Rounding costs each at most one lamport.) -/
example :
    let day := 86_400
    let v := run 1 empty [.join, .join, .join, .putIn 0 100 0, .wait (20 * day), .putIn 1 100 (20 * day), .wait (10 * day),
      .putIn 2 1000 (30 * day), .shareOut 10_000_000_000]
    v.seats.map (fun s => (settleUp v s).owed) = [7_499_999_999, 2_499_999_999, 0] := by decide +kernel

end Launchpad.HolderVault

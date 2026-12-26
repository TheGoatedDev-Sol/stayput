import Launchpad.TeamLock
/-! # Check-ins
The team posts a short signed update. Every post resets a timer, which starts when trading opens.

- More than 4 days since the last post: the team's bag stops unlocking.
- 7 days since the last post: every undecided fee goes to holders, and so do new ones until the team posts again.

Whether anyone clicked in time must not matter, so each fee's owner is worked out from when things happened. These proofs
cover any number of fees and any order of moves. -/
namespace Launchpad.CheckIn

def day : Nat := 86_400
/-- The bag stops unlocking when the last post is older than this. -/
def lateAfter : Nat := 4 * day
/-- Undecided fees go to holders once the last post is this old. -/
def silentAfter : Nat := 7 * day

inductive Owner | undecided | team | holders
deriving DecidableEq, Repr

structure Fee where
  amount : Nat
  /-- What the price check decided, if it has: passed or not, and when. The time is when the checked day ended, not when
  someone asked the program to look. -/
  result : Option (Bool × Nat)
  /-- Set once the program has booked the fee to someone. -/
  booked : Option Owner
deriving DecidableEq, Repr

/-- Times are seconds since trading opened. `last` is the latest post, or 0 if there is none yet. -/
structure State where
  now : Nat
  last : Nat
  fees : List Fee
deriving Repr

def opening : State := ⟨0, 0, []⟩

def State.late (s : State) : Prop := s.last + lateAfter < s.now
def State.silent (s : State) : Prop := s.last + silentAfter ≤ s.now
instance (s : State) : Decidable s.late := Nat.decLt (s.last + lateAfter) s.now
instance (s : State) : Decidable s.silent := Nat.decLe (s.last + silentAfter) s.now

/-- Whose fee it is right now. A fee that passed the price check before the team went silent is the team's. -/
def ownerOf (s : State) (f : Fee) : Owner :=
  match f.booked, f.result with
  | some o, _ => o
  | none, some (true, t) => if t < s.last + silentAfter then .team else .holders
  | none, some (false, _) => .holders
  | none, none => if s.silent then .holders else .undecided

def book (s : State) (f : Fee) : Fee :=
  if ownerOf s f = .undecided then f else { f with booked := some (ownerOf s f) }

inductive Who | team | backup | stranger
deriving DecidableEq, Repr

inductive Move
  | wait (seconds : Nat)
  /-- A trade earns a fee. It counts from here, even while it still sits in the pool. -/
  | earn (amount : Nat)
  /-- The price check reaches a decision about a fee. -/
  | decide (fee : Nat) (passed : Bool)
  /-- Someone asks the program to book a fee. Anyone may, at any time or never. -/
  | book (fee : Nat)
  | post (who : Who)
deriving Repr

def step (s : State) : Move → State
  | .wait t => { s with now := s.now + t }
  | .earn x => { s with fees := s.fees ++ [⟨x, none, none⟩] }
  | .decide i p => { s with fees := s.fees.modify i fun f => if f.result = none then { f with result := some (p, s.now) } else f }
  | .book i => { s with fees := s.fees.modify i (book s) }
  | .post who =>
    if who = .stranger then s
    -- A post after going silent first books every fee, so it can't save any.
    else { s with last := s.now, fees := if s.silent then s.fees.map (book s) else s.fees }

def run (s : State) (ms : List Move) : State := ms.foldl step s

/-! ## What is always true -/

structure Sound (s : State) : Prop where
  last : s.last ≤ s.now
  /-- No decision comes from the future. -/
  dated : ∀ f ∈ s.fees, ∀ p t, f.result = some (p, t) → t ≤ s.now
  booked : ∀ f ∈ s.fees, f.booked ≠ some .undecided

theorem book_result (s : State) (f : Fee) : (book s f).result = f.result ∧ (book s f).amount = f.amount := by
  unfold book; split <;> exact ⟨rfl, rfl⟩

theorem book_booked (s : State) (f : Fee) (h : f.booked ≠ some .undecided) : (book s f).booked ≠ some .undecided := by
  unfold book; split
  · exact h
  · rename_i hn; simpa using hn

theorem mem_modify (l : List Fee) (i : Nat) (g : Fee → Fee) (f : Fee) (h : f ∈ l.modify i g) : f ∈ l ∨ ∃ e ∈ l, f = g e := by
  obtain ⟨j, hj⟩ := List.mem_iff_getElem?.mp h
  rw [List.getElem?_modify] at hj
  cases he : l[j]? with
  | none => simp [he] at hj
  | some e =>
    have hm := List.mem_of_getElem? he
    simp only [he, Option.map_eq_map, Option.map_some, Option.some.injEq] at hj
    split at hj
    · exact Or.inr ⟨e, hm, hj.symm⟩
    · exact Or.inl (hj ▸ hm)

theorem step_sound (s : State) (h : Sound s) (m : Move) : Sound (step s m) := by
  cases m with
  | wait t => exact ⟨Nat.le_trans h.last (Nat.le_add_right ..), fun f hf p x hr => Nat.le_trans (h.dated f hf p x hr) (Nat.le_add_right ..), h.booked⟩
  | earn x =>
    refine ⟨h.last, ?_, ?_⟩ <;> intro f hf <;> rcases List.mem_append.mp hf with hf | hf
    · exact h.dated f hf
    · simp only [List.mem_singleton] at hf; subst hf; intro p t hr; cases hr
    · exact h.booked f hf
    · simp only [List.mem_singleton] at hf; subst hf; simp
  | decide i p =>
    refine ⟨h.last, ?_, ?_⟩ <;> intro f hf <;> rcases mem_modify _ _ _ _ hf with hf | ⟨e, he, rfl⟩
    · exact h.dated f hf
    · intro q t hr; split at hr
      · simp only [Option.some.injEq, Prod.mk.injEq] at hr; exact Nat.le_of_eq hr.2.symm
      · exact h.dated e he q t hr
    · exact h.booked f hf
    · split <;> exact h.booked e he
  | book i =>
    refine ⟨h.last, ?_, ?_⟩ <;> intro f hf <;> rcases mem_modify _ _ _ _ hf with hf | ⟨e, he, rfl⟩
    · exact h.dated f hf
    · intro q t hr; rw [(book_result s e).1] at hr; exact h.dated e he q t hr
    · exact h.booked f hf
    · exact book_booked s e (h.booked e he)
  | post who =>
    simp only [step]; split
    · exact h
    · refine ⟨Nat.le_refl _, ?_, ?_⟩ <;> intro f hf <;> dsimp only at hf <;> split at hf
      · obtain ⟨e, he, rfl⟩ := List.mem_map.mp hf
        intro q t hr; rw [(book_result s e).1] at hr; exact h.dated e he q t hr
      · exact h.dated f hf
      · obtain ⟨e, he, rfl⟩ := List.mem_map.mp hf; exact book_booked s e (h.booked e he)
      · exact h.booked f hf

theorem opening_sound : Sound opening := ⟨Nat.le_refl _, by simp [opening], by simp [opening]⟩

theorem run_sound (ms : List Move) : ∀ s, Sound s → Sound (run s ms) := by
  induction ms with
  | nil => intro s h; exact h
  | cons m ms ih => intro s h; exact ih _ (step_sound s h m)

/-! ## Fees -/

/-- Once the team has been silent for 7 days, no fee is left undecided. -/
theorem silence_leaves_nothing_undecided (s : State) (h : Sound s) (hs : s.silent) (f : Fee) (hf : f ∈ s.fees) :
    ownerOf s f ≠ .undecided := by
  have hb := h.booked f hf
  cases e : f.booked with
  | some o => intro c; simp only [ownerOf, e] at c; subst c; exact hb e
  | none =>
    cases r : f.result with
    | none => simp [ownerOf, e, r, hs]
    | some q =>
      obtain ⟨p, t⟩ := q
      cases p
      · simp [ownerOf, e, r]
      · simp only [ownerOf, e, r]; split <;> simp

/-- A fee the price check hasn't passed by then goes to holders, new fees included. -/
theorem silence_pays_holders (s : State) (hs : s.silent) (f : Fee) (hb : f.booked = none) (hr : f.result = none) :
    ownerOf s f = .holders := by simp [ownerOf, hb, hr, hs]

theorem owner_after_booking (s s' : State) (f : Fee) (h : ownerOf s f ≠ .undecided) : ownerOf s' (book s f) = ownerOf s f := by
  unfold book; rw [ite_eq_right h]; rfl

theorem booking_changes_nothing (s : State) (f : Fee) : ownerOf s (book s f) = ownerOf s f := by
  by_cases h : ownerOf s f = .undecided
  · unfold book; rw [ite_eq_left h]
  · exact owner_after_booking s s f h

/-- **Decided is final.** Once a fee is the team's or the holders', no move by anyone ever changes that. -/
theorem decided_is_final (s : State) (h : Sound s) (m : Move) (i : Nat) (f : Fee) (hf : s.fees[i]? = some f)
    (hd : ownerOf s f ≠ .undecided) :
    ∃ f', (step s m).fees[i]? = some f' ∧ f'.amount = f.amount ∧ ownerOf (step s m) f' = ownerOf s f := by
  have hm := List.mem_of_getElem? hf
  cases m with
  | wait t =>
    refine ⟨f, hf, rfl, ?_⟩
    simp only [step]; unfold ownerOf at hd ⊢; split
    · rfl
    · rfl
    · rfl
    · rename_i e1 e2
      simp only [e1, e2] at hd
      by_cases hs : s.silent
      · have : State.silent { s with now := s.now + t } := Nat.le_trans hs (Nat.le_add_right ..)
        simp [this, hs]
      · simp [hs] at hd
  | earn x =>
    have := (List.getElem?_eq_some_iff.mp hf).1
    exact ⟨f, by simp only [step]; rw [List.getElem?_append_left this]; exact hf, rfl, rfl⟩
  | decide j p =>
    simp only [step]
    by_cases e : j = i
    · subst e
      refine ⟨if f.result = none then { f with result := some (p, s.now) } else f, by simp [hf], by split <;> rfl, ?_⟩
      split
      · rename_i hr
        cases hb : f.booked with
        | some o => simp [ownerOf, hb]
        | none =>
          have hs : s.silent := by
            by_cases hs : s.silent
            · exact hs
            · simp [ownerOf, hb, hr, hs] at hd
          have hs' : ¬ s.now < s.last + silentAfter := Nat.not_lt.mpr hs
          cases p <;> simp [ownerOf, hb, hr, hs, hs']
      · rfl
    · exact ⟨f, by simp [hf, e], rfl, rfl⟩
  | book j =>
    simp only [step]
    by_cases e : j = i
    · subst e
      exact ⟨book s f, by simp [hf], (book_result s f).2, booking_changes_nothing s f⟩
    · exact ⟨f, by simp [hf, e], rfl, rfl⟩
  | post who =>
    simp only [step]; split
    · exact ⟨f, hf, rfl, rfl⟩
    · by_cases hs : s.silent
      · exact ⟨book s f, by simp [hs, hf], (book_result s f).2, owner_after_booking s _ f hd⟩
      · refine ⟨f, by simp [hs, hf], rfl, ?_⟩
        have hl := h.last
        unfold ownerOf at hd ⊢; split
        · rfl
        · rename_i t _ e
          have ht := h.dated f hm _ _ e
          have h1 : s.now < s.last + silentAfter := Nat.not_le.mp hs
          rw [ite_eq_left (by show t < s.now + silentAfter; unfold silentAfter day; omega), ite_eq_left (by omega)]
        · rfl
        · rename_i e1 e2; simp [e1, e2, hs] at hd

/-- The same over any number of moves. -/
theorem decided_is_final_forever (ms : List Move) : ∀ (s : State), Sound s → ∀ (i : Nat) (f : Fee), s.fees[i]? = some f →
    ownerOf s f ≠ .undecided → ∃ f', (run s ms).fees[i]? = some f' ∧ f'.amount = f.amount ∧ ownerOf (run s ms) f' = ownerOf s f := by
  induction ms with
  | nil => intro s _ i f hf _; exact ⟨f, hf, rfl, rfl⟩
  | cons m ms ih =>
    intro s h i f hf hd
    obtain ⟨f', a, b, c⟩ := decided_is_final s h m i f hf hd
    obtain ⟨f'', a', b', c'⟩ := ih (step s m) (step_sound s h m) i f' a (by rw [c]; exact hd)
    exact ⟨f'', a', b'.trans b, c'.trans c⟩

/-- **A late post saves nothing.** A fee still open when the team has been silent for 7 days is the holders' for good, even
if the team posts right after, and whether or not anyone had booked it. -/
theorem late_post_saves_nothing (s : State) (h : Sound s) (hs : s.silent) (i : Nat) (f : Fee) (hf : s.fees[i]? = some f)
    (hb : f.booked = none) (hr : f.result = none) (ms : List Move) :
    ∃ f', (run s (.post .team :: ms)).fees[i]? = some f' ∧ f'.amount = f.amount ∧
      ownerOf (run s (.post .team :: ms)) f' = .holders := by
  have ho := silence_pays_holders s hs f hb hr
  obtain ⟨f', a, b, c⟩ := decided_is_final_forever (.post .team :: ms) s h i f hf (by rw [ho]; simp)
  exact ⟨f', a, b, c.trans ho⟩

/-- **A fee that passes before the team goes silent stays the team's,** even if nobody books it until much later. -/
theorem passed_in_time_stays_the_teams (s : State) (h : Sound s) (hs : ¬ s.silent) (i : Nat) (f : Fee)
    (hf : s.fees[i]? = some f) (hb : f.booked = none) (hr : f.result = none) (ms : List Move) :
    ∃ f', (run s (.decide i true :: ms)).fees[i]? = some f' ∧ f'.amount = f.amount ∧
      ownerOf (run s (.decide i true :: ms)) f' = .team := by
  have h1 : s.now < s.last + silentAfter := Nat.not_le.mp hs
  have ho : ownerOf (step s (.decide i true)) { f with result := some (true, s.now) } = .team := by simp [ownerOf, step, hb, h1]
  obtain ⟨f', a, b, c⟩ := decided_is_final_forever ms (step s (.decide i true)) (step_sound s h _) i
    { f with result := some (true, s.now) } (by simp [step, hf, hr]) (by rw [ho]; simp)
  exact ⟨f', a, b, c.trans ho⟩

/-- A post in time decides nothing. Posting alone never pays the team. -/
theorem post_in_time_changes_no_fee (s : State) (h : Sound s) (hs : ¬ s.silent) (who : Who) (f : Fee) (hf : f ∈ s.fees) :
    (step s (.post who)).fees = s.fees ∧ ownerOf (step s (.post who)) f = ownerOf s f := by
  cases who with
  | stranger => exact ⟨rfl, rfl⟩
  | team | backup =>
    refine ⟨by simp [step, hs], ?_⟩
    obtain ⟨i, hi⟩ := List.mem_iff_getElem?.mp hf
    by_cases hd : ownerOf s f = .undecided
    · have hn : ¬ State.silent { s with last := s.now } := by
        simp only [State.silent, silentAfter, day]; omega
      have hb := h.booked f hf
      have h1 : s.now < s.last + silentAfter := Nat.not_le.mp hs
      revert hd; simp only [step, hs, ite_false]; unfold ownerOf; split
      · intro hd; exact rfl
      · intro hd; split at hd <;> simp at hd
      · intro hd; simp at hd
      · intro _; simp [hs, hn]
    · obtain ⟨f', a, _, c⟩ := decided_is_final s h (.post .team) i f hi hd
      have : f' = f := by simp only [step, hs, ite_false] at a; simpa [hi] using a.symm
      subst this; exact c

/-- After coming back, new fees are open to the team again. -/
theorem coming_back_works (s : State) (x : Nat) :
    ownerOf (run s [.post .team, .earn x]) ⟨x, none, none⟩ = .undecided := by
  have : ¬ State.silent (run s [.post .team, .earn x]) := by
    simp [run, step, State.silent, silentAfter, day]
  simp [ownerOf, this]

/-! ## Posting -/

/-- A stranger can't post for the team. -/
theorem strangers_cannot_post (s : State) : step s (.post .stranger) = s := rfl

/-- Posting many times at once is worth exactly one post, so posts can't be saved up. -/
theorem posts_cannot_be_saved_up (s : State) (a b : Who) (ha : a ≠ .stranger) (hb : b ≠ .stranger) :
    (run s [.post a, .post b]).last = (step s (.post a)).last := by simp [run, step, ha, hb]

/-! ## The team's bag -/

/-- The latest post at second `t`, from the times of all posts. The timer starts at 0, when trading opens. -/
def latest (posts : List Nat) (t : Nat) : Nat := (posts.filter (· ≤ t)).foldl max 0

/-- A day is up to date if the last post was never more than 4 days old at any second of it. -/
def upToDate (posts : List Nat) (d : Nat) : Bool := (List.range day).all fun x => decide (d * day + x ≤ latest posts (d * day + x) + lateAfter)

theorem le_foldl_max (l : List Nat) : ∀ a, a ≤ l.foldl max a ∧ ∀ p ∈ l, p ≤ l.foldl max a := by
  induction l with
  | nil => intro a; simp
  | cons b l ih =>
    intro a; have h := ih (max a b)
    refine ⟨Nat.le_trans (Nat.le_max_left ..) h.1, fun p hp => ?_⟩
    rcases List.mem_cons.mp hp with rfl | hp
    · exact Nat.le_trans (Nat.le_max_right ..) h.1
    · exact h.2 p hp

theorem foldl_max_mem (l : List Nat) : ∀ a, l.foldl max a = a ∨ l.foldl max a ∈ l := by
  induction l with
  | nil => intro a; exact Or.inl rfl
  | cons b l ih =>
    intro a; rcases ih (max a b) with h | h
    · rw [List.foldl_cons, h]
      rcases Nat.le_total a b with c | c
      · rw [Nat.max_eq_right c]; exact Or.inr (List.mem_cons_self ..)
      · exact Or.inl (Nat.max_eq_left c)
    · exact Or.inr (List.mem_cons_of_mem _ h)

/-- **Late at any point in a day means that day unlocks nothing,** whatever the price does. Late means no post in the last
4 days, once trading has been open that long. -/
theorem late_day_unlocks_nothing (t : LockTerms) (days : List BagDay) (h : t.lockDays ≤ days.length) (good : Bool)
    (posts : List Nat) (d x : Nat) (hx : x < day) (ho : lateAfter < d * day + x)
    (hl : ∀ p ∈ posts, p ≤ d * day + x → p + lateAfter < d * day + x) :
    unlocked t (goodDays t (days ++ [⟨good, upToDate posts d⟩])) = unlocked t (goodDays t days) := by
  have hn : latest posts (d * day + x) + lateAfter < d * day + x := by
    unfold latest
    rcases foldl_max_mem (posts.filter (· ≤ d * day + x)) 0 with e | e
    · rw [e]; omega
    · have m := List.mem_filter.mp e
      exact hl _ m.1 (by simpa using m.2)
  have : upToDate posts d = false := by
    unfold upToDate; rw [List.all_eq_false]
    exact ⟨x, List.mem_range.mpr hx, by simp only [decide_eq_true_eq]; omega⟩
  rw [this]; exact missed_check_in_pauses t days h good

/-- If there is a post in the 4 days before every second of a day, that day isn't held back. -/
theorem posting_every_4_days_is_enough (posts : List Nat) (d : Nat)
    (h : ∀ x < day, ∃ p ∈ posts, p ≤ d * day + x ∧ d * day + x ≤ p + lateAfter) : upToDate posts d = true := by
  unfold upToDate; rw [List.all_eq_true]; intro x hx
  obtain ⟨p, hp, h1, h2⟩ := h x (List.mem_range.mp hx)
  have := (le_foldl_max (posts.filter (· ≤ d * day + x)) 0).2 p (List.mem_filter.mpr ⟨hp, by simpa using h1⟩)
  simp only [decide_eq_true_eq]; unfold latest; omega

/-- A post after a day is over can't repair that day. -/
theorem later_posts_repair_nothing (posts : List Nat) (d p : Nat) (hp : (d + 1) * day ≤ p) :
    upToDate (p :: posts) d = upToDate posts d := by
  have key : ∀ x < day, latest (p :: posts) (d * day + x) = latest posts (d * day + x) := by
    intro x hx; have : ¬ p ≤ d * day + x := by rw [Nat.add_mul] at hp; omega
    unfold latest; rw [List.filter_cons]; simp [this]
  unfold upToDate; rw [Bool.eq_iff_iff, List.all_eq_true, List.all_eq_true]
  constructor <;> intro h x hx <;> have := h x hx <;> rw [key x (List.mem_range.mp hx)] at * <;> exact this

/-- The bag always stops before any fee is lost, so the first warning costs the team no money. -/
theorem warning_comes_first (s : State) (h : s.silent) : s.late := by
  unfold State.silent State.late silentAfter lateAfter day at *; omega

/-- A worked example. A fee passes on day 2 and nobody books it. Another is still open when the team goes silent on day 7.
A third is earned on day 8. The team posts on day 9 and earns a fourth, and the price check passes everything it can. -/
example :
    let s := run opening [.earn 10, .earn 20, .wait (2 * day), .decide 0 true, .wait (6 * day), .earn 30, .wait day,
      .post .stranger, .post .backup, .earn 40, .decide 1 true, .decide 2 true, .decide 3 true]
    s.fees.map (fun f => (f.amount, ownerOf s f)) = [(10, .team), (20, .holders), (30, .holders), (40, .team)] := by decide +kernel

/-- Exactly at the limits: fine at 4 days, late one second after, silent at 7 days and not one second before. -/
example : ¬ (⟨4 * day, 0, []⟩ : State).late ∧ (⟨4 * day + 1, 0, []⟩ : State).late ∧
    ¬ (⟨7 * day - 1, 0, []⟩ : State).silent ∧ (⟨7 * day, 0, []⟩ : State).silent := by decide +kernel

end Launchpad.CheckIn

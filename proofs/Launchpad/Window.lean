import Launchpad.Opening
/-! # Opening window
Buys are checked once, when they happen. SOL can be added but not withdrawn, so the total only grows
and a buy that was within the cap can never end up over it. Amounts are in lamports. -/
namespace Launchpad

/-- A wallet may hold up to 2 SOL, or 4% of the SOL in so far (2% of supply), whichever is more. -/
def withinCap (walletSol total : Nat) : Prop := walletSol ≤ 2000000000 ∨ 25 * walletSol ≤ total
instance (w t : Nat) : Decidable (withinCap w t) := by unfold withinCap; infer_instance

structure Window where
  total : Nat
  team : Nat
  wallet : Nat → Nat

def Window.start : Window := ⟨0, 0, fun _ => 0⟩

inductive Buy
  | wallet (id sol : Nat)
  | team (sol : Nat)

/-- A buy over the cap is rejected and changes nothing. -/
def Window.step (w : Window) : Buy → Window
  | .wallet i s =>
    if withinCap (w.wallet i + s) (w.total + s) then
      ⟨w.total + s, w.team, fun j => if j = i then w.wallet i + s else w.wallet j⟩
    else w
  | .team s =>
    if 5 * (w.team + s) ≤ 2 * (w.total + s) then ⟨w.total + s, w.team + s, w.wallet⟩ else w

def Window.ok (w : Window) : Prop := (∀ i, withinCap (w.wallet i) w.total) ∧ 5 * w.team ≤ 2 * w.total

theorem step_ok (w : Window) (b : Buy) (h : w.ok) : (w.step b).ok := by
  obtain ⟨hw, ht⟩ := h
  cases b with
  | wallet i s =>
    unfold Window.step; simp only
    split
    · rename_i hc
      refine ⟨fun j => ?_, by simp only; omega⟩
      simp only
      split
      · exact hc
      · have := hw j; unfold withinCap at *; omega
    · exact ⟨hw, ht⟩
  | team s =>
    unfold Window.step; simp only
    split
    · rename_i hc
      refine ⟨fun j => ?_, by simpa using hc⟩
      have := hw j; unfold withinCap at *; simp only; omega
    · exact ⟨hw, ht⟩

/-- The caps hold after any sequence of buys, with nothing ever sent back. -/
theorem caps_always_hold (buys : List Buy) : (buys.foldl Window.step Window.start).ok := by
  suffices ∀ w : Window, w.ok → (buys.foldl Window.step w).ok from
    this _ ⟨fun _ => Or.inl (by simp [Window.start]), by simp [Window.start]⟩
  induction buys with
  | nil => intro w h; exact h
  | cons b bs ih => intro w h; exact ih _ (step_ok w b h)

/-- At launch, if 50 SOL or more came in, no wallet gets over 2% of supply. -/
theorem no_wallet_over_2_percent (buys : List Buy) (half i : Nat)
    (hbig : 50000000000 ≤ (buys.foldl Window.step Window.start).total) :
    let w := buys.foldl Window.step Window.start
    100 * saleTokens half w.total (w.wallet i) ≤ 2 * (2 * half) := by
  have h := (caps_always_hold buys).1 i
  revert hbig h
  generalize buys.foldl Window.step Window.start = w
  intro hbig h
  have h2 : 25 * w.wallet i ≤ 1 * w.total := by unfold withinCap at h; omega
  have := share_capped half w.total (w.wallet i) 25 1 (by omega) h2
  simp only
  omega

/-- The team's public wallet never gets over 20% of supply. -/
theorem team_never_over_20_percent (buys : List Buy) (half : Nat)
    (hpos : 0 < (buys.foldl Window.step Window.start).total) :
    let w := buys.foldl Window.step Window.start
    100 * saleTokens half w.total w.team ≤ 20 * (2 * half) :=
  team_cap_is_20_percent half _ _ hpos (caps_always_hold buys).2

/-- Topping up works: 2 SOL in is full at 50 SOL total, but has room again at 100 SOL. -/
theorem room_grows_as_others_join :
    ¬ withinCap 3000000000 51000000000 ∧ withinCap 4000000000 100000000000 := by decide

end Launchpad

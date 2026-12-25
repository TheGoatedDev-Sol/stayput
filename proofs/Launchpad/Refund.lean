/-! # Emergency refund
If a coin still hasn't launched 3 days after its window closes, buyers take back what they put in.
Amounts are in lamports and times in seconds. -/
namespace Launchpad

def threeDays : Nat := 259200
def canLaunch (close now : Nat) : Prop := close ≤ now ∧ now < close + threeDays
def canRefund (close now : Nat) : Prop := close + threeDays ≤ now

/-- Launching and refunding are never possible at the same time. -/
theorem launch_and_refund_never_overlap (close now : Nat) : ¬ (canLaunch close now ∧ canRefund close now) := by
  unfold canLaunch canRefund; omega

/-- Once refunds open, launching is over for good. -/
theorem no_launch_after_refunds_open (close now later : Nat) (h : canRefund close now) (hl : now ≤ later) :
    ¬ canLaunch close later := by
  unfold canLaunch canRefund at *; omega

/-- Once the window has closed there is always exactly one way forward, so SOL can't get stuck. -/
theorem always_a_way_forward (close now : Nat) (h : close ≤ now) : canLaunch close now ∨ canRefund close now := by
  unfold canLaunch canRefund; omega

/-- Whatever order people are refunded in, the vault still holds enough for the next one in full,
and what is left is exactly what the rest are owed. -/
theorem refund_always_covered (buys done rest : List Nat) (next : Nat) (h : (done ++ next :: rest).Perm buys) :
    next ≤ buys.sum - done.sum ∧ buys.sum - done.sum - next = rest.sum := by
  have hs := h.sum_nat
  simp only [List.sum_append, List.sum_cons] at hs
  omega

end Launchpad

import Launchpad.HolderVault
/-! Replays the histories printed by `crates/holder-vault/examples/random_runs.rs` with the proven `step`, and stops at the
first difference in the vault, any seat, any payment, or whether a move was allowed.
Run with `lake env lean --run VaultCheck.lean < file`. -/
open Launchpad.HolderVault

def allowed (v : Vault) : Move → Bool
  | .activate i => v.seats[i]?.any fun s => !s.counted && s.since + launchRules.wait ≤ v.now
  | .takeOut who i x => v.seats[i]?.any fun s => who == s.owner && x ≤ s.coins
  | .shareOut => launchRules.leastCoins ≤ v.counted && launchRules.leastWeight ≤ v.weight
  | _ => true

def showSeat (s : Seat) : String :=
  s!"{s.owner} {s.coins} {s.since} {if s.counted then 1 else 0} {s.seen0} {s.seen1} {s.owed}"
def showVault (v : Vault) : String :=
  s!"{v.coins} {v.counted} {v.start} {v.index0} {v.index1} {v.waiting} {v.sol} {v.arrived} {v.paid}"

partial def loop (h : IO.FS.Stream) (v : Vault) (n paid refused : Nat) : IO (Nat × Nat × Nat) := do
  let line ← h.getLine
  if line.isEmpty then return (n, paid, refused)
  let line := line.trimAscii.toString
  let bad {α} (why : String) : IO α := throw <| IO.userError s!"different after {n} moves: {why}\n  {line}\n  proven model: {showVault v} | {" | ".intercalate (v.seats.map showSeat)}"
  let go (m : Move) (ok : String := "1") : IO (Nat × Nat × Nat) := do
    if allowed v m ≠ (ok == "1") then bad "whether the move is allowed"
    loop h (step launchRules v m) (n + 1) paid (if ok == "1" then refused else refused + 1)
  match (line.splitOn " ").map fun w => (w, w.toNat?.getD 0) with
  | ("O", _) :: coins => loop h (opening ((List.range coins.length).zip (coins.map (·.2)))) n paid refused
  | [("W", _), (_, t)] => go (.wait t)
  | [("P", _), (_, who), (_, x)] => go (.putIn who x)
  | [("A", _), (_, i), (ok, _)] => go (.activate i) ok
  | [("T", _), (_, who), (_, i), (_, x), (ok, _)] => go (.takeOut who i x) ok
  | [("F", _), (_, p)] => go (.feesArrive p)
  | [("S", _), (ok, _)] => go .shareOut ok
  | [("C", _), (_, i), (_, p)] =>
    let v' := step launchRules v (.claim i)
    if v'.paid - v.paid ≠ p then bad "the amount paid"
    loop h v' (n + 1) (paid + (if p = 0 then 0 else 1)) refused
  | ("=", _) :: _ =>
    match line.splitOn " | " with
    | first :: seats =>
      if first ≠ "= " ++ showVault v then bad "the vault"
      if seats.length ≠ v.seats.length then bad "the number of seats"
      for (got, s) in seats.zip v.seats do if got ≠ "-" ∧ got ≠ showSeat s then bad s!"a seat, {got}"
      loop h v n paid refused
    | [] => bad "unreadable"
  | _ => bad "unreadable"

def main : IO UInt32 := do
  let (n, paid, refused) ← loop (← IO.getStdin) (opening []) 0 0 0
  IO.println s!"{n} moves match the proven model, with {paid} payments and {refused} refused moves"
  return if n = 0 then 1 else 0

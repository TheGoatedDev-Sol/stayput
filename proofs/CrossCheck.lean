import Launchpad.Recorder
/-! Reads the `D` lines printed by `crates/price-check/examples/random_runs.rs` and compares each decision with the
proven `decideFee`. Run with `lake env lean --run CrossCheck.lean < file`. -/
open Launchpad
def name : Status → String | .pending => "pending" | .team => "team" | .holders => "holders"
partial def loop (h : IO.FS.Stream) (n : Nat) : IO Nat := do
  let line ← h.getLine
  if line.isEmpty then return n
  match (line.trimAscii.toString.splitOn " ").filter (· ≠ "") with
  | "D" :: want :: mark :: days =>
    let got := name (decideFee mark.toNat! (days.map String.toNat!))
    if got ≠ want then throw <| IO.userError s!"different: {line} proven rule says {got}"
    loop h (n + 1)
  | _ => loop h n
def main : IO UInt32 := do
  let n ← loop (← IO.getStdin) 0
  IO.println s!"{n} decisions match the proven rule"
  return if n = 0 then 1 else 0

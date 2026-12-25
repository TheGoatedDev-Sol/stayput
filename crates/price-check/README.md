# Price check logic

The rules in [Price check](../../docs/price-check.md) as plain Rust, with no Solana code, no dependencies and no unsafe
code. The Solana program calls it.

```
cargo test
cargo run --release --example random_runs 30 1 > runs.txt
python cross_check.py < runs.txt                                   # a separate, simpler version of the rules
cd ../../proofs && lake env lean --run CrossCheck.lean < ../crates/price-check/runs.txt   # the proven rule
```

On 25 December 2026 all three agreed on about 461,000 steps and 7,200 decisions. We also planted 28 bugs one at a time, and
the tests and cross-check caught every one, while an unmodified copy passed.

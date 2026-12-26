# Holder vault logic

The rules in [Holder vault](../../docs/holder-vault.md) as plain Rust, with no Solana code, no dependencies and no unsafe
code. The Solana program calls it.

```
cargo test
cargo run --release --example random_runs 100 1 > runs.txt
cd ../../proofs && lake build && lake env lean --run VaultCheck.lean < ../crates/holder-vault/runs.txt
```

The last line replays every move through the model in `proofs/Launchpad/HolderVault.lean`, the same one the proofs are
about. It compares the whole vault, every deposit, every payment and whether each move was allowed.

On 26 December 2026 they agreed on about 100,000 random moves. We also planted 40 bugs one at a time, and the tests or the
replay caught every one, while an unmodified copy passed.

Taking coins out and claiming never read the clock. Taking coins out can only be refused if someone isn't the owner or asks
for more than the deposit has.

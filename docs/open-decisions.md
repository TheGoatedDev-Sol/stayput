# Open decisions

To settle before writing the Solana program.

| Decision | Starting point |
|---|---|
| Starting wallet cap | 2 SOL, then 2% of supply. Not tested, and its dollar value moves with SOL |
| How linked wallets are detected | Shared funding source |
| Pool program | Our own, since the price check needs a hook into every trade |
| Program upgrade control | Multisig with a delay, then locked |

## Next steps

1. Collect more slow-rug examples and rerun the backtest.
2. Get legal review of the opening and holder payouts.
3. Write the Solana program against the rules proved in `proofs/`.
4. Test on devnet, then get an outside audit.

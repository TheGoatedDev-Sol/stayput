# Open decisions

To settle before writing the Solana program.

| Decision | Starting point |
|---|---|
| Share of supply in the opening | Half, with the other half in the trading pool |
| Opening minimum | Set per launch, shown before the opening starts |
| Wallet cap | 1% of supply, except the team's public wallet |
| How linked wallets are detected | Shared funding source, shown as a warning and not an automatic ban |
| Pool program | Our own, since the price check needs a hook into every trade |
| What counts as a check-in | A message signed by the team's public wallet |
| Program upgrade control | Multisig with a delay, then locked |

## Next steps

1. Collect more slow-rug examples and rerun the backtest.
2. Get legal review of the opening and holder payouts.
3. Write the Solana program against the rules proved in `proofs/`.
4. Test on devnet, then get an outside audit.

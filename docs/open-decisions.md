# Open decisions

To settle before writing the Solana program.

| Decision | Starting point |
|---|---|
| Share of supply in the opening | Half, with the other half in the trading pool |
| Opening minimum | Set per launch, shown before the opening starts |
| Wallet cap | 1% of supply, except the team's public wallet |
| How linked wallets are detected | Shared funding source, shown as a warning and not an automatic ban |
| Price source for checks | Average from the coin's own pool, resistant to short spikes |
| Days with no trades | Last traded price carries over |
| Who runs daily checks | Anyone can trigger them, so payouts don't depend on Stay Put's servers |
| What counts as a check-in | A message signed by the team's public wallet |
| Program upgrade control | Multisig with a delay, then locked |

## Next steps

1. Collect more slow-rug examples and rerun the backtest.
2. Get legal review of the opening and holder payouts.
3. Write the Solana program against the rules proved in `proofs/`.
4. Test on devnet, then get an outside audit.

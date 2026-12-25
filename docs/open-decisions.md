# Open decisions

To settle before writing the Solana program.

| Decision | Starting point |
|---|---|
| Where sale money goes | All of it into locked liquidity |
| Tokens set aside for liquidity | Equal to the tokens sold, which keeps the opening price the same as the sale price |
| Sale minimum and length | Set per launch, 24 to 48 hours |
| Wallet cap | 1% of supply, except the team's public wallet |
| How linked wallets are detected | Shared funding source, shown as a warning and not an automatic ban |
| Price source for checks | Average from the coin's own pool, resistant to short spikes |
| Days with no trades | Last traded price carries over |
| How holders are paid their regular share when the team locks under 10% | Claimable, using the same weights as forfeited fees |
| Who runs daily checks | Anyone can trigger them, so payouts don't depend on Stay Put's servers |
| What counts as a check-in | A message signed by the team's public wallet |
| Program upgrade control | Multisig with a delay, then locked |

## Next steps

1. Collect more slow-rug examples and rerun the backtest.
2. Get legal review of the sale and holder payouts.
3. Write the Solana program against the rules proved in `proofs/`.
4. Test on devnet, then get an outside audit.

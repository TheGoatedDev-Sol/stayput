# Open decisions

To settle before writing the Solana program.

| Decision | Starting point |
|---|---|
| Starting wallet cap | 2 SOL, then 2% of supply. Not tested, and its dollar value moves with SOL |
| Map provider after launch | Bubblemaps or InsightX. Terms and cost not checked yet |
| Linked-wallet check during the window | Flag wallets funded by the same source. Ask both providers if they can map a list of buyers |
| Total fee | 1.25%. At that level most teams would earn more on pump.fun. 1.50% with 1.00% to the team is the main alternative. See [Economics](economics.md#compared-with-pumpfun) |
| How new versions are introduced | Published publicly at least 7 days before new coins can use them |

## Next steps

1. Collect more slow-rug examples and rerun the backtest.
2. Get legal review of the opening and holder payouts.
3. Write the Solana program against the rules proved in `proofs/`.
4. Test on devnet, then get an outside audit.

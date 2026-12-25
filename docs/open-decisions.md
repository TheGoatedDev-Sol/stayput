# Open decisions

To settle before writing the Solana program.

| Decision | Starting point |
|---|---|
| Starting wallet cap | 2 SOL, then 2% of supply. Not tested, and its dollar value moves with SOL |
| Map provider after launch | Bubblemaps or InsightX. Terms and cost not checked yet |
| Linked-wallet check during the window | Flag wallets funded by the same source. Ask both providers if they can map a list of buyers |
| Refund if the pool can't be created | Buyers can take their SOL back if a launch hasn't gone through some days after its window closes. Number of days not decided |
| When trading opens | Straight after launch, or a few minutes later so everyone has their coins first. Both work on Meteora |
| Fee split on our own pool | Not decided. Meteora's 0.30% would be freed up, for a lower fee or for something else |
| How new versions are introduced | Published publicly at least 7 days before new coins can use them |

## Next steps

1. Collect more slow-rug examples and rerun the backtest.
2. Get legal review of the opening and holder payouts.
3. Write the Solana program against the rules proved in `proofs/`.
4. Test on devnet, then get an outside audit.

# Risks

## Known attacks

| Attack | What the design does | What is left |
|---|---|---|
| Team dumps from hidden wallets | The price falls, so its fees are forfeited and its public bag stays locked | A large enough hidden bag still profits |
| Team dumps a hidden bag right at launch | All opening SOL is in the pool, so this always loses money | None, unless later buyers push the price up first |
| Someone creates the coin's pool first to block a launch | The coin doesn't exist until the transaction that creates its pool | None known |
| Trading before the pool opens | The coin's own pool stays closed for 10 minutes after launch | Anyone who already has coins can open another pool or sell privately |
| Meteora stops new pools from being created | Full refunds open 3 days after the window closes | Buyers' SOL is tied up until then |
| Small launches with few buyers | The coin page shows how supply is spread | One wallet can hold more than 2%, and a small pool is cheaper to manipulate |
| Rush in the last minutes of the window | The price is the same for everyone at any time | The cap is highest at the end, so people who aren't watching may miss their chance to top up |
| Team buys through many wallets in the opening | Wallet cap, public buys and holder maps | Careful teams can avoid detection, and the lock only covers wallets we know about |
| Team declares 0% but holds a hidden bag | The coin page shows 0% declared | Nothing forces a team to declare what it holds |
| Team props up the price to release fees | Only time above the line counts, and a strike means three good days in a row | Works if few holders sell into it. See [Price check](price-check.md) |
| Someone spikes the price so an honest team loses its fees | One slot is never enough to raise a fee's mark | Two slots in an hour where no reading shows the normal price |
| Team wash-trades to weaken the check | Each fee is judged on its own price | None known |
| Team dips its own price so its fees get a low mark | It takes dips across all but one of the slots in an hour | Can pay off in an hour when trading volume is several times the pool |
| Team waits for fees to release, then dumps | 7 days of the held half are always at stake | Fees already paid are gone |
| Slow bleed that stays just above 50% | None | The team is paid as normal |
| Buying a crashed coin for the payout | Coins put in the [holder vault](holder-vault.md) later wait 21 days before they earn | None, if fees are collected, decided and shared every day |
| Team collects its own lost fees through hidden wallets | The same wait, and its public wallet and locked bag are excluded | Hidden wallets that were in the vault all along earn like anyone else, most of all in the first three weeks |
| Fake or AI-written updates | Updates never release money or coins without a good price | A bot can keep a coin looking alive. The price check still decides who is paid |
| Someone steals the backup wallet | It can only post, never move money or coins | It can post fake updates in the team's name, and keep the timer going after the team leaves |
| Wash trading to inflate fees | Every trade costs 1.50% | The team can get part of its own fees back |

Two of these gaps, the hidden bag and the propped-up price, are proven in [`proofs/Launchpad/Limits.lean`](../proofs/Launchpad/Limits.lean).

## Honest teams can lose fees

A real project can fall more than 50% in a market crash and stay there for five days. Pricing in SOL
and the second chances help, but some good teams will forfeit fees.

A team that can't post for 7 days, for example because someone is ill or both of its wallets are lost, forfeits every fee
still being checked.

## Technical

- **Price check:** every payout depends on it, which makes it the most sensitive part of the program. On Meteora it
  needs at least one honest recorder that rarely misses. See [Price check](price-check.md#it-depends-on-honest-recording).
- **Holder vault:** a bug there could cost holders their coins, not just fees. It has its own accounts, taking coins out
  depends on nothing else in the program, and holders can leave at any time.
- **Relying on Meteora:** if coins trade there, Meteora could change fees, disable a pool or upgrade its
  program. See [Trading pool](pool.md).
- **Locked programs can't be fixed.** Nobody can change the rules on a live coin, and nobody can repair a bug
  in one either.
- **If Meteora changed how fees are claimed,** a locked version of Stay Put couldn't collect new fees any more.
- **Proofs cover the model, not the code.** A Solana program still needs tests and an outside audit.

## Legal

A token launch, fee payouts to holders and a locked team allocation may all raise securities and other
regulatory questions. A crypto lawyer needs to review the design before launch. Nothing here is legal
or financial advice.

## Wording

Don't describe Stay Put as rug-proof, safe or insured. Accurate wording: "If the coin collapses,
holders get the team's locked fees."

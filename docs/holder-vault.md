# Holder vault

When a team loses its fees, they go to holders. A Solana program can see how many coins a wallet has now, but not how long
it has had them, and the same coins could be passed between wallets and counted twice. So coins earn while they sit in a
vault.

> **Your share = your coins × the time they've been in the vault, out of everyone's.**

## How it works

- **Opening buyers start in the vault.** All their coins count from when trading opens, however late they are handed out.
- **Anyone else can put coins in at any time.** They can start earning after **21 days**†, and then their full
  time counts. Someone has to start each deposit once its wait is over. Anyone can, and the site should do it for everyone.
- **Take out any amount at any time,** even during the 21 days. There is no lock, no fee and no waiting. To sell on another
  site, take coins out first.
- **What you've earned stays yours** after you take coins out. You can claim it later.
- **Each deposit keeps its own arrival time.** Taking some coins out doesn't change the time of the rest.
- **The team's locked bag isn't in the vault,** and the team's public wallet can't join.

Example: you and Sam each have 100 coins in the vault, you for 60 days and Sam for 30. When 9 SOL is shared, you get 6 and Sam
gets 3. Someone who put in 1,000 coins last week gets nothing.

† Design choice, like the 1% below.

## Why 21 days

A fee is decided at the latest by the end of day 19 after it was collected. Someone who sees a crash and buys cheap coins to
collect that day's fees will still be waiting when they're shared, as long as fees are collected, decided and shared every
day. Anyone can do all three. Without the wait, someone could buy 10% of the supply
after a crash and take nearly half the payout within days. The team could do the same with other wallets and win its own
fees back.

## Who controls it

The vault belongs to the program, not to a wallet. Only a deposit's owner can take its coins out, and no rule lets the team,
the platform or anyone else move or freeze them. That promise only holds once the program's upgrade authority has been
removed, which has to happen before real launches and can be checked on Solana.

**The remaining risk is a bug.** That is why the vault is small, proven, and separate from everything else.

## Rules that stop cheating

| Attempt | What happens |
|---|---|
| Put coins in just before a payout, or after a crash | They earn nothing for the first 21 days |
| Pass the same coins between wallets | They wait 21 days and start from zero each time |
| Split coins over many wallets | Same total |
| Be almost alone in the vault | Fees wait until at least 1% of the supply is earning, and everyone's time adds up to at least 1% held for a day |
| Claim twice | The second claim pays nothing |
| Take someone else's coins or SOL | Only the owner can take coins out, and claims only pay the owner |

## What this doesn't stop

- **Hidden team wallets that were there all along.** They earn like any other holder, so a team with a big hidden bag gets
  part of its lost fees back.
- **Buying in and waiting.** After 21 days a newcomer shares in later fees. Longer-standing coins still earn more each.
- **A crash in the first three weeks.** Only opening buyers can be earning by then, so they share those fees between them.
  That includes any hidden team wallets that bought in the opening window.
- **Slow sharing.** If nobody collects, decides or shares fees for days, the 21 days protect less, and people who leave in
  the meantime miss out.
- **An empty vault.** If less than 1% of the supply is earning, the SOL waits until enough coins are. Someone who joins later
  can then get part or all of it. If nobody does, it stays there.
- **Coins sent to the vault's address by a normal transfer are lost.** Nobody is recorded as their owner. Use the deposit
  button.
- **Coins outside the vault earn nothing,** even if their owner held from the start.

## What is proven

[`proofs/Launchpad/HolderVault.lean`](../proofs/Launchpad/HolderVault.lean) covers any number of holders and any order of
moves:

- Every coin is always there, and its owner can always take it out.
- Nobody else can move a holder's coins, change their time or take what they earned, and no seat ever changes owner.
- Every lamport is waiting, in the vault or paid out by a claim, and the vault never owes more than it has.
- Every opening buyer has their coins in the vault from the start.
- Coins put in later earn nothing during their wait.
- No number can get too big for the program to handle for 136 years.

The proofs are about the rules. The vault's code, in [`crates/holder-vault`](../crates/holder-vault), is checked by replaying
random histories through the proven rules, which is strong evidence but not a proof. Checking signatures and paying the right
wallet is up to the Solana program, which has only been [tested](../experiments/meteora-position/README.md), locally and against
Meteora's real program. All of it still needs an audit by someone outside the project.

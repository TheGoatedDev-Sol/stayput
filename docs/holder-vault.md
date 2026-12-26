# Holder vault

When a team loses its fees, they go to holders. A Solana program can see how many coins a wallet has now, but not how long
it has had them, and the same coins could be passed between wallets and counted twice. So coins earn while they sit in a
vault.

> **Your share = your coins × the seconds they've been in the vault, out of everyone's.**

## How it works

- **Opening buyers start in the vault.** Their coins are put in for them, and their time counts from when trading opens.
- **Anyone else** can put coins in at any time. Their time counts from that moment.
- **Take out any amount at any time.** There is no lock, no fee and no waiting. To sell on another site, take coins out first.
- **What you've earned stays yours** after you take your coins out. You can claim it later.
- **Taking out part** takes the same part of your time with it. What's left keeps its age.
- **The team's locked bag isn't in the vault,** and the team's public wallet can't join.

Example: 10 SOL goes to holders. You and Sam each have 100 coins in the vault, you for 30 days and Sam for 10. You get
7.5 SOL and Sam gets 2.5. Someone who put in 1,000 coins a second earlier gets almost nothing.

## Who controls it

The vault belongs to the program, not to a wallet. Coins only leave when their owner signs, and the program has no
instruction that lets the team, the platform or anyone else move or freeze them. That promise only holds once the program's
upgrade authority has been removed, which has to happen before real launches and can be checked on Solana.

**The remaining risk is a bug.** That is why the vault is small, proven, and separate from everything else.

## Rules that stop cheating

| Attempt | What happens |
|---|---|
| Put coins in just before a payout | They have no time yet, so they earn nothing |
| Pass the same coins between wallets | They start again from zero each time |
| Split coins over many wallets | Exactly the same total |
| Be the only one in an almost empty vault | Fees wait until the vault holds the equivalent of 1% of the supply for a day |
| Claim twice | The second claim pays nothing |
| Take someone else's coins or SOL | Needs the owner's signature, and claims only go to the owner |

## What this doesn't stop

- **Buying a crashed coin for the payout.** It takes at least five bad days before fees go to holders, so someone can see it
  coming, buy cheaply and wait in the vault. They still earn less per coin than people who were there longer.
- **The team using other wallets.** Hidden wallets can put coins in like anyone else.
- **Coins outside the vault earn nothing,** even if their owner held from the start.

## What is proven

[`proofs/Launchpad/HolderVault.lean`](../proofs/Launchpad/HolderVault.lean) covers any number of holders and any order of
moves: every coin is always there, owners can always take theirs out, nobody else can touch them, and payouts never exceed
the SOL that came in.

The proofs are about the rules, not the program's compiled code. The program's logic is checked against them on random
inputs, and it still needs an outside audit.

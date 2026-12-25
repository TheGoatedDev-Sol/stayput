# Keeping the money safe

## Two parts

| | Money core | Everything else |
|---|---|---|
| **What it covers** | Buys, locks, fees, price check, payouts | Website, live share, holder maps, alerts, showing team updates |
| **Can it change?** | Never, once a version is locked | Yes, bugs can be fixed at any time |
| **Can a bug touch funds?** | Yes, so it is kept as small as possible | It must never be able to move funds |

The website can still mislead people even though it can't move funds by itself. Anyone should be able to use the
core without it.

Solana can't tell a bug fix from a rule change. Whoever can do one can do the other, which is why the core is locked
rather than left fixable.

## What proofs can and can't do

The proofs in [`proofs/`](../proofs/README.md) cover the math. The program will be separate Rust code, so three gaps
have to be closed:

| Gap | Example | How we close it |
|---|---|---|
| The code doesn't match the math | A rule is typed in slightly wrong | Translate the Rust money code into Lean and prove that it matches |
| The code around the math is wrong | It accepts a fake account or skips a signature check | Tests, fuzzing and an outside audit |
| The rule itself has a hole | The first price rule was proven, and wash trading still beat it | Attack modelling, public review and small first launches |

Proofs only answer the questions someone thought to ask.

## Plan

1. Write the money math as plain Rust functions with no Solana code in them.
2. Prove those functions in Lean. [Lusterna](https://www.certora.com/products/lusterna) is an open-source tool for
   this on Solana. It supports only part of Rust and does not yet cover the code that handles accounts and signatures.
3. Run the Rust and the Lean model on the same random inputs and compare the results.
4. Test and fuzz the full program, including fake accounts, missing signatures and calls in the wrong order.
5. Get an outside audit of the whole core.
6. Launch on devnet, then with a few small coins and a cap on total SOL.
7. Lock the version by removing its upgrade authority. Before that, the site must say it isn't locked yet.

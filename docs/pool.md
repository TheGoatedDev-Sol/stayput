# Trading pool

Any wallet can hold a token as soon as it exists. Trading apps can only trade it if they support the pool it
trades in. So the choice of pool decides both where people can trade and which rules we can enforce.

*Checked on 24 December 2026 against Meteora's and Jupiter's docs, and Meteora's program on-chain.*

## The options

| | Meteora DAMM v2 | Our own pool |
|---|---|---|
| **Tradeable in Jupiter** | Straight away | Only after an audit, an SDK and proof that people use it. No published timeline |
| **Permanently locked liquidity that still earns fees** | Yes | Yes |
| **Fees paid in SOL** | Yes | Yes |
| **1.50% fee** | Yes, but Meteora keeps 20% of it | Yes, all of it ours to split |
| **Code runs on every trade** | No | Yes |
| **Can block outside liquidity** | No way found | Yes |
| **Rules can never change** | No. Meteora can upgrade the program, change pool fees and disable pools | Yes |
| **We can prove the pool code** | No | Yes |
| **Work and audit cost** | Lower | Much higher |

## Decision

**Start on Meteora, then move to our own pool for later launches.**

A new pool has a chicken-and-egg problem: Jupiter wants to see usage before adding it, and people won't use coins
they can't trade in their normal apps. Starting on Meteora avoids that. Each version of Stay Put only applies to
coins created on it, so a later version can use our own pool without touching earlier coins.

## What changes on Meteora

**The promise.** Stay Put's own rules would still be locked. The pool underneath would belong to Meteora, which could
change it. We must say so plainly and not claim that nothing can ever change.

**The fee split.** Meteora takes 20% of whatever the pool charges:

| Goes to | Share of volume |
|---|---|
| Team, held back as usual | 1.00% |
| Platform | 0.20% |
| Meteora | 0.30% |
| **Total** | **1.50%** |

None of it is added to the pool's liquidity, because all the opening SOL is already locked there. The split for our
own pool isn't decided.

**The price check.** Without code on every trade, a small program reads the pool once a minute:

- It counts the **lower** of the last two readings, so a brief spike is ignored if anyone records a normal price
  on either side of it.
- One reading can add at most two minutes, so a gap in recording can't be filled with a fake price.
- Fees earned since the last reading are marked at the **higher** of the two prices.
- Anyone can record. It costs about 0.007 SOL per coin per day in base network fees.

In our cost model, faking half a day with quick spikes always costs more than holding the price up for real. So this
adds no cheaper attack than the one described in [Price check](price-check.md). It is modelled in
[`research/attacks.py`](../research/attacks.py), not proven or tested on-chain.

**Outside liquidity.** Others can add liquidity and earn part of the fees, which lowers the team's and platform's
income. They can also create other pools for the same token, on any design.

## Tested

In a [local test](../experiments/meteora-position/README.md) with Meteora's real program, a program could own the
permanently locked position and collect its fees. Strangers couldn't collect them, and the locked liquidity couldn't be
taken out. Fees already earned could still be collected after the pool was switched off.

A second test ran a whole launch: the buying window, then one transaction that creates the coin and its pool and locks
all the SOL, then the handout. The coin must not exist before that transaction. Anyone holding even one unit could
otherwise create its pool first and block the launch.

## To check before building

- What happens to buyers' SOL if Meteora stops new pools from being created. The program needs a refund for that.
- Meteora's licence is noncommercial. Using the deployed program is different from copying the code, but a lawyer
  should confirm.
- Meteora's program was last deployed about 23 December 2026. Its newest version had no audit listed when checked.

## Sources

[Meteora fees](https://docs.meteora.ag/core-products/damm-v2/fees/overview) ·
[Meteora pool settings](https://docs.meteora.ag/developer-guides/damm-v2/pool-fee-configs) ·
[Meteora audits](https://docs.meteora.ag/resources/audits/damm-v2) ·
[Meteora code](https://github.com/MeteoraAg/damm-v2) ·
[Jupiter integration](https://developers.jup.ag/docs/routing/dex-integration) ·
[Jupiter market listing](https://developers.jup.ag/docs/swap/routing/amm/market-listing)

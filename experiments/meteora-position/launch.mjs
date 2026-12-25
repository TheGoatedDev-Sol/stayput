// A whole launch, from the first buy to the first trade, then attempts to block or cheat it.
import { ComputeBudgetProgram, Keypair, PublicKey, SystemProgram, TransactionInstruction } from "@solana/web3.js";
import fs from "node:fs";
import { LiteSVM } from "litesvm";
import * as spl from "@solana/spl-token";
import BN from "bn.js";
import * as sdk from "@meteora-ag/cp-amm-sdk";
import { DAMM, SOL, TOKEN, WSOL, addr, amm, check, connection, env, finish, fund, metas, now, payer, rejected, send, setTime, start, thief, why } from "./engine.mjs";

const ours = Keypair.generate().publicKey, HOURS_48 = 48 * 3600, DELAY = 600, DAYS_3 = 3 * 24 * 3600, HALF = 500_000_000_000_000n;
const CODE = { closed: /0x1$/, open: /0x2$/, cap: /0x3$/, team: /0x4$/, account: /0x5$/, done: /0x6$/, price: /0x7$/, early: /0x8$/, late: /0x9$/, wait: /0xa$/ };
start(ours, "local/launch_test.so");

const pda = (...s) => PublicKey.findProgramAddressSync(s.map(x => typeof x === "string" ? Buffer.from(x) : x.toBuffer?.() ?? x), ours)[0];
const u64 = n => { const b = Buffer.alloc(8); b.writeBigUInt64LE(BigInt(n)); return b; };
const ata = (m, o) => spl.getAssociatedTokenAddressSync(m, o, true);
const keys = list => list.map(([k, f = ""]) => ({ pubkey: k, isSigner: f.includes("s"), isWritable: f.includes("w") }));
const ix = (tag, list, ...d) => new TransactionInstruction({ programId: ours, keys: keys(list), data: Buffer.concat([Buffer.from([tag]), ...d]) });
const SYS = SystemProgram.programId, T22 = spl.TOKEN_2022_PROGRAM_ID, ATA = spl.ASSOCIATED_TOKEN_PROGRAM_ID;
const balance = async k => (await spl.getAccount(connection, k)).amount;
const events = PublicKey.findProgramAddressSync([Buffer.from("__event_authority")], DAMM)[0];

let nextId = 0;
class Launch {
  constructor(team, id = nextId++) {
    this.team = team; this.id = u64(id); this.key = pda("launch", team.publicKey, this.id);
    for (const k of ["vault", "mint", "nft", "lock"]) this[k] = pda(k, this.key);
    this.coins = ata(this.mint, this.vault); this.sol = ata(WSOL, this.vault);
    this.pool = sdk.deriveCustomizablePoolAddress(this.mint, WSOL); this.position = sdk.derivePositionAddress(this.nft);
    this.nftAccount = sdk.derivePositionNftAccount(this.nft); this.a = sdk.deriveTokenVaultAddress(this.mint, this.pool); this.b = sdk.deriveTokenVaultAddress(WSOL, this.pool);
    this.buyers = new Map(); this.total = 0n;
  }
  open(length = HOURS_48) { return send([ix(0, [[this.team.publicKey, "sw"], [this.key, "w"], [this.vault, "w"], [SYS]], this.id, u64(length))], [this.team]); }
  buyIx(who, sol) { return ix(1, [[who.publicKey, "sw"], [this.key, "w"], [this.vault, "w"], [pda("buy", this.key, who.publicKey), "w"], [SYS]], u64(sol)); }
  async buy(who, sol) { await send([this.buyIx(who, sol)], [who]); const k = who.publicKey.toBase58(); this.buyers.set(k, (this.buyers.get(k) ?? 0n) + BigInt(sol)); this.total += BigInt(sol); }
  /** The caller's price and liquidity. `skew` multiplies the price, to act as a dishonest caller. */
  launchIx(who, skew = 1) {
    const { initSqrtPrice, liquidityDelta } = amm.preparePoolCreationParams({ tokenAAmount: new BN(HALF.toString()), tokenBAmount: new BN(this.total.toString()),
      minSqrtPrice: sdk.MIN_SQRT_PRICE, maxSqrtPrice: sdk.MAX_SQRT_PRICE, collectFeeMode: sdk.CollectFeeMode.OnlyB });
    const price = initSqrtPrice.muln(Math.round(Math.sqrt(skew) * 1e6)).divn(1e6), liquidity = skew === 1 ? liquidityDelta : liquidityDelta.muln(Math.round(1e6 / Math.max(Math.sqrt(skew), 1 / Math.sqrt(skew)))).divn(1e6);
    return ix(2, [[who.publicKey, "sw"], [this.key, "w"], [this.vault, "w"], [this.mint, "w"], [this.coins, "w"], [this.sol, "w"], [WSOL], [this.nft, "w"], [this.nftAccount, "w"], [this.pool, "w"], [this.position, "w"],
      [this.a, "w"], [this.b, "w"], [sdk.derivePoolAuthority()], [events], [DAMM], [TOKEN], [T22], [SYS], [ATA]], price.toArrayLike(Buffer, "le", 16), liquidity.toArrayLike(Buffer, "le", 16));
  }
  launch(who, skew) { return send([ComputeBudgetProgram.setComputeUnitLimit({ units: 1_000_000 }), this.launchIx(who, skew)], [who]); }
  handOutIx(caller, buyer, owner = buyer.equals(this.team.publicKey) ? this.lock : buyer) {
    return ix(3, [[caller.publicKey, "sw"], [this.key], [pda("buy", this.key, buyer), "w"], [buyer], [this.mint], [this.vault], [this.coins, "w"], [ata(this.mint, owner), "w"], [owner], [TOKEN], [SYS], [ATA]]);
  }
  refundIx(buyer, receiptOf = buyer) { return ix(5, [[this.key], [pda("buy", this.key, receiptOf), "w"], [buyer, "w"], [this.vault, "w"], [SYS]]); }
  collectIx(coins = this.coins, sol = this.sol) {
    const m = metas("claim_position_fee", { pool_authority: sdk.derivePoolAuthority(), pool: this.pool, position: this.position, token_a_account: coins, token_b_account: sol, token_a_vault: this.a, token_b_vault: this.b,
      token_a_mint: this.mint, token_b_mint: WSOL, position_nft_account: this.nftAccount, signer: this.vault, token_a_program: TOKEN, token_b_program: TOKEN, event_authority: events, program: DAMM });
    return new TransactionInstruction({ programId: ours, data: Buffer.from([4]), keys: [...keys([[this.key], [DAMM]]), ...m.map(k => ({ ...k, isSigner: false }))] });
  }
  async trade(who, sol) {
    const w = ata(WSOL, who.publicKey), c = ata(this.mint, who.publicKey);
    await send([spl.createAssociatedTokenAccountIdempotentInstruction(who.publicKey, w, who.publicKey, WSOL), spl.createAssociatedTokenAccountIdempotentInstruction(who.publicKey, c, who.publicKey, this.mint),
      ...(await amm.swap2({ payer: who.publicKey, pool: this.pool, inputTokenMint: WSOL, outputTokenMint: this.mint, tokenAMint: this.mint, tokenBMint: WSOL, tokenAVault: this.a, tokenBVault: this.b, tokenAProgram: TOKEN, tokenBProgram: TOKEN,
        referralTokenAccount: null, swapMode: sdk.SwapMode.ExactIn, amountIn: new BN(sol), minimumAmountOut: new BN(1) })).instructions], [who]);
    return balance(c);
  }
}
const person = sol => { const k = Keypair.generate(); fund(k.publicKey, sol); return k; };
/** The most one wallet can add as its first buy. */
const room = total => { const a = 2n * BigInt(SOL), b = total / 24n; return a > b ? a : b; };
async function fill(l, target) { while (l.total < target) { const s = room(l.total), left = target - l.total, p = person(Number(s) / SOL + 1); await l.buy(p, s < left ? s : left); } }
/** Everything that must be true right after a launch. Returns problems as text. */
async function inspect(l, gift = 0n) {   // `gift`: SOL a stranger sent straight to the pool's account
  const bad = [], mint = await spl.getMint(connection, l.mint), pos = await amm.fetchPositionState(l.position), pool = await amm.fetchPoolState(l.pool);
  const inPool = [await balance(l.a), await balance(l.b)];
  if (mint.supply !== 2n * HALF || mint.mintAuthority || mint.freezeAuthority) bad.push("coin can still be minted or frozen");
  if (l.total + gift - inPool[1] > 10n || inPool[1] > l.total + gift) bad.push(`pool has ${inPool[1]} of ${l.total} lamports`);
  if (inPool[0] > HALF || HALF - inPool[0] > HALF / 1_000_000n) bad.push("pool doesn't have half the coins");
  if (!pos.unlockedLiquidity.isZero() || pos.permanentLockedLiquidity.isZero()) bad.push("liquidity isn't locked");
  if (!(await spl.getAccount(connection, l.nftAccount, "confirmed", T22)).owner.equals(l.vault)) bad.push("our program doesn't own the position");
  const p = Number(BigInt(pool.sqrtPrice.toString())) / 2 ** 64, off = p * p / (Number(l.total) / Number(HALF)) - 1;
  if (Math.abs(off) > 1e-5) bad.push(`opening price is off by ${(off * 100).toFixed(5)}%`);
  return bad;
}
async function handOutAll(l) {
  let sum = 0n, wrong = 0;
  for (const [k, sol] of l.buyers) {
    const b = new PublicKey(k), team = b.equals(l.team.publicKey); await send([l.handOutIx(payer, b)]);
    const got = await balance(ata(l.mint, team ? l.lock : b)); sum += got; if (got !== HALF * sol / l.total) wrong++;
  }
  return { sum, wrong };
}

async function main() {
  console.log("-- One full launch");
  const team = person(500), l = new Launch(team); await l.open();
  const first = person(100); await l.buy(first, 2 * SOL);
  await rejected("a wallet can't go over 2 SOL at the start", [l.buyIx(first, 1)], [first], CODE.cap);
  await rejected("the team can't go over 40% of the SOL", [l.buyIx(team, 3 * SOL)], [team], CODE.team);
  await fill(l, 100n * BigInt(SOL)); await l.buy(first, 2 * SOL);
  check("a wallet can top up once the total has grown", l.buyers.get(first.publicKey.toBase58()) === 4n * BigInt(SOL), "4 SOL of 102");
  await l.buy(team, 40 * SOL);
  await rejected("nobody can launch before the window closes", [l.launchIx(payer)], [payer], CODE.open);
  setTime(now() + HOURS_48);
  await rejected("nobody can buy after the window closes", [l.buyIx(first, 1)], [first], CODE.closed);
  await rejected("coins can't be handed out before launch", [l.handOutIx(payer, first.publicKey)], [payer], /./);
  // A stranger sends SOL to every address the launch will use, which breaks careless programs.
  const dust = [l.vault, l.mint, l.nft, l.nftAccount, l.pool, l.position, l.a, l.b, l.coins];
  for (const k of dust) fund(k, .001);
  await send([spl.createAssociatedTokenAccountInstruction(thief.publicKey, l.sol, l.vault, WSOL), SystemProgram.transfer({ fromPubkey: thief.publicKey, toPubkey: l.sol, lamports: SOL }), spl.createSyncNativeInstruction(l.sol)], [thief]);
  for (const [skew, word] of [[1.01, "1% too high"], [.99, "1% too low"]]) {
    let e = ""; try { await l.launch(thief, skew); } catch (x) { e = why(x); } check(`the caller can't set a price ${word}`, CODE.price.test(e), e || "it went through");
  }
  const size = await l.launch(person(1));
  check("a stranger can trigger the launch, even after someone sends SOL to its addresses", true, `${size.units.toLocaleString("en-US")} compute units, ${size.bytes} of 1,232 bytes`);
  const rent = env.svm.minimumBalanceForRentExemption(165n), gift = 1_000_000n - rent;
  let bad = await inspect(l, gift > 0n ? gift : 0n); check("all the SOL and half the coins are in the pool, locked, at the opening price", !bad.length, bad.join("; ") || `${Number(l.total) / SOL} SOL`);
  await rejected("it can't be launched twice", [l.launchIx(payer)], [payer], CODE.done);
  await rejected("one buyer's coins can't be sent to someone else", [l.handOutIx(thief, first.publicKey, thief.publicKey)], [thief], CODE.account);
  const { sum, wrong } = await handOutAll(l);
  check("every buyer got exactly their share, at the same price", wrong === 0 && sum <= HALF && HALF - sum < BigInt(l.buyers.size), `${l.buyers.size} buyers, ${HALF - sum} of 500,000,000,000,000 units left from rounding`);
  await rejected("nobody can collect their coins twice", [l.handOutIx(payer, first.publicKey)], [payer], CODE.done);
  check("the team's coins went to a locked address, not its wallet", !env.svm.getAccount(addr(ata(l.mint, team.publicKey))).exists && await balance(ata(l.mint, l.lock)) > 0n);
  const trader = person(20), launched = now(), had = await balance(l.sol); setTime(launched + DELAY - 1);
  let e = ""; try { await l.trade(trader, 10 * SOL); } catch (x) { e = why(x); }
  check("nobody can trade one second before the 10 minutes are up, but coins can already be handed out", /PoolDisabled/.test(e), e || "it went through");
  setTime(launched + DELAY); await l.trade(trader, 10 * SOL);
  await rejected("a stranger can't redirect the fees", [l.collectIx(ata(l.mint, thief.publicKey), ata(WSOL, thief.publicKey))], [thief], CODE.account);
  await send([l.collectIx()], [thief]); const fees = await balance(l.sol) - had;
  check("trading opens at exactly 10 minutes, and our program collects its 1.20%", fees <= 120_000_000n && fees >= 119_999_998n, `${Number(fees) / SOL} SOL from a 10 SOL buy`);

  console.log("-- Very small and very large launches");
  for (const sol of [.01, 1, 20000]) {
    const s = new Launch(person(1)); await s.open(); await fill(s, BigInt(Math.round(sol * SOL))); setTime(now() + HOURS_48);
    let e = "", cost = 0; const c0 = env.svm.getBalance(addr(payer.publicKey)); try { await s.launch(payer); cost = Number(c0 - env.svm.getBalance(addr(payer.publicKey))) / SOL; bad = await inspect(s); } catch (x) { bad = [why(x)]; }
    check(`${sol.toLocaleString("en-US")} SOL from ${s.buyers.size} wallets launches correctly`, !bad.length, bad.join("; ") || `costs the caller ${cost.toFixed(4)} SOL`);
  }
  console.log("-- Creating the pool first");
  // One-sided at the top price: needs SOL only, none of the coin.
  const squat = async (mint, exists) => {
    const nft = Keypair.generate(), sqrt = sdk.MAX_SQRT_PRICE, w = ata(WSOL, thief.publicKey), c = ata(mint, thief.publicKey);
    const liquidityDelta = sdk.getLiquidityDeltaFromAmountB(new BN(1000), sdk.MIN_SQRT_PRICE, sqrt);
    const baseFee = sdk.getBaseFeeParams({ baseFeeMode: sdk.BaseFeeMode.FeeTimeSchedulerLinear, feeTimeSchedulerParam: { startingFeeBps: 150, endingFeeBps: 150, numberOfPeriod: 0, totalDuration: 0 } }, 9, 1);
    const { tx, pool } = await amm.createCustomPool({ payer: thief.publicKey, creator: thief.publicKey, positionNft: nft.publicKey, tokenAMint: mint, tokenBMint: WSOL, tokenAAmount: new BN(0), tokenBAmount: new BN(SOL), sqrtMinPrice: sdk.MIN_SQRT_PRICE, sqrtMaxPrice: sqrt,
      liquidityDelta, initSqrtPrice: sqrt, poolFees: { baseFee, compoundingFeeBps: 0, padding: 0, dynamicFee: null }, hasAlphaVault: false, activationType: 1, collectFeeMode: 1, activationPoint: null, tokenAProgram: TOKEN, tokenBProgram: TOKEN });
    const extra = (exists ? [w, c] : [w]).map((k, i) => spl.createAssociatedTokenAccountIdempotentInstruction(thief.publicKey, k, thief.publicKey, i ? mint : WSOL));
    await send([...extra, ...tx.instructions], [thief, nft]); return pool;
  };
  const m = Keypair.generate(); await send([SystemProgram.createAccount({ fromPubkey: payer.publicKey, newAccountPubkey: m.publicKey, space: spl.MINT_SIZE, programId: TOKEN, lamports: Number(env.svm.minimumBalanceForRentExemption(BigInt(spl.MINT_SIZE))) }),
    spl.createInitializeMint2Instruction(m.publicKey, 6, payer.publicKey, null)], [payer, m]);
  // Meteora needs at least one unit of each coin, so what matters is whether a stranger can hold any.
  e = ""; try { await squat(m.publicKey, true); } catch (x) { e = why(x); } check("a stranger holding none of a coin can't create its pool", !!e, e);
  await send([spl.createMintToInstruction(m.publicKey, ata(m.publicKey, thief.publicKey), payer.publicKey, 1n)].flatMap(x => [spl.createAssociatedTokenAccountIdempotentInstruction(payer.publicKey, ata(m.publicKey, thief.publicKey), thief.publicKey, m.publicKey), x]));
  e = ""; try { await squat(m.publicKey, true); } catch (x) { e = why(x); } check("control: holding a single unit is enough to create it", !e, e);
  e = ""; try { await squat(m.publicKey, true); } catch (x) { e = why(x); } check("control: after that, nobody else can create that pool", !!e, e);
  const v = new Launch(person(1)); await v.open(); await fill(v, 5n * BigInt(SOL));
  e = ""; try { await squat(v.mint, false); } catch (x) { e = why(x); } check("with our design, a stranger can't create the pool first", !!e, e || "it went through");
  setTime(now() + HOURS_48); await v.launch(payer); bad = await inspect(v); check("and that launch still goes through", !bad.length, bad.join("; "));

  console.log("-- Emergency refund, with Meteora broken");
  const lamports = k => env.svm.getBalance(addr(k)) ?? 0n;
  const r = new Launch(person(500)); await r.open(); const reserve = lamports(r.vault);
  const tiny = [person(1), person(1), person(1)]; for (const t of tiny) await r.buy(t, 1000);   // far below Solana's minimum balance
  await fill(r, 60n * BigInt(SOL)); await r.buy(r.team, 20 * SOL); const closes = now() + HOURS_48; setTime(closes);
  const working = env.svm, broken = LiteSVM.fromBytes(working.toBytes()), fixed = LiteSVM.fromBytes(working.toBytes());
  broken.addProgram(addr(DAMM), fs.readFileSync("local/position_vault.so")); env.svm = broken;   // Meteora's address now runs something else
  e = ""; try { await r.launch(payer); } catch (x) { e = why(x); }
  check("if Meteora breaks, the launch fails and all the SOL stays put", !!e && lamports(r.vault) === r.total + reserve, e);
  setTime(closes + DAYS_3 - 1); const biggest = r.team.publicKey;
  await rejected("no refunds one second before the 3 days are up", [r.refundIx(biggest)], [payer], CODE.wait);
  setTime(closes + DAYS_3);
  await rejected("nobody can take someone else's refund", [r.refundIx(thief.publicKey, biggest)], [thief], CODE.account);
  await rejected("coins can't be handed out instead", [r.handOutIx(payer, tiny[0].publicKey)], [payer], /./);
  let off = 0; const order = [...r.buyers].sort((x, y) => (x[1] < y[1] ? 1 : -1));                 // biggest first, tiny ones last
  for (const [k, sol] of order) { const b = new PublicKey(k), was = lamports(b); await send([r.refundIx(b)]); if (lamports(b) - was !== sol) off++; }
  check("everyone, the team included, gets back exactly what they put in", off === 0 && lamports(r.vault) === reserve, `${order.length} wallets, ${Number(r.total) / SOL} SOL`);
  await rejected("nobody can be refunded twice", [r.refundIx(biggest)], [payer], CODE.done);
  env.svm = fixed; setTime(closes + DAYS_3);
  await rejected("once refunds open, the coin can't launch any more", [r.launchIx(payer)], [payer], CODE.late);
  env.svm = working; setTime(closes + DAYS_3 - 1); await r.launch(payer); bad = await inspect(r);
  check("if Meteora recovers in time, the coin still launches in the last second", !bad.length, bad.join("; "));
  setTime(closes + 2 * DAYS_3); await rejected("a coin that launched can never be refunded", [r.refundIx(biggest)], [payer], CODE.done);
}
finish(main);

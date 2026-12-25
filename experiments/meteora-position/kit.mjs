// One launch and everything that can be done to it, for the tests.
import { ComputeBudgetProgram, Keypair, PublicKey, SystemProgram, TransactionInstruction } from "@solana/web3.js";
import * as spl from "@solana/spl-token";
import BN from "bn.js";
import * as sdk from "@meteora-ag/cp-amm-sdk";
import { DAMM, SOL, TOKEN, WSOL, addr, amm, check, connection, env, finish, fund, metas, now, payer, rejected, send, setTime, start, thief, why } from "./engine.mjs";


export const ours = Keypair.generate().publicKey;
export const HOURS_48 = 48 * 3600, DELAY = 600, DAYS_3 = 3 * 24 * 3600, HALF = 500_000_000_000_000n;
export const CODE = { closed: /0x1$/, open: /0x2$/, cap: /0x3$/, team: /0x4$/, account: /0x5$/, done: /0x6$/, price: /0x7$/, early: /0x8$/, late: /0x9$/, wait: /0xa$/, pool: /0xb$/, day: /0xc$/, notOpen: /0x14$/, dayNotOver: /0x17$/, tooSoon: /0x19$/ };
start(ours, "local/launch_test.so");

export const pda = (...s) => PublicKey.findProgramAddressSync(s.map(x => typeof x === "string" ? Buffer.from(x) : x.toBuffer?.() ?? x), ours)[0];
export const u64 = n => { const b = Buffer.alloc(8); b.writeBigUInt64LE(BigInt(n)); return b; };
export const ata = (m, o) => spl.getAssociatedTokenAddressSync(m, o, true);
const keys = list => list.map(([k, f = ""]) => ({ pubkey: k, isSigner: f.includes("s"), isWritable: f.includes("w") }));
export const ix = (tag, list, ...d) => new TransactionInstruction({ programId: ours, keys: keys(list), data: Buffer.concat([Buffer.from([tag]), ...d]) });
const SYS = SystemProgram.programId, T22 = spl.TOKEN_2022_PROGRAM_ID, ATA = spl.ASSOCIATED_TOKEN_PROGRAM_ID;
export const balance = async k => (await spl.getAccount(connection, k)).amount;
export const PLATFORM = new PublicKey(Buffer.from("stay put test platform address  "));
export const events = PublicKey.findProgramAddressSync([Buffer.from("__event_authority")], DAMM)[0];

let nextId = 0;
export class Launch {
  constructor(team, id = nextId++) {
    this.team = team; this.id = u64(id); this.key = pda("launch", team.publicKey, this.id);
    for (const k of ["vault", "mint", "nft", "lock", "check"]) this[k] = pda(k, this.key);
    this.coins = ata(this.mint, this.vault); this.sol = ata(WSOL, this.vault);
    this.pool = sdk.deriveCustomizablePoolAddress(this.mint, WSOL); this.position = sdk.derivePositionAddress(this.nft);
    this.nftAccount = sdk.derivePositionNftAccount(this.nft); this.a = sdk.deriveTokenVaultAddress(this.mint, this.pool); this.b = sdk.deriveTokenVaultAddress(WSOL, this.pool);
    this.buyers = new Map(); this.total = 0n;
  }
  open() { return send([ix(0, [[this.team.publicKey, "sw"], [this.key, "w"], [this.vault, "w"], [SYS]], this.id)], [this.team]); }
  buyIx(who, sol) { return ix(1, [[who.publicKey, "sw"], [this.key, "w"], [this.vault, "w"], [pda("buy", this.key, who.publicKey), "w"], [SYS]], u64(sol)); }
  async buy(who, sol) { await send([this.buyIx(who, sol)], [who]); const k = who.publicKey.toBase58(); this.buyers.set(k, (this.buyers.get(k) ?? 0n) + BigInt(sol)); this.total += BigInt(sol); }
  /** The caller's price and liquidity. `skew` multiplies the price, to act as a dishonest caller. */
  launchIx(who, skew = 1) {
    const { initSqrtPrice, liquidityDelta } = amm.preparePoolCreationParams({ tokenAAmount: new BN(HALF.toString()), tokenBAmount: new BN(this.total.toString()),
      minSqrtPrice: sdk.MIN_SQRT_PRICE, maxSqrtPrice: sdk.MAX_SQRT_PRICE, collectFeeMode: sdk.CollectFeeMode.OnlyB });
    const price = initSqrtPrice.muln(Math.round(Math.sqrt(skew) * 1e6)).divn(1e6), liquidity = skew === 1 ? liquidityDelta : liquidityDelta.muln(Math.round(1e6 / Math.max(Math.sqrt(skew), 1 / Math.sqrt(skew)))).divn(1e6);
    return ix(2, [[who.publicKey, "sw"], [this.key, "w"], [this.vault, "w"], [this.mint, "w"], [this.coins, "w"], [this.sol, "w"], [WSOL], [this.nft, "w"], [this.nftAccount, "w"], [this.pool, "w"], [this.position, "w"],
      [this.a, "w"], [this.b, "w"], [sdk.derivePoolAuthority()], [events], [DAMM], [TOKEN], [T22], [SYS], [ATA], [this.check, "w"]], price.toArrayLike(Buffer, "le", 16), liquidity.toArrayLike(Buffer, "le", 16));
  }
  launch(who, skew) { return send([ComputeBudgetProgram.setComputeUnitLimit({ units: 1_000_000 }), this.launchIx(who, skew)], [who]); }
  handOutIx(caller, buyer, owner = buyer.equals(this.team.publicKey) ? this.lock : buyer) {
    return ix(3, [[caller.publicKey, "sw"], [this.key], [pda("buy", this.key, buyer), "w"], [buyer], [this.mint], [this.vault], [this.coins, "w"], [ata(this.mint, owner), "w"], [owner], [TOKEN], [SYS], [ATA]]);
  }
  refundIx(buyer, receiptOf = buyer) { return ix(5, [[this.key], [pda("buy", this.key, receiptOf), "w"], [buyer, "w"], [this.vault, "w"], [SYS]]); }
  /** What the price check account says right now. */
  state() {
    const d = Buffer.from(env.svm.getAccount(addr(this.check)).data), n = i => d.readBigUInt64LE(i);
    return { band: d[1], mark: d[7] >= 2 ? d[3] : d[6], finished: d[7], opens: Number(n(8)), slot: Number(n(16)), today: Number(n(24)), pending: n(32), team: n(40), holders: n(48), platform: n(56), past: k => d[1096 + k % 1024] };
  }
  dayKey(n) { return pda("day", this.key, u64(n)); }
  recordIx(o = {}) { return ix(4, [[this.key], [o.check ?? this.check, "w"], [o.pool ?? this.pool]]); }
  collectIx(payer, o = {}) {
    const m = metas("claim_position_fee", { pool_authority: sdk.derivePoolAuthority(), pool: o.pool ?? this.pool, position: o.position ?? this.position, token_a_account: o.coins ?? this.coins, token_b_account: o.sol ?? this.sol, token_a_vault: this.a, token_b_vault: this.b,
      token_a_mint: this.mint, token_b_mint: WSOL, position_nft_account: o.nftAccount ?? this.nftAccount, signer: this.vault, token_a_program: TOKEN, token_b_program: TOKEN, event_authority: events, program: DAMM });
    const day = o.day ?? this.dayKey(Math.max(0, Math.floor((now() - this.state().opens) / 86400)));
    return new TransactionInstruction({ programId: ours, data: Buffer.from([6]), keys: [...keys([[payer.publicKey, "sw"], [this.key], [o.check ?? this.check, "w"], [day, "w"], [SYS], [o.meteora ?? DAMM]]), ...m.map(k => ({ ...k, isSigner: false }))] });
  }
  settleIx(day, payer, o = {}) { return ix(7, [[this.key], [o.check ?? this.check, "w"], [o.day ?? this.dayKey(day), "w"], [payer, "w"]]); }
  /** kind 0 pays the team, 1 the platform. */
  payIx(caller, kind, owner = kind ? PLATFORM : this.team.publicKey, o = {}) {
    return ix(8, [[caller.publicKey, "sw"], [this.key], [o.check ?? this.check, "w"], [this.vault], [o.sol ?? this.sol, "w"], [ata(WSOL, owner), "w"], [owner], [WSOL], [TOKEN], [SYS], [ATA]], Buffer.from([kind]));
  }
  swap(who, input, amount) {
    return amm.swap2({ payer: who.publicKey, pool: this.pool, inputTokenMint: input, outputTokenMint: input.equals(WSOL) ? this.mint : WSOL, tokenAMint: this.mint, tokenBMint: WSOL, tokenAVault: this.a, tokenBVault: this.b, tokenAProgram: TOKEN, tokenBProgram: TOKEN,
      referralTokenAccount: null, swapMode: sdk.SwapMode.ExactIn, amountIn: new BN(amount.toString()), minimumAmountOut: new BN(0) });
  }
  /** Buys or sells until the price is `x` times the opening price. Returns the instructions. */
  async moveIxs(who, x) {
    const p = await amm.fetchPoolState(this.pool), root = BigInt(p.sqrtPrice.toString()), L = BigInt(p.liquidity.toString());
    const goal = BigInt(Math.round(Math.sqrt(x * Number(this.total) / Number(HALF)) * 2 ** 64));
    if (goal > root) return (await this.swap(who, WSOL, (L * (goal - root) >> 128n) * 1000n / 985n)).instructions;
    return (await this.swap(who, this.mint, L * (root - goal) / (root * goal))).instructions;
  }
  async move(who, x) { await send(await this.moveIxs(who, x), [who]); }
  async price() { const r = Number((await amm.fetchPoolState(this.pool)).sqrtPrice.toString()) / 2 ** 64; return r * r / (Number(this.total) / Number(HALF)); }
  async trade(who, sol) {
    const w = ata(WSOL, who.publicKey), c = ata(this.mint, who.publicKey);
    await send([spl.createAssociatedTokenAccountIdempotentInstruction(who.publicKey, w, who.publicKey, WSOL), spl.createAssociatedTokenAccountIdempotentInstruction(who.publicKey, c, who.publicKey, this.mint),
      ...(await amm.swap2({ payer: who.publicKey, pool: this.pool, inputTokenMint: WSOL, outputTokenMint: this.mint, tokenAMint: this.mint, tokenBMint: WSOL, tokenAVault: this.a, tokenBVault: this.b, tokenAProgram: TOKEN, tokenBProgram: TOKEN,
        referralTokenAccount: null, swapMode: sdk.SwapMode.ExactIn, amountIn: new BN(sol), minimumAmountOut: new BN(1) })).instructions], [who]);
    return balance(c);
  }
}
export const person = sol => { const k = Keypair.generate(); fund(k.publicKey, sol); return k; };
/** The most one wallet can add as its first buy. */
export const room = total => { const a = 2n * BigInt(SOL), b = total / 24n; return a > b ? a : b; };
export async function fill(l, target) { while (l.total < target) { const s = room(l.total), left = target - l.total, p = person(Number(s) / SOL + 1); await l.buy(p, s < left ? s : left); } }
/** Everything that must be true right after a launch. Returns problems as text. */
export async function inspect(l, gift = 0n) {   // `gift`: SOL a stranger sent straight to the pool's account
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
export async function handOutAll(l) {
  let sum = 0n, wrong = 0;
  for (const [k, sol] of l.buyers) {
    const b = new PublicKey(k), team = b.equals(l.team.publicKey); await send([l.handOutIx(payer, b)]);
    const got = await balance(ata(l.mint, team ? l.lock : b)); sum += got; if (got !== HALF * sol / l.total) wrong++;
  }
  return { sum, wrong };
}


// Whole coins living for weeks against Meteora's real program: who gets the fees, and can anyone cheat?
// `node pricecheck.mjs` runs everything, `node pricecheck.mjs crash` runs one part.
import fs from "node:fs";
import { Keypair, PublicKey, SystemProgram, Transaction } from "@solana/web3.js";
import { getTransactionDecoder } from "@solana/kit";
import { FailedTransactionMetadata, LiteSVM } from "litesvm";
import * as spl from "@solana/spl-token";
import BN from "bn.js";
import * as sdk from "@meteora-ag/cp-amm-sdk";
import { DAMM, SOL, TOKEN, WSOL, addr, amm, check, connection, env, finish, fund, now, payer, rejected, send, setTime, start, thief, why } from "./engine.mjs";
import { CODE, DELAY, HOURS_48, Launch, PLATFORM, ata, balance, fill, handOutAll, ours, person } from "./kit.mjs";

const DAY = 86400, STEP = 120;
const lamports = k => env.svm.getBalance(addr(k)) ?? 0n;

/** Launches 60 SOL coins at the same moment. */
async function coins(n) {
  const all = []; for (let i = 0; i < n; i++) { const l = new Launch(person(5)); await l.open(); await fill(l, 60n * BigInt(SOL)); all.push(l); }
  setTime(now() + HOURS_48); for (const l of all) await ready(l); return all;
}
const coin = async () => (await coins(1))[0];
/** `market` then holds every buyer's coins, so it can move the price freely. */
async function ready(l) {
  await l.launch(payer);
  l.market = person(5000);
  const sol = ata(WSOL, l.market.publicKey), coins = ata(l.mint, l.market.publicKey);
  await send([spl.createAssociatedTokenAccountInstruction(l.market.publicKey, sol, l.market.publicKey, WSOL), spl.createAssociatedTokenAccountInstruction(l.market.publicKey, coins, l.market.publicKey, l.mint)], [l.market]);
  await handOutAll(l);
  // Stand in for thousands of holders: hand their coins to one wallet by editing the local copy.
  const d = Buffer.from(env.svm.getAccount(addr(coins)).data); let sum = 0n;
  for (const k of l.buyers.keys()) { const a = env.svm.getAccount(addr(ata(l.mint, new PublicKey(k)))), b = Buffer.from(a.data); sum += b.readBigUInt64LE(64); b.writeBigUInt64LE(0n, 64); env.svm.setAccount({ ...a, data: b }); }
  d.writeBigUInt64LE(sum, 64); env.svm.setAccount({ ...env.svm.getAccount(addr(coins)), data: d });
  l.opens = now() + DELAY; l.dust = await balance(l.sol); l.robot = person(100); l.fees = 0n;
  const tx = new Transaction().add(l.recordIx()); tx.recentBlockhash = env.svm.latestBlockhash(); tx.feePayer = l.robot.publicKey; tx.sign(l.robot);
  l.reading = getTransactionDecoder().decode(tx.serialize());
}
function read(l) { const r = env.svm.sendTransaction(l.reading); if (r instanceof FailedTransactionMetadata) { const e = new Error(r.toString()); e.logs = r.meta().logs(); throw e; } return r; }
/** An honest recorder runs until `day` (counted from opening) plus `extra` seconds. */
function until(l, day, extra = 0, others = []) { const end = l.opens + day * DAY + extra; if (now() < l.opens) { setTime(l.opens); read(l); others.forEach(read); } while (now() < end) { setTime(Math.min(now() + STEP, end)); read(l); others.forEach(read); } }
async function collect(l) { const b = await balance(l.sol); await send([l.collectIx(l.robot)], [l.robot]); l.fees += await balance(l.sol) - b; }
async function settle(l, day) { await send([l.settleIx(day, l.robot.publicKey)], [l.robot]); }
/** What must always be true: the account holds exactly what is owed, plus what was there before trading. */
async function solvent(l, paid = 0n) { const s = l.state(); const owed = s.pending + s.team + s.holders + s.platform; return await balance(l.sol) === l.dust + owed && owed + paid === l.fees; }
/** One busy hour around the opening price, then collect. */
async function busyStart(l) {
  until(l, 0); for (let i = 1; i <= 6; i++) { await l.move(l.market, 1.3); await l.move(l.market, 1); until(l, 0, i * 600); } await collect(l);
}
const sol = x => `${(Number(x) / SOL).toFixed(3)} SOL`;

const parts = {
  async holds() {
    const l = await coin(); await busyStart(l); const s0 = l.state(), team = s0.pending;
    check("fees split 5/6 to the team, held back, and 1/6 to the platform", s0.platform <= l.fees / 6n && l.fees / 6n - s0.platform < 8n && team + s0.platform === l.fees && s0.team === 0n, `${sol(team)} held back`);
    until(l, 1, -STEP); await rejected("a day can't be settled while it is still going", [l.settleIx(0, l.robot.publicKey)], [l.robot], CODE.dayNotOver);
    until(l, 1, 3600); await settle(l, 0); check("nothing is paid as soon as it ends", l.state().team === 0n);
    until(l, 2, -STEP); await settle(l, 0); check("nothing is paid until the next day is over", l.state().team === 0n);
    until(l, 2); await settle(l, 0); let s = l.state(); check("then the daily half goes to the team", s.team > 0n && team - 2n * s.team <= 8n && team - 2n * s.team >= 0n && s.holders === 0n, sol(s.team));
    await settle(l, 0); check("settling again pays nothing more", l.state().team === s.team);
    const paid = s.team; await send([l.payIx(thief, 0)], [thief]); check("anyone can trigger the payment, and only the team's wallet gets it", await balance(ata(WSOL, l.team.publicKey)) === paid && l.state().team === 0n && await solvent(l, paid));
    await send([l.payIx(thief, 0)], [thief]); check("asking again pays nothing", await balance(ata(WSOL, l.team.publicKey)) === paid);
    until(l, 7, DAY - STEP); await settle(l, 0); check("the held half waits for day 7", l.state().team === 0n);
    until(l, 8); const rent = lamports(l.dayKey(0)), had = lamports(l.robot.publicKey); await settle(l, 0); s = l.state();
    check("then the held half goes to the team too", paid + s.team === team && s.pending === 0n && s.holders === 0n && await solvent(l, paid));
    check("the day's storage is closed and its deposit returned to whoever paid it", !env.svm.getAccount(addr(l.dayKey(0))).exists && rent > 0n && lamports(l.robot.publicKey) - had === rent - 5000n, `${(Number(rent) / SOL).toFixed(4)} SOL`);
    const before = s.platform; await send([l.payIx(thief, 1)], [thief]); check("the platform's part goes to the platform", await balance(ata(WSOL, PLATFORM)) === before && l.state().platform === 0n);
  },
  async crash() {
    const l = await coin(); await busyStart(l); const team = l.state().pending;
    await l.move(l.market, .4); check("the coin falls to 40% of its opening price", Math.abs(await l.price() - .4) < .001);
    until(l, 5); await settle(l, 0); check("after four bad days nothing has been paid to anyone", l.state().team + l.state().holders === 0n);
    until(l, 6); await settle(l, 0); let s = l.state(); check("the fifth bad day sends the daily half to holders", s.holders === team / 2n || team / 2n - s.holders < 8n, sol(s.holders));
    until(l, 12); await settle(l, 0); s = l.state(); check("and the held half follows", s.holders === l.fees - s.platform - s.pending && s.team === 0n && s.pending < l.fees / 100n, `${sol(s.holders)} for holders, 0 for the team`);
    check("every lamport is accounted for", await solvent(l));
  },
  async recovers() {
    const l = await coin(); await busyStart(l); await l.move(l.market, .4); until(l, 3); await l.move(l.market, .9);
    until(l, 5); await settle(l, 0); check("two good days after a crash aren't enough", l.state().team === 0n);
    until(l, 6, STEP); await settle(l, 0); const s = l.state(); check("three good days in a row are", s.team > 0n && s.holders === 0n && await solvent(l), sol(s.team));
  },
  async fakes() {
    const l = await coin(); await busyStart(l); await l.move(l.market, .4); until(l, 1);
    // The team pumps, records and dumps within the same second. No price is ever really on offer to sell into.
    const pump = async () => { await send([...await l.moveIxs(l.market, .6), l.recordIx()], [l.market]); await l.move(l.market, .4); };
    const wealth = async () => Number(lamports(l.market.publicKey) + (env.svm.getAccount(addr(ata(WSOL, l.market.publicKey)))?.exists ? await balance(ata(WSOL, l.market.publicKey)) : 0n)) / SOL;
    // The strongest timing: right after each honest reading, and again right before the next one.
    let had = await wealth(), end = l.opens + DAY + 13 * 3600;
    while (now() < end) { read(l); await pump(); setTime(now() + STEP - 1); await pump(); setTime(now() + 1); }
    until(l, 2); const cost = had - await wealth();
    check("13 hours of perfectly timed fake prices do nothing if one honest recorder is running", l.state().past(1) > 0 && l.state().past(1) + 8 < 24, `cost the cheater ${cost.toFixed(1)} SOL`);
    had = await wealth(); end = l.opens + 2 * DAY + 13 * 3600; while (now() < end) { setTime(now() + STEP); await pump(); }
    until(l, 3); const alone = had - await wealth();
    check("known limit: with nobody else recording, a day can be faked", l.state().past(2) + 8 >= 24, `cost ${alone.toFixed(1)} SOL in fees for one day, in a 60 SOL pool`);
  },
  async spikes() {
    // Someone tries to make an honest team lose its fees, by faking a high price when they are marked.
    const l = await coin(), B = 24; await busyStart(l);
    const up = async () => send(await l.moveIxs(l.market, 3), [l.market]), before = l.state();
    until(l, 0, 7200); await up(); await send([l.collectIx(l.market)], [l.market]); await l.move(l.market, 1);
    let s = l.state(); const d = Buffer.from(env.svm.getAccount(addr(l.dayKey(0))).data), at = b => d.readBigUInt64LE(48 + b * 8);
    check("a spike in the same second as collecting doesn't raise the mark", before.pending > 0n && at(B) === s.pending && s.pending > before.pending);
    until(l, 0, 9000); setTime(now() + STEP); await up(); read(l); await l.move(l.market, 1); until(l, 0, 10800); s = l.state();
    check("neither does holding the price up exactly while the only reading in a slot lands", s.finished >= 30 && s.mark === B, `mark band ${s.mark}`);
    await collect(l); until(l, 8); await settle(l, 0); s = l.state();
    check("the honest team is still paid in full", s.pending === 0n && s.holders === 0n && s.team > 0n, sol(s.team));
  },
  async dips() {
    // A team tries to give its own fees a low mark, so that a later crash doesn't matter.
    const l = await coin(); until(l, 0); await l.move(l.market, 4);
    for (let i = 1; i < 30; i++) { until(l, 0, i * STEP); if (i % 7 === 1) await rejected(`collecting ${i * 2} minutes after a fast start is refused`, [l.collectIx(l.robot)], [l.robot], CODE.tooSoon); }
    until(l, 0, 3600); check("after an hour the fees are marked at the high price", l.state().mark === 40); await collect(l);
    const first = l.state().pending; until(l, 0, 5400); await l.move(l.market, 1); setTime(now() + 1); read(l); await l.move(l.market, 4); until(l, 0, 5400 + STEP);
    await rejected("dipping the price and collecting straight away is refused", [l.collectIx(l.robot)], [l.robot], CODE.tooSoon);
    until(l, 0, 7200); check("and an hour later one dip hasn't lowered the mark", l.state().mark === 40); await collect(l);
    const d = Buffer.from(env.svm.getAccount(addr(l.dayKey(0))).data); check("so every fee is booked at the high price", d.readBigUInt64LE(48 + 40 * 8) === l.state().pending && l.state().pending > first);
    await l.move(l.market, .5); until(l, 13); await settle(l, 0); const s = l.state(); check("and when the coin crashes to an eighth, holders get all of it", s.team === 0n && s.pending === 0n && s.holders > 0n && await solvent(l), sol(s.holders));
  },
  async marks() {
    const l = await coin(); until(l, 0, 600); await l.move(l.market, 2); until(l, 0, 1200); await l.move(l.market, .4); until(l, 0, 3600);
    check("fees collected after a crash keep the high price as their mark", l.state().mark === 32, `mark band ${l.state().mark}, price band ${l.state().band}`);
    // Someone gives our vault an empty position in the same pool, to collect from that instead.
    const nft = Keypair.generate(), t = await amm.createPosition({ owner: l.vault, payer: thief.publicKey, pool: l.pool, positionNft: nft.publicKey });
    await send(t.instructions, [thief, nft]);
    await rejected("a planted empty position can't be used to lower the mark", [l.collectIx(l.robot, { position: sdk.derivePositionAddress(nft.publicKey), nftAccount: sdk.derivePositionNftAccount(nft.publicKey) })], [l.robot], CODE.account);
    const m = l.state().mark; await collect(l); const d = Buffer.from(env.svm.getAccount(addr(l.dayKey(0))).data); let booked = 0n; for (let b = 0; b < 256; b++) if (b !== m) booked += d.readBigUInt64LE(48 + b * 8);
    check("all of them are booked at that mark", booked === 0n && d.readBigUInt64LE(48 + m * 8) === l.state().pending && l.state().pending > 0n);
    // Collecting takes a reading first, so a day that ended is closed before fees are booked.
    until(l, 1, -STEP); await l.move(l.market, .5); setTime(l.opens + DAY + 5); await collect(l);
    check("collecting just after midnight books the fees to the new day", l.state().today === 1 && l.state().past(0) > 0 && env.svm.getAccount(addr(l.dayKey(1))).exists);
    // SOL sent straight to the account isn't a fee.
    until(l, 1, 3600 + 2 * STEP); const s = l.state(); await send([SystemProgram.transfer({ fromPubkey: thief.publicKey, toPubkey: l.sol, lamports: SOL }), spl.createSyncNativeInstruction(l.sol)], [thief]); await collect(l);
    check("SOL a stranger sends in isn't mistaken for fees", l.state().pending === s.pending && l.state().platform === s.platform);
  },
  async security() {
    const [l, o] = await coins(2), R = [l.robot];
    await rejected("no readings before trading opens", [l.recordIx()], R, CODE.notOpen);
    check("the check starts when trading opens", l.state().opens === l.opens && l.state().slot === 0);
    until(l, 0, 3600, [o]); await l.move(l.market, 1.5); await o.move(o.market, 1.5);
    await rejected("another coin's pool is refused", [l.recordIx({ pool: o.pool })], R, CODE.account);
    await rejected("another coin's check account is refused", [l.recordIx({ check: o.check })], R, CODE.account);
    const fake = Keypair.generate(), pool = env.svm.getAccount(addr(l.pool)); env.svm.setAccount({ ...pool, address: addr(fake.publicKey), programAddress: addr(SystemProgram.programId) });
    await rejected("a copy of the pool made by a stranger is refused", [l.recordIx({ pool: fake.publicKey })], R, CODE.account);
    await rejected("collecting through a different program is refused", [l.collectIx(l.robot, { meteora: TOKEN })], R, CODE.account);
    await rejected("fees can't be collected into a stranger's account", [l.collectIx(l.robot, { sol: ata(WSOL, l.market.publicKey) })], R, CODE.account);
    await rejected("fees can't be booked to another day", [l.collectIx(l.robot, { day: l.dayKey(5) })], R, CODE.day);
    await rejected("or to another coin's day", [l.collectIx(l.robot, { day: o.dayKey(0) })], R, CODE.day);
    fund(l.dayKey(0), .0001); await collect(l); check("sending SOL to a day's address beforehand doesn't block it", l.state().pending > 0n); await collect(o);
    await rejected("the same day can't be settled before it is over", [l.settleIx(0, l.robot.publicKey)], R, CODE.dayNotOver);
    until(l, 9);
    await rejected("a day can't be settled against another coin", [l.settleIx(0, o.robot.publicKey, { day: o.dayKey(0) })], R, CODE.account);
    await rejected("a day's deposit can't be sent to someone else", [l.settleIx(0, thief.publicKey)], [thief], CODE.account);
    await rejected("a day can't be settled into another coin's check", [l.settleIx(0, l.robot.publicKey, { check: o.check })], R, CODE.account);
    await rejected("another coin's check can't decide how much this coin pays", [l.payIx(thief, 1, PLATFORM, { check: o.check })], [thief], CODE.account);
    await rejected("payments can only come from the coin's own SOL account", [l.payIx(thief, 1, PLATFORM, { sol: o.sol })], [thief], CODE.account);
    await rejected("payments can't go to a stranger", [l.payIx(thief, 0, thief.publicKey)], [thief], CODE.account);
    await settle(l, 0); const s = l.state(); check("this coin's fees are settled, and the other coin is untouched", s.pending === 0n && s.team > 0n && o.state().team === 0n && o.state().pending > 0n);
    await rejected("a closed day can't be settled again", [l.settleIx(0, l.robot.publicKey)], R, CODE.account);
    await l.move(l.market, 1.2); await rejected("or opened again for new fees", [l.collectIx(l.robot, { day: l.dayKey(0) })], R, CODE.day);
  },
  async broken() {
    // Meteora switched the pool off, then stopped working altogether.
    const l = await coin(); await busyStart(l); until(l, 0, 7200); await l.move(l.market, 1.2); const before = l.state();
    const a = env.svm.getAccount(addr(l.pool)), d = Buffer.from(a.data); d[481] = 1; env.svm.setAccount({ ...a, data: d });
    // Swap the pool's two price limits for another number, as if Meteora had moved its fields around.
    const garble = () => { const e = env.svm.getAccount(addr(l.pool)), x = Buffer.from(e.data); x.copy(x, 424, 440, 456); env.svm.setAccount({ ...e, data: x }); return e; };
    const good = garble(); await rejected("if Meteora changes its layout, the reading is refused, not guessed", [l.recordIx()], [l.robot], CODE.pool);
    const unread = l.state(); await collect(l); const got = l.state();
    check("but fees can still be collected, from a switched-off pool too, at the last known mark", got.pending > before.pending && got.today === unread.today && unread.mark === 24 && got.mark === 24 && await solvent(l));
    env.svm.setAccount({ ...good, data: (() => { const x = Buffer.from(env.svm.getAccount(addr(l.pool)).data); Buffer.from(good.data).copy(x, 424, 424, 456); return x; })() });
    until(l, 0, 10800); check("a switched-off pool's price can still be read", l.state().finished === 30);
    env.svm.addProgram(addr(DAMM), fs.readFileSync("local/position_vault.so")); const s = l.state();
    until(l, 2); await settle(l, 0); check("if Meteora's program breaks, readings still work while its pool account is there", l.state().team > 0n);
    // The held half's fifth silent day is day 11, which can be closed 10 minutes after it ends.
    setTime(l.opens + 12 * DAY + 599); await settle(l, 0); const early = l.state(); setTime(now() + 1); await settle(l, 0); const z = l.state();
    check("with no readings at all, held fees go to holders and nothing gets stuck", early.today === 11 && early.holders === 0n && early.pending > 0n && z.today === 12 && z.pending === 0n && z.holders === early.pending && await solvent(l), `${sol(z.holders)} for holders`);
  },
  async costs() {
    const l = await coin(); until(l, 0, 3600); const r = read(l), units = Number(r.computeUnitsConsumed()); await l.move(l.market, 1.5); const c = await send([l.collectIx(l.robot)], [l.robot]);
    until(l, 8); const s = await send([l.settleIx(0, l.robot.publicKey)], [l.robot]);
    check("every step fits Solana's normal limits", units < 200_000 && c.units < 200_000 && s.units < 200_000 && c.bytes < 1232, `reading ${units.toLocaleString("en-US")}, collecting ${c.units.toLocaleString("en-US")}, settling ${s.units.toLocaleString("en-US")} compute units`);
    // Worst case: fees in every price band, all needing 13 checks.
    const w = await coin(); until(w, 0, 3600); await w.move(w.market, 1.1); await send([w.collectIx(w.robot)], [w.robot]);
    const k = addr(w.dayKey(0)), a = env.svm.getAccount(k), d = Buffer.from(a.data); let sum = 0n; for (let b = 1; b < 256; b++) { d.writeBigUInt64LE(1000n, 48 + b * 8); sum += 1000n; } env.svm.setAccount({ ...a, data: d });
    const ca = env.svm.getAccount(addr(w.check)), cd = Buffer.from(ca.data); cd.writeBigUInt64LE(sum, 32); cd.writeBigUInt64LE(20n, 24); cd.writeBigUInt64LE(20n * 720n, 16); for (let i = 0; i < 20; i++) cd[1096 + i] = [1, 255, 255][i % 3]; env.svm.setAccount({ ...ca, data: cd });
    setTime(w.opens + 20 * DAY); const f = await send([w.settleIx(0, w.robot.publicKey)], [w.robot]);
    check("even the worst possible day settles in one transaction", f.units < 1_400_000 && w.state().pending === 0n, `${f.units.toLocaleString("en-US")} compute units`);
  },
};
start(ours, "local/launch_test.so");
const wanted = process.argv.slice(2), names = wanted.length ? wanted : Object.keys(parts);
finish(async () => { for (const n of names) { console.log(`-- ${n}`); await parts[n](); } });

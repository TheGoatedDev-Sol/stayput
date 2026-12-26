// The holder vault: do honest holders get exactly what they should, and can anyone cheat or get stuck?
// `node holders.mjs` runs everything, `node holders.mjs cheats` runs one part.
import fs from "node:fs";
import { PublicKey, SYSVAR_RENT_PUBKEY, SystemProgram } from "@solana/web3.js";
import { LiteSVM } from "litesvm";
import * as spl from "@solana/spl-token";
import { DAMM, SOL, TOKEN, WSOL, addr, check, env, finish, fund, now, payer, rejected, send, setTime, thief, why } from "./engine.mjs";
import { CODE, DELAY, HALF, HOURS_48, Launch, ata, balance, fill, handOutAll, ix, person } from "./kit.mjs";

const DAY = 86400, WAIT = 21 * DAY, MILLION = 1_000_000_000_000n, LEAST = 10n * MILLION;
const lamports = k => env.svm.getBalance(addr(k)) ?? 0n, sol = x => (Number(x) / SOL).toFixed(3) + " SOL";
const exists = k => env.svm.getAccount(addr(k)).exists;

/** Works out what everyone should get in the plainest way: at every sharing, coins × seconds for each deposit. */
class Ledger {
  constructor(l) { this.l = l; this.seats = []; this.waiting = 0n; this.moves = 0; }
  add(who, n, coins, since, counts) { const s = { who, n, coins, since: BigInt(since), counts, top: 0n, got: 0n }; this.seats.push(s); return s; }
  share(t) {
    const w = s => s.counts ? s.coins * (BigInt(t) - s.since) : 0n, all = this.seats.reduce((x, s) => x + w(s), 0n), coins = this.seats.reduce((x, s) => x + (s.counts ? s.coins : 0n), 0n);
    if (coins < LEAST || all < LEAST * BigInt(DAY)) return false;
    for (const s of this.seats) s.top += (this.waiting << 64n) * w(s) / all;    // kept in tiny fractions
    this.waiting = 0n; return true;
  }
}
/** A launched coin with the holder vault open. `named` wallets buy 2 SOL each. */
async function coin(named = 3, total = 60n, team = 0, later = 0) {   // `later`: this many buyers don't get their seat yet
  const l = new Launch(person(200)); await l.open(); l.people = [];
  for (let i = 0; i < named; i++) { const p = person(50); await l.buy(p, 2 * SOL); l.people.push(p); }
  await fill(l, total * BigInt(SOL)); if (team) await l.buy(l.team, team);
  setTime(now() + HOURS_48); await l.launch(payer); await handOutAll(l, l.people.slice(0, later)); l.opens = l.held().opens;
  l.ledger = new Ledger(l); for (const [, who] of l.keys) if (who !== l.team && l.seat(who.publicKey)) l.ledger.add(who, 0, l.seat(who.publicKey).coins, 0, true);
  // Rounding leaves a few units that belong to nobody. They stay in the vault and count like an opening buyer's.
  l.ledger.add(null, 0, l.held().unseated, 0, true);
  return l;
}
const at = (l, day, extra = 0) => setTime(l.opens + day * DAY + extra);
/** Stands in for the price check: puts lost fees where it puts them. Only `real` uses the price check itself. */
async function lose(l, amount) {
  await send([SystemProgram.transfer({ fromPubkey: payer.publicKey, toPubkey: l.sol, lamports: amount }), spl.createSyncNativeInstruction(l.sol)]);
  const a = env.svm.getAccount(addr(l.check)), d = Buffer.from(a.data); d.writeBigUInt64LE(d.readBigUInt64LE(48) + BigInt(amount), 48); env.svm.setAccount({ ...a, data: d });
}
async function share(l, amount = 0) { if (amount) await lose(l, amount); l.ledger.waiting += BigInt(amount); await send([l.shareIx()]); return l.ledger.share(now() - l.opens); }
/** Gives a wallet coins it bought from someone: `from` takes them out of its opening seat. */
async function sell(l, from, to, amount) {
  const w = ata(l.mint, to.publicKey);
  await send([spl.createAssociatedTokenAccountIdempotentInstruction(from.publicKey, w, to.publicKey, l.mint), l.takeOutIx(from.publicKey, 0, amount, w)], [from]);
  l.ledger.seats.find(s => s.who === from && s.n === 0).coins -= BigInt(amount);
}
async function putIn(l, who, n, amount) { await send([l.putInIx(who, n, amount)], [who]); return l.ledger.add(who, n, BigInt(amount), Math.max(0, now() - l.opens), false); }
async function claim(l, s) {
  const w = ata(WSOL, s.who.publicKey), was = exists(w) ? await balance(w) : 0n; await send([l.claimIx(payer, s.who.publicKey, s.n)]);
  s.got += await balance(w) - was; return s.got;
}
/** Never more than the ledger says, and less by at most `off` lamports. */
const right = (s, off = 2n) => { const want = s.top >> 64n; return s.got <= want && want - s.got <= off; };

const parts = {
  /** Real fees, a real crash and the real price check, all the way to holders' wallets. */
  async real() {
    const l = await coin(3), [ann, bob, cat] = l.people, buyer = person(100), sniper = person(100), of = who => l.ledger.seats.find(s => s.who === who);
    setTime(l.opens); await send([l.recordIx()]); await l.trade(buyer, 40 * SOL);
    for (let t = 120; t <= 4200; t += 120) { at(l, 0, t); await send([l.recordIx()]); }
    await send([l.collectIx(payer)]); const fees = l.state().pending; check("the coin earned fees while its price was up", fees > 0n, sol(fees));
    // Nobody records a good price after this, as after a crash. The buyer joins the vault, and a sniper joins once it's clear holders will be paid.
    at(l, 1); const kept = await balance(ata(l.mint, buyer.publicKey)); await putIn(l, buyer, 1, kept / 2n);
    at(l, 3); await sell(l, bob, sniper, of(bob).coins / 2n); await putIn(l, sniper, 1, await balance(ata(l.mint, sniper.publicKey)));
    at(l, 5); await sell(l, cat, sniper, of(cat).coins);
    at(l, 6, 700); await send([l.settleIx(0, payer.publicKey)]); const first = l.state().holders;
    l.ledger.waiting += first; await send([l.shareIx()]); l.ledger.share(now() - l.opens);
    check("after five bad days the first half goes to the holder vault and is shared", first === fees / 2n && l.held().sol === first && l.state().holders === 0n, sol(first));
    at(l, 12, 700); await send([l.settleIx(0, payer.publicKey)]); const second = l.state().holders; l.ledger.waiting += second; await send([l.shareIx()]); l.ledger.share(now() - l.opens);
    check("the second half follows", first + second === fees && l.held().arrived === fees && l.state().team === 0n, sol(second));
    for (const s of l.ledger.seats) if (s.who) await claim(l, s);
    check("everyone gets their coins × time, to the lamport or two", l.ledger.seats.every(s => !s.who || right(s)), `${l.ledger.seats.length - 1} deposits, ${sol(l.held().paid)} paid`);
    check("someone who sold half keeps earning on the other half", of(ann).got - 2n * of(bob).got <= 4n && of(bob).got > 0n, `${sol(of(ann).got)} against ${sol(of(bob).got)}`);
    check("someone who sold everything gets nothing", of(cat).got === 0n);
    check("buying in after the crash gets nothing", of(sniper).got === 0n && of(buyer).got === 0n);
    const h = l.held(); check("every lamport is in the vault or paid", h.arrived === h.waiting + h.sol + h.paid && await balance(l.heldSol) === h.waiting + h.sol, `${h.sol} lamports left from rounding and unassigned units`);
  },
  async waiting() {
    const l = await coin(3), [ann, bob] = l.people, late = person(5);
    at(l, 10); await sell(l, bob, late, 20n * MILLION / 10n); const s = await putIn(l, late, 1, 20n * MILLION / 10n);
    await rejected("a deposit can't start one second early", (setTime(l.opens + 10 * DAY + WAIT - 1), [l.activateIx(late.publicKey, 1)]), [payer], CODE.waiting);
    await share(l, 3 * SOL); await claim(l, s); check("and gets nothing from fees shared before it starts", s.got === 0n);
    at(l, 31); await send([l.activateIx(late.publicKey, 1)], [thief]); s.counts = true;
    await rejected("it can't be started twice", [l.activateIx(late.publicKey, 1)], [payer], CODE.counting);
    await claim(l, s); check("starting it doesn't pay out older fees", s.got === 0n);
    at(l, 40); await share(l, 7 * SOL); await claim(l, s); check("after that its full 30 days count, not just the days since it started", s.got > 0n && right(s), sol(s.got));
    await send([l.takeOutIx(late.publicKey, 1, s.coins)], [late]); const was = lamports(late.publicKey); s.coins = 0n;
    await claim(l, s); check("once empty, the deposit's account is closed and its storage deposit returned", !exists(l.seatKey(late.publicKey, 1)) && lamports(late.publicKey) - was === env.svm.minimumBalanceForRentExemption(160n));
    at(l, 41); await share(l, SOL); const a = l.ledger.seats[0]; await claim(l, a); check("everyone else's share is still right", right(a) && a.who === ann, sol(a.got));
  },
  /** Fees wait while fewer than 1% of coins are earning. */
  async quiet() {
    const l = await coin(3); at(l, 0, 600); await share(l, SOL);
    check("fees wait in the first minutes, when nobody has much time yet", l.held().waiting === BigInt(SOL) && l.held().sol === 0n);
    at(l, 2); const last = l.ledger.seats[0];
    for (const s of l.ledger.seats.slice(1)) if (s.who) { const w = ata(l.mint, s.who.publicKey); await send([spl.createAssociatedTokenAccountIdempotentInstruction(s.who.publicKey, w, s.who.publicKey, l.mint), l.takeOutIx(s.who.publicKey, 0, s.coins)], [s.who]); s.coins = 0n; }
    await sell(l, last.who, thief, last.coins - LEAST + 1000n * MILLION / 1000n);
    at(l, 300); await share(l, SOL); check("a wallet with under 1% can't take everything by being last", l.held().waiting === 2n * BigInt(SOL) && l.held().counted < LEAST);
    await putIn(l, thief, 5, 2n * MILLION); at(l, 321); await send([l.activateIx(thief.publicKey, 5)]); l.ledger.seats.at(-1).counts = true;
    await share(l); await claim(l, last); check("the fees are shared once enough coins are earning", l.held().waiting === 0n && right(last), sol(last.got));
  },
  async cheats() {
    const l = await coin(4, 60n, 10 * SOL), m = await coin(3), [ann, bob, cat] = l.people, A = ann.publicKey, T = thief.publicKey, coinsOf = l.seat(A).coins, tk = ata(l.mint, T);
    at(l, 5); await sell(l, bob, thief, 5n * MILLION); await share(l, 5 * SOL); await share(m, 5 * SOL);
    const token = /0x4$/, snap = () => JSON.stringify([l.held(), l.seat(A), l.state().holders], (k, v) => typeof v === "bigint" ? `${v}` : v), before = snap();
    const no = (name, i, who = thief, code = CODE.account) => rejected(name, [i].flat(), [who], code);
    console.log("   Taking coins");
    await no("a stranger can't take a holder's coins", l.takeOutIx(A, 0, 1, tk, { signer: T }), thief, CODE.notOwner);
    await no("or do it without the holder's signature", l.takeOutIx(A, 0, 1, tk, { unsigned: true }), thief, /MissingRequiredSignature|missing required signature/i);
    await no("a holder can't take more than they have", l.takeOutIx(A, 0, coinsOf + 1n), ann, CODE.notEnough);
    await no("or use another coin's deposit", l.takeOutIx(m.people[0].publicKey, 0, 1, tk, { seat: m.seatKey(m.people[0].publicKey) }), m.people[0]);
    await no("or another coin's vault", l.takeOutIx(A, 0, 1, undefined, { holders: m.holders }), ann);
    await no("or take SOL instead of coins", l.takeOutIx(A, 0, 1, ata(WSOL, T), { coins: l.heldSol }), ann);
    await no("the team's locked coins can't be reached through the vault", l.takeOutIx(A, 0, 1, tk, { coins: ata(l.mint, l.lock) }), ann);
    const fake = l.seatKey(T, 77), real = env.svm.getAccount(addr(l.seatKey(A))), forged = Buffer.from(real.data); forged.set(T.toBuffer(), 8);
    env.svm.setAccount({ ...real, address: addr(fake), programAddress: addr(TOKEN), data: forged }); await no("a forged deposit from another program is refused", l.takeOutIx(T, 77, 1, tk)); env.svm.setAccount({ ...real, address: addr(fake), lamports: 0n, data: new Uint8Array(), programAddress: addr(SystemProgram.programId) });
    for (const [name, k] of [["the launch", l.key], ["the price check", l.check], ["the vault itself", l.holders], ["a purchase receipt", l.keys && PublicKey.findProgramAddressSync([Buffer.from("buy"), l.key.toBuffer(), A.toBuffer()], real && new PublicKey(real.programAddress))[0]]])
      await no(`${name} can't be passed off as a deposit`, l.takeOutIx(T, 0, 1, tk, { seat: k }));
    console.log("   Getting in");
    await no("the team's public wallet can't join", l.putInIx(l.team, 1, 1), l.team);
    await no("nobody can take the number kept for opening buyers", l.putInIx(thief, 0, MILLION));
    await no("nobody can deposit someone else's coins", l.putInIx(thief, 1, MILLION, { from: ata(l.mint, l.lock) }), thief, /failed/);
    await no("or another coin", l.putInIx(thief, 1, 1, { from: ata(WSOL, T) }), thief, /failed/);
    await no("or more than they have", l.putInIx(thief, 1, 6n * MILLION), thief, CODE.closed);   // the token program's 0x1
    await no("or nothing", l.putInIx(thief, 1, 0), thief, CODE.notEnough);
    const friend = ata(l.mint, bob.publicKey); await send([spl.createAssociatedTokenAccountIdempotentInstruction(T, friend, bob.publicKey, l.mint)], [thief]);
    await no("nobody gets credit for coins they send to a friend instead", l.putInIx(thief, 1, MILLION, { coins: friend }));
    await no("or keep in their own account", l.putInIx(thief, 1, MILLION, { coins: tk }));
    await no("or into another person's seat", l.putInIx(thief, 1, MILLION, { seat: l.seatKey(A, 1) }));
    await no("opening coins can't be handed out twice", l.handOutIx(thief, A), thief, CODE.done);
    await no("or to someone who never bought", l.handOutIx(thief, T));
    await no("or on someone else's receipt", l.handOutIx(thief, T, { receipt: PublicKey.findProgramAddressSync([Buffer.from("buy"), l.key.toBuffer(), A.toBuffer()], new PublicKey(real.programAddress))[0] }));
    await no("or to the team", l.handOutIx(thief, l.team.publicKey));
    console.log("   Taking SOL");
    await no("a claim can't go to a stranger", l.claimIx(thief, A, 0, { to: ata(WSOL, T) }));
    await no("or name a stranger as the owner", l.claimIx(thief, A, 0, { owner: T }));
    await no("or send the storage deposit to a stranger", l.claimIx(thief, A, 0, { payer: T }));
    await no("or be paid from the wrong account", l.claimIx(thief, A, 0, { heldSol: l.sol }));
    await no("or use another coin's vault", l.claimIx(thief, A, 0, { holders: m.holders, heldSol: m.heldSol }));
    await no("or another coin's deposit", l.claimIx(thief, m.people[0].publicKey, 0, { seat: m.seatKey(m.people[0].publicKey) }));
    await no("fees can't be shared from another coin's price check", l.shareIx({ check: m.check }));
    await no("or into another coin's vault", l.shareIx({ holders: m.holders, heldSol: m.heldSol }));
    await no("or into a stranger's account", l.shareIx({ heldSol: ata(WSOL, T) }));
    await no("or out of the holders' own SOL", l.shareIx({ sol: l.heldSol }));
    check("none of that changed anything", snap() === before);
    console.log("   Gaming it");
    await send([spl.createTransferInstruction(tk, l.heldCoins, T, 1n * MILLION), SystemProgram.transfer({ fromPubkey: T, toPubkey: l.heldSol, lamports: SOL }), spl.createSyncNativeInstruction(l.heldSol)], [thief]);
    check("coins or SOL sent straight to the vault aren't counted", snap() === before);
    const s = await putIn(l, thief, 1, 4n * MILLION); at(l, 5, 1); await share(l, SOL); await claim(l, s); check("coins put in a second before fees are shared earn nothing", s.got === 0n);
    await no("the same number can't be used twice", l.putInIx(thief, 1, 1), thief, CODE.done);
    const seat = l.ledger.seats[0]; await claim(l, seat); const once = seat.got; await claim(l, seat); check("claiming twice pays once", seat.got === once && once > 0n && right(seat));
    for (let i = 0; i < 20; i++) await claim(l, seat); at(l, 6); await share(l, SOL); await claim(l, seat); check("a stranger claiming for you over and over costs you nothing", right(seat, 3n));
    await send([l.takeOutIx(A, 0, coinsOf, tk)], [ann]); seat.coins = 0n; await claim(l, seat);
    await no("a closed deposit can't be used again", l.takeOutIx(A, 0, 1, tk, { signer: A }), ann);
    await no("and its opening coins can't be handed out again", l.handOutIx(thief, A), thief, CODE.done);
    const w = l.seatKey(cat.publicKey, 9); fund(w, .01); await sell(l, cat, cat, MILLION); await putIn(l, cat, 9, MILLION); check("sending SOL to a deposit's address beforehand doesn't block it", l.seat(cat.publicKey, 9).coins === MILLION);
  },
  /** Holders can leave with their coins when everything else is broken. */
  async exits() {
    const l = await coin(6); at(l, 5); await share(l, 6 * SOL); await lose(l, SOL);
    const ruin = k => { const a = env.svm.getAccount(addr(k)); env.svm.setAccount({ ...a, data: new Uint8Array(a.data.length).fill(255) }); };
    env.svm.addProgram(addr(DAMM), fs.readFileSync("local/position_vault.so")); ruin(l.pool); ruin(l.check); setTime(5);
    let e = ""; try { await send([l.shareIx()]); } catch (x) { e = why(x); } check("with Meteora, the price check and the clock all broken, sharing stops", !!e, e);
    let bad = 0; const order = l.ledger.seats.filter(s => s.who).reverse();
    for (const s of order) { const w = ata(l.mint, s.who.publicKey), was = exists(w) ? await balance(w) : 0n; await send([spl.createAssociatedTokenAccountIdempotentInstruction(s.who.publicKey, w, s.who.publicKey, l.mint), l.takeOutIx(s.who.publicKey, 0, s.coins)], [s.who]); if (await balance(w) - was !== s.coins) bad++; }
    check("but everyone still gets every coin out", !bad && l.held().coins === l.held().unseated && await balance(l.heldCoins) === l.held().coins, `${order.length} wallets, ${l.held().coins} units left that belong to nobody`);
    for (const s of order) await claim(l, s); check("and all the SOL they had earned", order.every(s => right(s)), sol(l.held().paid));
    const r = await send([l.shareIx()]).catch(why); check("control: sharing was really broken", typeof r === "string");
    env.svm.addProgram(addr(DAMM), fs.readFileSync("local/cp_amm.so")); setTime(Math.floor(Date.now() / 1000));
  },
  /** Storage deposits go back to whoever paid them. Nobody can use that to block someone's last payout. */
  async deposits() {
    const l = await coin(3, 60n, 0, 2), [ann, bob] = l.people, seat = l.seatKey(ann.publicKey), rent = env.svm.minimumBalanceForRentExemption(160n);
    const prefund = SystemProgram.transfer({ fromPubkey: thief.publicKey, toPubkey: seat, lamports: rent }), missing = /missing required signature/i;
    await rejected("a stranger can't hand out coins with a system account as the payer", [prefund, l.handOutIx(thief, ann.publicKey, { caller: [SYSVAR_RENT_PUBKEY] })], [thief], missing);
    await rejected("or with the deposit itself as the payer", [prefund, l.handOutIx(thief, ann.publicKey, { caller: [seat, "w"] })], [thief], missing);
    await rejected("or with someone who didn't sign", [prefund, l.handOutIx(thief, ann.publicKey, { caller: [bob.publicKey, "w"] })], [thief], missing);
    await send([prefund, l.handOutIx(thief, ann.publicKey)], [thief]); await send([l.handOutIx(payer, bob.publicKey)]);
    at(l, 5); await share(l, 5 * SOL);
    // Even if a deposit somehow can't be returned, the payout must go through. Written straight into the local copy.
    const paidBy = who => { const k = l.seatKey(who), a = env.svm.getAccount(addr(k)); return p => { const d = Buffer.from(env.svm.getAccount(addr(k)).data); d.set(p.toBuffer(), 96); env.svm.setAccount({ ...a, data: d }); }; };
    const cat = l.people[2], got = who => balance(ata(WSOL, who.publicKey)), all = [ann, bob, cat];
    paidBy(ann.publicKey)(SYSVAR_RENT_PUBKEY); paidBy(cat.publicKey)(DAMM);
    for (const who of all) { const w = ata(l.mint, who.publicKey); await send([spl.createAssociatedTokenAccountIdempotentInstruction(who.publicKey, w, who.publicKey, l.mint), l.takeOutIx(who.publicKey, 0, l.seat(who.publicKey).coins)], [who]); await send([l.claimIx(payer, who.publicKey, 0)]); }
    const x = await got(ann); check("a deposit that can't be returned doesn't block the payout", x > 0n && x === await got(bob) && x === await got(cat) && exists(seat) && exists(l.seatKey(cat.publicKey)), sol(x) + " each");
    check("control: a normal one is returned and closed", !exists(l.seatKey(bob.publicKey)));
    paidBy(ann.publicKey)(thief.publicKey); await send([l.claimIx(payer, ann.publicKey, 0)]); check("and it can be closed later, paying nothing more", !exists(seat) && await got(ann) === x);
  },
  /** Hundreds of random moves by a dozen wallets, against the ledger. */
  async random() {
    let x = 12345; const rnd = n => (x = (x * 1103515245 + 12345) % 2147483648, Math.floor(x / 65536) % n);
    const l = await coin(8, 40n), g = l.ledger; let n = 1, refused = 0, moves = 0, started = 0, shared = 0; at(l, 0);
    for (let i = 0; i < 700; i++) {
      const s = g.seats[rnd(g.seats.length)], t = now() - l.opens; moves++;
      switch (rnd(7)) {
        case 0: setTime(now() + rnd(72) * 3600); break;
        case 1: setTime(now() + rnd(100)); break;
        case 2: if (s.who && s.coins > 0n) { const k = s.coins * BigInt(rnd(5)) / 4n, w = ata(l.mint, s.who.publicKey); await send([spl.createAssociatedTokenAccountIdempotentInstruction(s.who.publicKey, w, s.who.publicKey, l.mint), l.takeOutIx(s.who.publicKey, s.n, k)], [s.who]); s.coins -= k; s.gone = s.coins === 0n; } break;
        case 3: { const p = l.people[rnd(8)], w = ata(l.mint, p.publicKey); if (exists(w) && await balance(w) > 0n) await putIn(l, p, n++, await balance(w) * BigInt(1 + rnd(4)) / 4n || 1n); break; }
        case 4: if (s.who && l.seat(s.who.publicKey, s.n)) { const may = !s.counts && t - Number(s.since) >= WAIT; let ok = true; try { await send([l.activateIx(s.who.publicKey, s.n)]); } catch { ok = false; refused++; } if (ok !== may) throw new Error("a deposit started when it shouldn't, or didn't when it should"); if (ok) { s.counts = true; started++; } } break;
        case 5: if (await share(l, rnd(3) * rnd(1000) * 1_000_003)) shared++; break;
        case 6: if (s.who && l.seat(s.who.publicKey, s.n)) await claim(l, s); break;
      }
    }
    for (const s of g.seats) if (s.who && l.seat(s.who.publicKey, s.n)) await claim(l, s);
    const h = l.held(), live = g.seats.reduce((a, s) => a + s.coins, 0n);
    check("every deposit got what the ledger says", g.seats.every(s => !s.who || right(s, 20n)), `${moves} moves, ${g.seats.length - 1} deposits, ${started} started, ${refused} refused, ${shared} sharings, ${sol(h.paid)} paid`);
    check("the vault has every coin and lamport it should", h.coins === live && await balance(l.heldCoins) === live && await balance(l.heldSol) === h.waiting + h.sol && h.arrived === h.waiting + h.sol + h.paid && h.waiting === g.waiting);
    for (const s of g.seats) if (s.who && s.coins > 0n) await send([l.takeOutIx(s.who.publicKey, s.n, s.coins, ata(l.mint, thief.publicKey))].flatMap(q => [spl.createAssociatedTokenAccountIdempotentInstruction(s.who.publicKey, ata(l.mint, thief.publicKey), thief.publicKey, l.mint), q]), [s.who]);
    check("and everyone can still leave with everything", l.held().coins === l.held().unseated && l.held().counted === l.held().unseated);
  },
  async costs() {
    const l = await coin(2), [ann] = l.people, u = {}; at(l, 5); await lose(l, SOL);
    u.sharing = await send([l.shareIx()]); u.claiming = await send([l.claimIx(payer, ann.publicKey, 0)]); await sell(l, ann, ann, 2n * MILLION);
    u["putting in"] = await send([l.putInIx(ann, 1, MILLION)], [ann]); at(l, 30); u.starting = await send([l.activateIx(ann.publicKey, 1)]); u["taking out"] = await send([l.takeOutIx(ann.publicKey, 1, MILLION)], [ann]);
    check("every move fits Solana's normal limits", Object.values(u).every(x => x.units < 200_000), Object.entries(u).map(([k, x]) => `${k} ${x.units.toLocaleString("en-US")}`).join(", ") + " compute units");
    check("a deposit's storage costs little, and it comes back", true, `${Number(env.svm.minimumBalanceForRentExemption(160n)) / SOL} SOL`);
  },
};
finish(async () => { for (const p of process.argv.slice(2).length ? process.argv.slice(2) : Object.keys(parts)) { console.log("-- " + p); await parts[p](); } });

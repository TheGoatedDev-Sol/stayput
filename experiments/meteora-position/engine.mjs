// Shared helpers: Meteora's real program in LiteSVM, a local Solana engine. No real money, no wallet files.
import fs from "node:fs";
import { Connection, Keypair, PublicKey, Transaction } from "@solana/web3.js";
import { address, getTransactionDecoder } from "@solana/kit";
import { FailedTransactionMetadata, LiteSVM } from "litesvm";
import * as spl from "@solana/spl-token";
import * as sdk from "@meteora-ag/cp-amm-sdk";

const { CpAmm, CpAmmIdl } = sdk;
export const DAMM = new PublicKey("cpamdpZCGKUy5JxQXB4dcpGPiikHawvSWAd6mEn1sGG");
export const TOKEN = spl.TOKEN_PROGRAM_ID, WSOL = spl.NATIVE_MINT, SOL = 1_000_000_000;
export const payer = Keypair.generate(), thief = Keypair.generate();
export const addr = k => address(k.toBase58());

/** Holds the local Solana engine. Replaceable, so a test can work on a throwaway copy. */
export const env = {};
export const now = () => Number(env.svm.getClock().unixTimestamp);
export const setTime = t => { const c = env.svm.getClock(); c.unixTimestamp = BigInt(t); env.svm.setClock(c); };
export const fund = (k, sol) => env.svm.airdrop(addr(k), BigInt(Math.round(sol * SOL)));
export function start(ours, file) {
  env.svm = new LiteSVM().withNativeMints().withBlockhashCheck(false).withTransactionHistory(0n);   // lets a test resend one signed reading many times
  setTime(Math.floor(Date.now() / 1000));
  env.svm.addProgram(addr(DAMM), fs.readFileSync("local/cp_amm.so")); env.svm.addProgram(addr(ours), fs.readFileSync(file));
  fund(payer.publicKey, 1000); fund(thief.publicKey, 100);
}

/** Lets Meteora's library read accounts from the local engine instead of the network. */
class Local extends Connection {
  constructor() { super("http://127.0.0.1:1"); }
  async getAccountInfo(k) {
    const a = env.svm.getAccount(addr(k)); if (!a.exists) return null;
    return { data: Buffer.from(a.data), owner: new PublicKey(a.programAddress), lamports: Number(a.lamports), executable: a.executable, rentEpoch: 0 };
  }
  async getAccountInfoAndContext(k) { return { context: { slot: 1 }, value: await this.getAccountInfo(k) }; }
  async getMultipleAccountsInfo(ks) { return Promise.all(ks.map(k => this.getAccountInfo(k))); }
  async getSlot() { return Number(env.svm.getClock().slot); }
  async getBlockTime() { return Number(env.svm.getClock().unixTimestamp); }
}
export const connection = new Local(), amm = new CpAmm(connection);

export const result = { failed: 0 };
export const check = (name, ok, detail = "") => { if (!ok) result.failed++; console.log(`${ok ? "PASS" : "FAIL"}  ${name}${detail ? `  (${detail})` : ""}`); };
export async function send(ixs, signers = [payer]) {
  env.svm.expireBlockhash();
  const tx = new Transaction().add(...ixs); tx.recentBlockhash = env.svm.latestBlockhash(); tx.feePayer = signers[0].publicKey; tx.sign(...signers);
  const r = env.svm.sendTransaction(getTransactionDecoder().decode(tx.serialize()));
  if (r instanceof FailedTransactionMetadata) { const e = new Error(r.toString()); e.logs = r.meta().logs(); throw e; }
  return { units: Number(r.computeUnitsConsumed()), bytes: tx.serialize().length };
}
export const why = e => { const t = e.logs?.join("\n") ?? ""; return t.match(/Error Code: \w+/)?.[0] ?? t.match(/failed: [^\n]*/)?.[0] ?? e.message; };
export async function rejected(name, ixs, signers, reason) {
  try { await send(ixs, signers); check(name, false, "it went through"); } catch (e) { check(name, reason.test(why(e)), why(e)); }
}

// Accounts for a Meteora instruction, in the order Meteora's published interface lists them.
export const metas = (name, a) => CpAmmIdl.instructions.find(i => i.name === name).accounts.map(x => {
  if (!a[x.name]) throw new Error("missing " + x.name);
  return { pubkey: a[x.name], isSigner: !!x.signer, isWritable: !!x.writable };
});
export async function finish(main) {
  try { await main(); } catch (e) { result.failed++; console.log("ERROR", e.stack?.slice(0, 1500), (e.logs ?? []).slice(-12).join("\n")); }
  console.log(result.failed ? `${result.failed} failed` : "all passed"); process.exit(result.failed ? 1 : 0);
}

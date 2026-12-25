// Can a program own a permanently locked Meteora DAMM v2 position and collect its fees?
// Runs Meteora's real program in LiteSVM, a local Solana engine. No real money, and no wallet files are used.
import fs from "node:fs";
import { Connection, Keypair, PublicKey, SystemProgram, Transaction, TransactionInstruction } from "@solana/web3.js";
import { address, getTransactionDecoder } from "@solana/kit";
import { FailedTransactionMetadata, LiteSVM } from "litesvm";
import * as spl from "@solana/spl-token";
import BN from "bn.js";
import * as sdk from "@meteora-ag/cp-amm-sdk";

const { CpAmm, CpAmmIdl } = sdk;
const DAMM = new PublicKey("cpamdpZCGKUy5JxQXB4dcpGPiikHawvSWAd6mEn1sGG");
const TOKEN = spl.TOKEN_PROGRAM_ID, WSOL = spl.NATIVE_MINT, SOL = 1_000_000_000;
const payer = Keypair.generate(), thief = Keypair.generate(), ours = Keypair.generate().publicKey;
const addr = k => address(k.toBase58());

let svm = new LiteSVM().withNativeMints();
const clock = svm.getClock(); clock.unixTimestamp = BigInt(Math.floor(Date.now() / 1000)); svm.setClock(clock);
svm.addProgram(addr(DAMM), fs.readFileSync("local/cp_amm.so"));
svm.addProgram(addr(ours), fs.readFileSync("local/position_vault.so"));
svm.airdrop(addr(payer.publicKey), BigInt(1000 * SOL)); svm.airdrop(addr(thief.publicKey), BigInt(5 * SOL));

/** Lets Meteora's library read accounts from the local engine instead of the network. */
class Local extends Connection {
  constructor() { super("http://127.0.0.1:1"); }
  async getAccountInfo(k) {
    const a = svm.getAccount(addr(k)); if (!a.exists) return null;
    return { data: Buffer.from(a.data), owner: new PublicKey(a.programAddress), lamports: Number(a.lamports), executable: a.executable, rentEpoch: 0 };
  }
  async getAccountInfoAndContext(k) { return { context: { slot: 1 }, value: await this.getAccountInfo(k) }; }
  async getMultipleAccountsInfo(ks) { return Promise.all(ks.map(k => this.getAccountInfo(k))); }
  async getSlot() { return Number(svm.getClock().slot); }
  async getBlockTime() { return Number(svm.getClock().unixTimestamp); }
}
const connection = new Local(), amm = new CpAmm(connection);

let failed = 0;
const check = (name, ok, detail = "") => { if (!ok) failed++; console.log(`${ok ? "PASS" : "FAIL"}  ${name}${detail ? `  (${detail})` : ""}`); };
async function send(ixs, signers = [payer]) {
  svm.expireBlockhash();
  const tx = new Transaction().add(...ixs); tx.recentBlockhash = svm.latestBlockhash(); tx.feePayer = signers[0].publicKey; tx.sign(...signers);
  const r = svm.sendTransaction(getTransactionDecoder().decode(tx.serialize()));
  if (r instanceof FailedTransactionMetadata) { const e = new Error(r.toString()); e.logs = r.meta().logs(); throw e; }
}
const why = e => { const t = e.logs?.join("\n") ?? ""; return t.match(/Error Code: \w+/)?.[0] ?? t.match(/failed: [^\n]*/)?.[0] ?? e.message; };
async function rejected(name, ixs, signers, reason) {
  try { await send(ixs, signers); check(name, false, "it went through"); } catch (e) { check(name, reason.test(why(e)), why(e)); }
}

// Accounts for a Meteora instruction, in the order Meteora's published interface lists them.
const metas = (name, a) => CpAmmIdl.instructions.find(i => i.name === name).accounts.map(x => {
  if (!a[x.name]) throw new Error("missing " + x.name);
  return { pubkey: a[x.name], isSigner: !!x.signer, isWritable: !!x.writable };
});
/** The same instruction sent through our program, which signs for the vault. */
const viaOurs = (tag, name, a, args = Buffer.alloc(0)) => new TransactionInstruction({ programId: ours, data: Buffer.concat([Buffer.from([tag]), args]),
  keys: [{ pubkey: DAMM, isSigner: false, isWritable: false }, ...metas(name, a).map(k => ({ ...k, isSigner: false }))] });
const direct = (name, a, args = Buffer.alloc(0)) => new TransactionInstruction({ programId: DAMM, keys: metas(name, a),
  data: Buffer.concat([Buffer.from(CpAmmIdl.instructions.find(i => i.name === name).discriminator), args]) });

async function main() {
  const mintKey = Keypair.generate(), mint = mintKey.publicKey, mine = spl.getAssociatedTokenAddressSync(mint, payer.publicKey);
  await send([SystemProgram.createAccount({ fromPubkey: payer.publicKey, newAccountPubkey: mint, space: spl.MINT_SIZE, programId: TOKEN,
      lamports: Number(svm.minimumBalanceForRentExemption(BigInt(spl.MINT_SIZE))) }),
    spl.createInitializeMint2Instruction(mint, 6, payer.publicKey, null), spl.createAssociatedTokenAccountInstruction(payer.publicKey, mine, payer.publicKey, mint),
    spl.createMintToInstruction(mint, mine, payer.publicKey, 1_000_000_000_000_000n)], [payer, mintKey]);
  const wsol = spl.getAssociatedTokenAddressSync(WSOL, payer.publicKey);
  await send([spl.createAssociatedTokenAccountInstruction(payer.publicKey, wsol, payer.publicKey, WSOL),
    SystemProgram.transfer({ fromPubkey: payer.publicKey, toPubkey: wsol, lamports: 200 * SOL }), spl.createSyncNativeInstruction(wsol)]);

  const pool = sdk.deriveCustomizablePoolAddress(mint, WSOL);
  const [vault] = PublicKey.findProgramAddressSync([Buffer.from("vault"), pool.toBuffer()], ours);
  const nft = Keypair.generate(), position = sdk.derivePositionAddress(nft.publicKey), positionNftAccount = sdk.derivePositionNftAccount(nft.publicKey);
  const tokenAAmount = new BN("500000000000000"), tokenBAmount = new BN(50 * SOL);   // half the supply and 50 SOL
  const collectFeeMode = sdk.CollectFeeMode.OnlyB;
  const { initSqrtPrice, liquidityDelta } = amm.preparePoolCreationParams({ tokenAAmount, tokenBAmount, minSqrtPrice: sdk.MIN_SQRT_PRICE, maxSqrtPrice: sdk.MAX_SQRT_PRICE, collectFeeMode });
  const baseFee = sdk.getBaseFeeParams({ baseFeeMode: sdk.BaseFeeMode.FeeTimeSchedulerLinear, feeTimeSchedulerParam: { startingFeeBps: 150, endingFeeBps: 150, numberOfPeriod: 0, totalDuration: 0 } }, 9, sdk.ActivationType.Timestamp);
  const { tx } = await amm.createCustomPool({ payer: payer.publicKey, creator: vault, positionNft: nft.publicKey, tokenAMint: mint, tokenBMint: WSOL, tokenAAmount, tokenBAmount,
    sqrtMinPrice: sdk.MIN_SQRT_PRICE, sqrtMaxPrice: sdk.MAX_SQRT_PRICE, liquidityDelta, initSqrtPrice, poolFees: { baseFee, compoundingFeeBps: 0, padding: 0, dynamicFee: null },
    hasAlphaVault: false, activationType: sdk.ActivationType.Timestamp, collectFeeMode, activationPoint: null, tokenAProgram: TOKEN, tokenBProgram: TOKEN });
  await send(tx.instructions, [payer, nft]);
  const owner = (await spl.getAccount(connection, positionNftAccount, "confirmed", spl.TOKEN_2022_PROGRAM_ID)).owner;
  check("a pool can be created with our program as the position owner", owner.equals(vault));

  const vaultCoin = spl.getAssociatedTokenAddressSync(mint, vault, true), vaultSol = spl.getAssociatedTokenAddressSync(WSOL, vault, true);
  const thiefCoin = spl.getAssociatedTokenAddressSync(mint, thief.publicKey), thiefSol = spl.getAssociatedTokenAddressSync(WSOL, thief.publicKey);
  await send([[vaultCoin, vault, mint], [vaultSol, vault, WSOL], [thiefCoin, thief.publicKey, mint], [thiefSol, thief.publicKey, WSOL]]
    .map(([a, o, m]) => spl.createAssociatedTokenAccountInstruction(payer.publicKey, a, o, m)));
  const acc = { pool_authority: sdk.derivePoolAuthority(), pool, position, token_a_account: vaultCoin, token_b_account: vaultSol,
    token_a_vault: sdk.deriveTokenVaultAddress(mint, pool), token_b_vault: sdk.deriveTokenVaultAddress(WSOL, pool), token_a_mint: mint, token_b_mint: WSOL,
    position_nft_account: positionNftAccount, signer: vault, token_a_program: TOKEN, token_b_program: TOKEN,
    event_authority: PublicKey.findProgramAddressSync([Buffer.from("__event_authority")], DAMM)[0], program: DAMM };

  let p = await amm.fetchPositionState(position); const all = p.unlockedLiquidity, zero = Buffer.alloc(16);
  // Control: on a throwaway copy, the same withdrawal does work while the liquidity is unlocked.
  const real = svm; svm = LiteSVM.fromBytes(real.toBytes());
  let control = ""; try { await send([viaOurs(2, "remove_all_liquidity", acc, zero)]); } catch (e) { control = why(e); }
  const pulled = (await spl.getAccount(connection, vaultSol)).amount; svm = real;
  check("control: before locking, the withdrawal route works", !control && pulled > BigInt(49 * SOL), control || `${Number(pulled) / SOL} SOL`);
  await send([viaOurs(0, "permanent_lock_position", acc, all.toArrayLike(Buffer, "le", 16))]);
  p = await amm.fetchPositionState(position);
  check("our program can lock all the liquidity permanently", p.unlockedLiquidity.isZero() && p.permanentLockedLiquidity.eq(all));

  const trade = async (input, amount) => send((await amm.swap2({ payer: payer.publicKey, pool, inputTokenMint: input, outputTokenMint: input.equals(WSOL) ? mint : WSOL, tokenAMint: mint, tokenBMint: WSOL,
    tokenAVault: acc.token_a_vault, tokenBVault: acc.token_b_vault, tokenAProgram: TOKEN, tokenBProgram: TOKEN, referralTokenAccount: null, swapMode: sdk.SwapMode.ExactIn, amountIn: new BN(amount), minimumAmountOut: new BN(1) })).instructions
    .filter(i => !(i.programId.equals(TOKEN) && i.data[0] === 9)));   // keep our wrapped SOL account open
  const solIn = async () => (await spl.getAccount(connection, wsol)).amount;
  await trade(WSOL, 10 * SOL); const before = await solIn(); await trade(mint, "20000000000000"); const out = (await solIn()) - before;

  await rejected("a stranger can't collect the fees directly", [direct("claim_position_fee", { ...acc, signer: thief.publicKey, token_a_account: thiefCoin, token_b_account: thiefSol })], [thief], /./);
  await rejected("a stranger can't make our program pay them", [viaOurs(1, "claim_position_fee", { ...acc, token_a_account: thiefCoin, token_b_account: thiefSol })], [thief], /IllegalOwner|owner is not allowed/i);
  await send([viaOurs(1, "claim_position_fee", acc)], [thief]);
  const got = (await spl.getAccount(connection, vaultSol)).amount, coins = (await spl.getAccount(connection, vaultCoin)).amount;
  const fee = 10 * SOL * .015 + Number(out) / .985 * .015, share = Number(got) / fee;
  check("our program can collect the fees, whoever triggers it", got > 0n, `${Number(got) / SOL} SOL from ${(fee / SOL).toFixed(6)} SOL of fees`);
  check("we receive 80% of a 1.50% fee", Math.abs(share - .8) < 1e-6, `${(share * 100).toFixed(4)}%`);
  check("all fees arrive in SOL, none in the coin", coins === 0n);
  await rejected("not even our program can take the locked liquidity out", [viaOurs(2, "remove_all_liquidity", acc, zero)], [payer], /./);

  // Meteora can switch a pool off. Its operator key isn't ours, so set that flag in the local copy.
  await trade(WSOL, 5 * SOL); await trade(mint, 1_000_000_000);
  const account = svm.getAccount(addr(pool)), raw = Buffer.from(account.data), decode = d => amm._program.coder.accounts.decode("pool", d);
  let at = -1;
  for (let i = 8; i < raw.length && at < 0; i++) { const c = Buffer.from(raw); c[i] = 1; if (raw[i] === 0 && decode(c).poolStatus === 1) at = i; }
  if (at < 0) throw new Error("pool status flag not found");
  raw[at] = 1; svm.setAccount({ ...account, data: raw });
  let blocked = ""; try { await trade(mint, 1_000_000_001); } catch (e) { blocked = why(e); }
  check("a switched-off pool stops trading", (await amm.fetchPoolState(pool)).poolStatus === 1 && !!blocked, blocked);
  const was = (await spl.getAccount(connection, vaultSol)).amount;
  let error = ""; try { await send([viaOurs(1, "claim_position_fee", acc)]); } catch (e) { error = why(e); }
  const now = (await spl.getAccount(connection, vaultSol)).amount;
  check("fees already earned can still be collected from a switched-off pool", !error && now > was, error || `${Number(now - was) / SOL} SOL`);
}
try { await main(); } catch (e) { failed++; console.log("ERROR", e.stack?.slice(0, 1200), (e.logs ?? []).slice(-12).join("\n")); }
console.log(failed ? `${failed} failed` : "all passed"); process.exit(failed ? 1 : 0);

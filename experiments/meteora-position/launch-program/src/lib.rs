//! Test program, not for real use. A whole launch: a timed window where everyone gets one price, then one
//! transaction that creates the coin, creates a Meteora pool with all the SOL and locks it for good.
//!
//! The coin does not exist until that transaction, so nobody can create its pool first.
use solana_program::{
    account_info::AccountInfo, clock::Clock, declare_id, entrypoint, entrypoint::ProgramResult,
    instruction::{AccountMeta, Instruction}, program::invoke_signed, program_error::ProgramError, pubkey::Pubkey,
    rent::Rent, sysvar::Sysvar,
};
mod damm { super::declare_id!("cpamdpZCGKUy5JxQXB4dcpGPiikHawvSWAd6mEn1sGG"); }
mod token { super::declare_id!("TokenkegQfeZyiNwAJbNbGKPFXCWuBvf9Ss623VQ5DA"); }
mod token22 { super::declare_id!("TokenzQdBNbLqP5VEhdkAS6EPFLC1PHnBqCXEpPxuEb"); }
mod ata { super::declare_id!("ATokenGPvbdGVxr1b2hvZbsiqW5xWH25efTNsLJA8knL"); }
mod system { super::declare_id!("11111111111111111111111111111111"); }
mod wsol { super::declare_id!("So11111111111111111111111111111111111111112"); }

const SUPPLY: u64 = 1_000_000_000_000_000; // 1 billion coins, 6 decimals
const HALF: u64 = SUPPLY / 2;
const TRADING_DELAY: u64 = 600; // seconds after launch, so everyone can have their coins first
const REFUND_AFTER: u64 = 3 * 24 * 3600; // launching stops and refunds start this long after the window closes
const START_CAP: u64 = 2_000_000_000; // 2 SOL
const RENT_DEPOSIT: u64 = 100_000_000; // paid by whoever launches, unused part returned
const MIN_SQRT_PRICE: u128 = 4_295_048_016;
const MAX_SQRT_PRICE: u128 = 79_226_673_521_066_979_257_578_248_091;
const FEE_NUMERATOR: u64 = 15_000_000; // 1.50% of 1,000,000,000

const WINDOW_CLOSED: u32 = 1;
const WINDOW_OPEN: u32 = 2;
const OVER_WALLET_CAP: u32 = 3;
const OVER_TEAM_CAP: u32 = 4;
const WRONG_ACCOUNT: u32 = 5;
const ALREADY_DONE: u32 = 6;
const WRONG_PRICE: u32 = 7;
const NOT_LAUNCHED: u32 = 8;
const TOO_LATE: u32 = 9;
const TOO_EARLY: u32 = 10;

type Res<T> = Result<T, ProgramError>;
fn need(ok: bool, code: u32) -> ProgramResult { if ok { Ok(()) } else { Err(ProgramError::Custom(code)) } }

/// Layout: launched 0, team 1..33, id 33..41, end 41..49, total 49..57, team SOL 57..65.
const LAUNCH_SIZE: usize = 65;
/// Layout: SOL 0..8, handed out 8.
const RECEIPT_SIZE: usize = 9;

fn get(a: &AccountInfo, at: usize) -> Res<u64> {
    let d = a.try_borrow_data()?;
    Ok(u64::from_le_bytes(d.get(at..at + 8).ok_or(ProgramError::InvalidAccountData)?.try_into().unwrap()))
}
fn set(a: &AccountInfo, at: usize, v: u64) -> ProgramResult {
    a.try_borrow_mut_data()?.get_mut(at..at + 8).ok_or(ProgramError::AccountDataTooSmall)?.copy_from_slice(&v.to_le_bytes());
    Ok(())
}
fn arg(d: &[u8], at: usize, len: usize) -> Res<&[u8]> { d.get(at..at + len).ok_or(ProgramError::InvalidInstructionData) }
fn arg64(d: &[u8], at: usize) -> Res<u64> { Ok(u64::from_le_bytes(arg(d, at, 8)?.try_into().unwrap())) }

fn w(k: &Pubkey) -> AccountMeta { AccountMeta::new(*k, false) }
fn r(k: &Pubkey) -> AccountMeta { AccountMeta::new_readonly(*k, false) }
fn ws(k: &Pubkey) -> AccountMeta { AccountMeta::new(*k, true) }
fn rs(k: &Pubkey) -> AccountMeta { AccountMeta::new_readonly(*k, true) }
fn call(program: Pubkey, metas: Vec<AccountMeta>, data: Vec<u8>, a: &[AccountInfo], seeds: &[&[&[u8]]]) -> ProgramResult {
    invoke_signed(&Instruction { program_id: program, accounts: metas, data }, a, seeds)
}
fn pay(from: &Pubkey, to: &Pubkey, amount: u64, a: &[AccountInfo], seeds: &[&[&[u8]]]) -> ProgramResult {
    call(system::ID, vec![ws(from), w(to)], [&2u32.to_le_bytes()[..], &amount.to_le_bytes()].concat(), a, seeds)
}
/// Creates an account at an address of ours. Works even if a stranger already sent lamports there.
fn create(payer: &Pubkey, payer_seeds: &[&[u8]], new: &AccountInfo, seeds: &[&[u8]], size: usize, owner: Pubkey, a: &[AccountInfo]) -> ProgramResult {
    let missing = Rent::get()?.minimum_balance(size).saturating_sub(new.lamports());
    if missing > 0 {
        if payer_seeds.is_empty() { pay(payer, new.key, missing, a, &[])? } else { pay(payer, new.key, missing, a, &[payer_seeds])? }
    }
    call(system::ID, vec![ws(new.key)], [&8u32.to_le_bytes()[..], &(size as u64).to_le_bytes()].concat(), a, &[seeds])?;
    call(system::ID, vec![ws(new.key)], [&1u32.to_le_bytes()[..], owner.as_ref()].concat(), a, &[seeds])
}
fn ata_of(owner: &Pubkey, mint: &Pubkey) -> Pubkey {
    Pubkey::find_program_address(&[owner.as_ref(), token::ID.as_ref(), mint.as_ref()], &ata::ID).0
}
fn create_ata(payer: &Pubkey, account: &Pubkey, owner: &Pubkey, mint: &Pubkey, a: &[AccountInfo]) -> ProgramResult {
    call(ata::ID, vec![ws(payer), w(account), r(owner), r(mint), r(&system::ID), r(&token::ID)], vec![1], a, &[])
}
fn close_to(used: u64, target: u64, slack: u64) -> bool { used <= target && target - used <= slack }

entrypoint!(process);
fn process(id: &Pubkey, a: &[AccountInfo], data: &[u8]) -> ProgramResult {
    let (tag, d) = data.split_first().ok_or(ProgramError::InvalidInstructionData)?;
    match tag { 0 => open(id, a, d), 1 => buy(id, a, d), 2 => launch(id, a, d), 3 => hand_out(id, a), 4 => collect(id, a), 5 => refund(id, a), _ => Err(ProgramError::InvalidInstructionData) }
}
fn derive(id: &Pubkey, kind: &[u8], launch: &Pubkey) -> (Pubkey, u8) { Pubkey::find_program_address(&[kind, launch.as_ref()], id) }
fn ours(id: &Pubkey, launch: &AccountInfo) -> ProgramResult { need(launch.owner == id && launch.data_len() == LAUNCH_SIZE, WRONG_ACCOUNT) }

/// Accounts: team, launch, vault, system.
fn open(id: &Pubkey, a: &[AccountInfo], d: &[u8]) -> ProgramResult {
    let [team, l, vault, ..] = a else { return Err(ProgramError::NotEnoughAccountKeys) };
    if !team.is_signer { return Err(ProgramError::MissingRequiredSignature); }
    let n = arg(d, 0, 8)?;
    let (key, bump) = Pubkey::find_program_address(&[b"launch", team.key.as_ref(), n], id);
    need(*l.key == key && *vault.key == derive(id, b"vault", l.key).0, WRONG_ACCOUNT)?;
    need(l.owner != id, ALREADY_DONE)?;
    // A small reserve, so refunds never leave the vault below Solana's minimum balance, which would block them.
    pay(team.key, vault.key, Rent::get()?.minimum_balance(0), a, &[])?;
    create(team.key, &[], l, &[b"launch", team.key.as_ref(), n, &[bump]], LAUNCH_SIZE, *id, a)?;
    l.try_borrow_mut_data()?[1..33].copy_from_slice(team.key.as_ref());
    set(l, 33, arg64(d, 0)?)?;
    set(l, 41, Clock::get()?.unix_timestamp as u64 + arg64(d, 8)?)
}

/// Accounts: buyer, launch, vault, receipt, system. The same limits as `proofs/Launchpad/Window.lean`.
fn buy(id: &Pubkey, a: &[AccountInfo], d: &[u8]) -> ProgramResult {
    let [buyer, l, vault, receipt, ..] = a else { return Err(ProgramError::NotEnoughAccountKeys) };
    if !buyer.is_signer { return Err(ProgramError::MissingRequiredSignature); }
    ours(id, l)?;
    need(*vault.key == derive(id, b"vault", l.key).0, WRONG_ACCOUNT)?;
    need((Clock::get()?.unix_timestamp as u64) < get(l, 41)?, WINDOW_CLOSED)?;
    let (key, bump) = Pubkey::find_program_address(&[b"buy", l.key.as_ref(), buyer.key.as_ref()], id);
    need(*receipt.key == key, WRONG_ACCOUNT)?;
    if receipt.owner != id {
        create(buyer.key, &[], receipt, &[b"buy", l.key.as_ref(), buyer.key.as_ref(), &[bump]], RECEIPT_SIZE, *id, a)?;
    }
    let sol = arg64(d, 0)?;
    let add = |x: u64| x.checked_add(sol).ok_or(ProgramError::ArithmeticOverflow);
    let (total, mine) = (add(get(l, 49)?)?, add(get(receipt, 0)?)?);
    if l.try_borrow_data()?[1..33] == buyer.key.to_bytes() {
        need(5 * mine as u128 <= 2 * total as u128, OVER_TEAM_CAP)?;
        set(l, 57, mine)?;
    } else {
        need(mine <= START_CAP || 25 * mine as u128 <= total as u128, OVER_WALLET_CAP)?;
    }
    set(l, 49, total)?;
    set(receipt, 0, mine)?;
    pay(buyer.key, vault.key, sol, a, &[])
}

/// Anyone may call this once the window has closed. The caller works out the price and liquidity numbers.
/// They are not trusted: the launch fails unless the pool takes half the supply and all the SOL.
fn launch(id: &Pubkey, a: &[AccountInfo], d: &[u8]) -> ProgramResult {
    let [caller, l, vault, mint, coins, sol, wsol_mint, nft, nft_account, pool, position, vault_a, vault_b, authority, events, ..] = a
    else { return Err(ProgramError::NotEnoughAccountKeys) };
    ours(id, l)?;
    need(l.try_borrow_data()?[0] == 0, ALREADY_DONE)?;
    let now = Clock::get()?.unix_timestamp as u64;
    need(now >= get(l, 41)?, WINDOW_OPEN)?;
    need(now < get(l, 41)? + REFUND_AFTER, TOO_LATE)?;
    let ((vk, vb), (mk, mb), (nk, nb)) = (derive(id, b"vault", l.key), derive(id, b"mint", l.key), derive(id, b"nft", l.key));
    need(*vault.key == vk && *mint.key == mk && *nft.key == nk && *wsol_mint.key == wsol::ID, WRONG_ACCOUNT)?;
    need(*coins.key == ata_of(&vk, &mk) && *sol.key == ata_of(&vk, &wsol::ID), WRONG_ACCOUNT)?;
    let (vbump, mbump, nbump) = ([vb], [mb], [nb]);
    let vs: &[&[u8]] = &[b"vault", l.key.as_ref(), &vbump];
    let ms: &[&[u8]] = &[b"mint", l.key.as_ref(), &mbump];
    let ns: &[&[u8]] = &[b"nft", l.key.as_ref(), &nbump];
    let total = get(l, 49)?;
    let (price, liquidity) = (arg(d, 0, 16)?, arg(d, 16, 16)?);

    // The coin: fixed supply, nobody can mint more, nobody can freeze it.
    pay(caller.key, &vk, RENT_DEPOSIT, a, &[])?;
    create(&vk, vs, mint, ms, 82, token::ID, a)?;
    call(token::ID, vec![w(&mk)], [&[20u8, 6][..], vk.as_ref(), &[0]].concat(), a, &[])?;
    create_ata(caller.key, coins.key, &vk, &mk, a)?;
    create_ata(caller.key, sol.key, &vk, &wsol::ID, a)?;
    call(token::ID, vec![w(&mk), w(coins.key), rs(&vk)], [&[7u8][..], &SUPPLY.to_le_bytes()].concat(), a, &[vs])?;
    call(token::ID, vec![w(&mk), rs(&vk)], vec![6, 0, 0], a, &[vs])?;
    pay(&vk, sol.key, total, a, &[vs])?;
    call(token::ID, vec![w(sol.key)], vec![17], a, &[])?;

    // The pool. Everything except price and liquidity is fixed here.
    let before = (get(coins, 64)?, get(sol, 64)?);
    let mut data = vec![20u8, 161, 241, 24, 189, 221, 180, 2];
    data.extend(FEE_NUMERATOR.to_le_bytes());
    data.extend([0u8; 19]); // rest of the base fee: flat, no schedule
    data.extend([0u8; 4]); // no compounding, padding, no dynamic fee
    data.extend(MIN_SQRT_PRICE.to_le_bytes());
    data.extend(MAX_SQRT_PRICE.to_le_bytes());
    data.push(0); // no alpha vault
    data.extend(liquidity);
    data.extend(price);
    data.extend([1u8, 1]); // times in seconds, fees in SOL only
    data.push(1);
    data.extend((now + TRADING_DELAY).to_le_bytes());
    call(damm::ID, vec![r(&vk), ws(&nk), w(nft_account.key), ws(&vk), r(authority.key), w(pool.key), w(position.key), r(&mk), r(&wsol::ID),
        w(vault_a.key), w(vault_b.key), w(coins.key), w(sol.key), r(&token::ID), r(&token::ID), r(&token22::ID), r(&system::ID), r(events.key), r(&damm::ID)],
        data, a, &[vs, ns])?;
    let used = (before.0.saturating_sub(get(coins, 64)?), before.1.saturating_sub(get(sol, 64)?));
    need(close_to(used.0, HALF, HALF / 1_000_000) && close_to(used.1, total, 10), WRONG_PRICE)?;

    // Lock it for good, and give back unused rent.
    let lock = [&[165u8, 176, 125, 6, 231, 171, 186, 213][..], liquidity].concat();
    call(damm::ID, vec![w(pool.key), w(position.key), r(nft_account.key), rs(&vk), r(events.key), r(&damm::ID)], lock, a, &[vs])?;
    l.try_borrow_mut_data()?[0] = 1;
    pay(&vk, caller.key, vault.lamports(), a, &[vs])
}

/// Anyone may call this for any buyer. Accounts: caller, launch, receipt, buyer, mint, vault, vault coins,
/// destination, destination owner, token, system, associated token program.
fn hand_out(id: &Pubkey, a: &[AccountInfo]) -> ProgramResult {
    let [caller, l, receipt, buyer, mint, vault, coins, to, to_owner, ..] = a else { return Err(ProgramError::NotEnoughAccountKeys) };
    ours(id, l)?;
    need(l.try_borrow_data()?[0] == 1, NOT_LAUNCHED)?;
    let (vk, vb) = derive(id, b"vault", l.key);
    let key = Pubkey::find_program_address(&[b"buy", l.key.as_ref(), buyer.key.as_ref()], id).0;
    need(*receipt.key == key && receipt.owner == id && *vault.key == vk && *mint.key == derive(id, b"mint", l.key).0, WRONG_ACCOUNT)?;
    need(receipt.try_borrow_data()?[8] == 0, ALREADY_DONE)?;
    // The team's coins go to a locked address, everyone else's to their own wallet.
    let team = l.try_borrow_data()?[1..33] == buyer.key.to_bytes();
    let owner = if team { derive(id, b"lock", l.key).0 } else { *buyer.key };
    need(*to_owner.key == owner && *to.key == ata_of(&owner, mint.key) && *coins.key == ata_of(&vk, mint.key), WRONG_ACCOUNT)?;
    receipt.try_borrow_mut_data()?[8] = 1;
    create_ata(caller.key, to.key, &owner, mint.key, a)?;
    let amount = (HALF as u128 * get(receipt, 0)? as u128 / get(l, 49)? as u128) as u64;
    call(token::ID, vec![w(coins.key), w(to.key), rs(&vk)], [&[3u8][..], &amount.to_le_bytes()].concat(), a, &[&[b"vault", l.key.as_ref(), &[vb]]])
}

/// Emergency exit, for a coin that still hasn't launched 3 days after its window closed. Anyone may call this for
/// any buyer, and the SOL only goes to that buyer. Accounts: launch, receipt, buyer, vault, system.
fn refund(id: &Pubkey, a: &[AccountInfo]) -> ProgramResult {
    let [l, receipt, buyer, vault, ..] = a else { return Err(ProgramError::NotEnoughAccountKeys) };
    ours(id, l)?;
    need(l.try_borrow_data()?[0] == 0, ALREADY_DONE)?;
    need(Clock::get()?.unix_timestamp as u64 >= get(l, 41)? + REFUND_AFTER, TOO_EARLY)?;
    let (vk, vb) = derive(id, b"vault", l.key);
    let key = Pubkey::find_program_address(&[b"buy", l.key.as_ref(), buyer.key.as_ref()], id).0;
    need(*receipt.key == key && receipt.owner == id && *vault.key == vk, WRONG_ACCOUNT)?;
    need(receipt.try_borrow_data()?[8] == 0, ALREADY_DONE)?;
    receipt.try_borrow_mut_data()?[8] = 1;
    pay(&vk, buyer.key, get(receipt, 0)?, a, &[&[b"vault", l.key.as_ref(), &[vb]]])
}

/// Anyone may call this. Accounts: launch, Meteora, then Meteora's `claim_position_fee` accounts.
fn collect(id: &Pubkey, a: &[AccountInfo]) -> ProgramResult {
    let (l, rest) = a.split_first().ok_or(ProgramError::NotEnoughAccountKeys)?;
    let claim = rest.get(1..16).ok_or(ProgramError::NotEnoughAccountKeys)?;
    ours(id, l)?;
    let ((vk, vb), mk) = (derive(id, b"vault", l.key), derive(id, b"mint", l.key).0);
    need(*claim[3].key == ata_of(&vk, &mk) && *claim[4].key == ata_of(&vk, &wsol::ID), WRONG_ACCOUNT)?;
    let metas = claim.iter().map(|x| AccountMeta { pubkey: *x.key, is_signer: *x.key == vk, is_writable: x.is_writable }).collect();
    call(damm::ID, metas, vec![180, 38, 154, 17, 133, 33, 162, 211], a, &[&[b"vault", l.key.as_ref(), &[vb]]])
}

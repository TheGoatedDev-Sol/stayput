//! Test program, not for real use. A whole launch: a timed window where everyone gets one price, then one
//! transaction that creates the coin, creates a Meteora pool with all the SOL and locks it for good.
//!
//! The coin does not exist until that transaction, so nobody can create its pool first.
use holder_vault::{Seat, Vault};
use price_check::{Check, Day};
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
const WINDOW: u64 = 48 * 3600;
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
const UNREADABLE_POOL: u32 = 11;
const WRONG_DAY: u32 = 12;
/// Errors from the price check logic start here.
const LOGIC: u32 = 20;
/// Errors from the holder vault logic start here.
const HOLDER_LOGIC: u32 = 40;
/// Placeholder. The real one would be a wallet that needs several people to sign.
const PLATFORM: Pubkey = Pubkey::new_from_array(*b"stay put test platform address  ");

type Res<T> = Result<T, ProgramError>;
fn logic(e: price_check::Error) -> ProgramError { ProgramError::Custom(LOGIC + e as u32) }
fn holder_logic(e: holder_vault::Error) -> ProgramError { ProgramError::Custom(HOLDER_LOGIC + e as u32) }
/// Refuses a negative clock instead of reading it as a huge number.
fn now() -> Res<u64> { u64::try_from(Clock::get()?.unix_timestamp).map_err(|_| ProgramError::InvalidArgument) }
fn need(ok: bool, code: u32) -> ProgramResult { if ok { Ok(()) } else { Err(ProgramError::Custom(code)) } }

/// Layout: launched 0, team 1..33, id 33..41, end 41..49, total 49..57, team SOL 57..65, pool 65..97, position 97..129.
const LAUNCH_SIZE: usize = 129;
/// Layout: SOL 0..8, handed out 8.
const RECEIPT_SIZE: usize = 9;
/// A seat in the holder vault, then who paid for its storage, then its launch.
const SEAT_SIZE: usize = Seat::SIZE + 64;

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
    match tag { 0 => open(id, a, d), 1 => buy(id, a, d), 2 => launch(id, a, d), 3 => hand_out(id, a), 4 => record(id, a), 5 => refund(id, a),
        6 => collect(id, a), 7 => settle(id, a), 8 => pay_out(id, a, d),
        9 => open_holders(id, a), 10 => put_in(id, a, d), 11 => activate(id, a), 12 => take_out(id, a, d), 13 => share(id, a), 14 => claim(id, a), _ => Err(ProgramError::InvalidInstructionData) }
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
    set(l, 41, now()? + WINDOW)
}

/// Accounts: buyer, launch, vault, receipt, system. The same limits as `proofs/Launchpad/Window.lean`.
fn buy(id: &Pubkey, a: &[AccountInfo], d: &[u8]) -> ProgramResult {
    let [buyer, l, vault, receipt, ..] = a else { return Err(ProgramError::NotEnoughAccountKeys) };
    if !buyer.is_signer { return Err(ProgramError::MissingRequiredSignature); }
    ours(id, l)?;
    need(*vault.key == derive(id, b"vault", l.key).0, WRONG_ACCOUNT)?;
    need(now()? < get(l, 41)?, WINDOW_CLOSED)?;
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
    let now = now()?;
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
    {
        let mut x = l.try_borrow_mut_data()?;
        x[0] = 1;
        x[65..97].copy_from_slice(pool.key.as_ref());
        x[97..129].copy_from_slice(position.key.as_ref());
    }

    // Start the price check at the price everyone paid, from the moment trading opens.
    let check = a.get(20).ok_or(ProgramError::NotEnoughAccountKeys)?;
    let (ck, cb) = derive(id, b"check", l.key);
    need(*check.key == ck, WRONG_ACCOUNT)?;
    create(&vk, vs, check, &[b"check", l.key.as_ref(), &[cb]], Check::SIZE, *id, a)?;
    Check::create(&mut check.try_borrow_mut_data()?, now + TRADING_DELAY, root_price(pool)?).map_err(logic)?;
    pay(&vk, caller.key, vault.lamports(), a, &[vs])
}

fn is_team(l: &AccountInfo, who: &Pubkey) -> Res<bool> { Ok(l.try_borrow_data()?[1..33] == who.to_bytes()) }
fn move_tokens(from: &Pubkey, to: &Pubkey, owner: &Pubkey, amount: u64, a: &[AccountInfo], seeds: &[&[&[u8]]]) -> ProgramResult {
    call(token::ID, vec![w(from), w(to), rs(owner)], [&[3u8][..], &amount.to_le_bytes()].concat(), a, seeds)
}

/// Once, right after launch, by anyone. The team's coins go to a locked address and everyone else's into the holder vault.
/// Accounts: caller, launch, check, mint, vault, vault coins, lock, lock coins, holders, holders coins, holders SOL, SOL mint,
/// token, system, associated token program.
fn open_holders(id: &Pubkey, a: &[AccountInfo]) -> ProgramResult {
    let [caller, l, check, mint, vault, coins, lock, lock_coins, holders, holder_coins, holder_sol, ..] = a
    else { return Err(ProgramError::NotEnoughAccountKeys) };
    ours(id, l)?;
    need(l.try_borrow_data()?[0] == 1, NOT_LAUNCHED)?;
    check_of(id, l, check)?;
    let ((vk, vb), (hk, hb), lk) = (derive(id, b"vault", l.key), derive(id, b"holders", l.key), derive(id, b"lock", l.key).0);
    need(*vault.key == vk && *holders.key == hk && *lock.key == lk && *mint.key == derive(id, b"mint", l.key).0, WRONG_ACCOUNT)?;
    need(*coins.key == ata_of(&vk, mint.key) && *lock_coins.key == ata_of(&lk, mint.key), WRONG_ACCOUNT)?;
    need(*holder_coins.key == ata_of(&hk, mint.key) && *holder_sol.key == ata_of(&hk, &wsol::ID), WRONG_ACCOUNT)?;
    need(holders.owner != id, ALREADY_DONE)?;
    create(caller.key, &[], holders, &[b"holders", l.key.as_ref(), &[hb]], Vault::SIZE, *id, a)?;
    create_ata(caller.key, lock_coins.key, &lk, mint.key, a)?;
    create_ata(caller.key, holder_coins.key, &hk, mint.key, a)?;
    create_ata(caller.key, holder_sol.key, &hk, &wsol::ID, a)?;
    let team = bought(get(l, 57)?, l)?;
    let everyone_else = HALF - team;
    let opens = Check::load(&mut check.try_borrow_mut_data()?).map_err(logic)?.opens();
    Vault::create(&mut holders.try_borrow_mut_data()?, opens, everyone_else).map_err(holder_logic)?;
    let seeds: &[&[u8]] = &[b"vault", l.key.as_ref(), &[vb]];
    move_tokens(coins.key, lock_coins.key, &vk, team, a, &[seeds])?;
    move_tokens(coins.key, holder_coins.key, &vk, everyone_else, a, &[seeds])
}
/// Coins for this much SOL in the opening window.
fn bought(sol: u64, l: &AccountInfo) -> Res<u64> { Ok((HALF as u128 * sol as u128 / get(l, 49)? as u128) as u64) }

/// Our holder vault for this launch.
fn holders_of(id: &Pubkey, l: &AccountInfo, holders: &AccountInfo) -> Res<u8> {
    ours(id, l)?;
    let (key, bump) = derive(id, b"holders", l.key);
    need(holders.owner == id && *holders.key == key, WRONG_ACCOUNT)?;
    Ok(bump)
}
/// A seat of this launch.
fn seat_of(id: &Pubkey, l: &AccountInfo, seat: &AccountInfo) -> ProgramResult {
    need(seat.owner == id && seat.data_len() == SEAT_SIZE && seat.try_borrow_data()?[Seat::SIZE + 32..] == l.key.to_bytes(), WRONG_ACCOUNT)
}
/// Opening buyers have seat 0. Later deposits use any other number.
fn create_seat(id: &Pubkey, payer: &AccountInfo, l: &AccountInfo, seat: &AccountInfo, owner: &Pubkey, n: u64, a: &[AccountInfo]) -> ProgramResult {
    let n = n.to_le_bytes();
    let (key, bump) = Pubkey::find_program_address(&[b"seat", l.key.as_ref(), owner.as_ref(), &n], id);
    need(*seat.key == key, WRONG_ACCOUNT)?;
    need(seat.owner != id, ALREADY_DONE)?;
    create(payer.key, &[], seat, &[b"seat", l.key.as_ref(), owner.as_ref(), &n, &[bump]], SEAT_SIZE, *id, a)?;
    let mut d = seat.try_borrow_mut_data()?;
    d[Seat::SIZE..Seat::SIZE + 32].copy_from_slice(payer.key.as_ref());
    d[Seat::SIZE + 32..].copy_from_slice(l.key.as_ref());
    Ok(())
}
/// Runs one move of the holder vault on a seat.
fn with_seat<T>(holders: &AccountInfo, seat: &AccountInfo, f: impl FnOnce(&mut Vault, &mut Seat) -> Result<T, holder_vault::Error>) -> Res<T> {
    let (mut v, mut s) = (holders.try_borrow_mut_data()?, seat.try_borrow_mut_data()?);
    f(&mut Vault::load(&mut v).map_err(holder_logic)?, &mut Seat::load(&mut s[..Seat::SIZE]).map_err(holder_logic)?).map_err(holder_logic)
}

/// Gives an opening buyer their seat in the holder vault, where their coins already are. Anyone may call this for any buyer.
/// It makes no difference when. Accounts: caller, launch, receipt, buyer, holders, seat, system.
fn hand_out(id: &Pubkey, a: &[AccountInfo]) -> ProgramResult {
    let [caller, l, receipt, buyer, holders, seat, ..] = a else { return Err(ProgramError::NotEnoughAccountKeys) };
    // The caller is remembered as the one to refund. Without this, a stranger could name an account that can't be refunded.
    if !caller.is_signer { return Err(ProgramError::MissingRequiredSignature); }
    holders_of(id, l, holders)?;
    let key = Pubkey::find_program_address(&[b"buy", l.key.as_ref(), buyer.key.as_ref()], id).0;
    need(*receipt.key == key && receipt.owner == id && !is_team(l, buyer.key)?, WRONG_ACCOUNT)?;
    need(receipt.try_borrow_data()?[8] == 0, ALREADY_DONE)?;
    receipt.try_borrow_mut_data()?[8] = 1;
    create_seat(id, caller, l, seat, buyer.key, 0, a)?;
    let (mut v, mut s) = (holders.try_borrow_mut_data()?, seat.try_borrow_mut_data()?);
    Vault::load(&mut v).map_err(holder_logic)?
        .seat_opening_buyer(&mut s[..Seat::SIZE], &buyer.key.to_bytes(), bought(get(receipt, 0)?, l)?).map_err(holder_logic)
}

/// Puts coins in the holder vault. The number picks the seat's address, any unused one except 0.
/// Accounts: owner, launch, holders, seat, from, holders coins, token, system.
fn put_in(id: &Pubkey, a: &[AccountInfo], d: &[u8]) -> ProgramResult {
    let [owner, l, holders, seat, from, coins, ..] = a else { return Err(ProgramError::NotEnoughAccountKeys) };
    if !owner.is_signer { return Err(ProgramError::MissingRequiredSignature); }
    holders_of(id, l, holders)?;
    let (n, amount) = (arg64(d, 0)?, arg64(d, 8)?);
    need(n != 0 && *coins.key == ata_of(holders.key, &derive(id, b"mint", l.key).0) && !is_team(l, owner.key)?, WRONG_ACCOUNT)?;
    create_seat(id, owner, l, seat, owner.key, n, a)?;
    {
        let (mut v, mut s) = (holders.try_borrow_mut_data()?, seat.try_borrow_mut_data()?);
        Vault::load(&mut v).map_err(holder_logic)?.put_in(&mut s[..Seat::SIZE], &owner.key.to_bytes(), amount, now()?).map_err(holder_logic)?;
    }
    let before = get(coins, 64)?;
    move_tokens(from.key, coins.key, owner.key, amount, a, &[])?;
    need(get(coins, 64)?.checked_sub(before) == Some(amount), WRONG_ACCOUNT)
}

/// Starts a deposit earning once its wait is over. Anyone may call this. Accounts: launch, holders, seat.
fn activate(id: &Pubkey, a: &[AccountInfo]) -> ProgramResult {
    let [l, holders, seat, ..] = a else { return Err(ProgramError::NotEnoughAccountKeys) };
    holders_of(id, l, holders)?;
    seat_of(id, l, seat)?;
    let now = now()?;
    with_seat(holders, seat, |v, s| v.activate(s, now))
}

/// Takes coins out, to any account the owner names. Needs nothing but the vault, the seat and the token program, so no
/// other failure can block it. Accounts: owner, launch, holders, seat, holders coins, destination, token.
fn take_out(id: &Pubkey, a: &[AccountInfo], d: &[u8]) -> ProgramResult {
    let [owner, l, holders, seat, coins, to, ..] = a else { return Err(ProgramError::NotEnoughAccountKeys) };
    if !owner.is_signer { return Err(ProgramError::MissingRequiredSignature); }
    let bump = holders_of(id, l, holders)?;
    seat_of(id, l, seat)?;
    need(*coins.key == ata_of(holders.key, &derive(id, b"mint", l.key).0) && to.key != coins.key, WRONG_ACCOUNT)?;
    let amount = arg64(d, 0)?;
    with_seat(holders, seat, |v, s| v.take_out(s, &owner.key.to_bytes(), amount))?;
    move_tokens(coins.key, to.key, holders.key, amount, a, &[&[b"holders", l.key.as_ref(), &[bump]]])
}

/// Moves the fees a team lost into the holder vault and shares them out. If too few coins are earning, the SOL waits there.
/// Anyone may call this. Accounts: launch, check, vault, vault SOL, holders, holders SOL, token.
fn share(id: &Pubkey, a: &[AccountInfo]) -> ProgramResult {
    let [l, check, vault, sol, holders, holder_sol, ..] = a else { return Err(ProgramError::NotEnoughAccountKeys) };
    holders_of(id, l, holders)?;
    check_of(id, l, check)?;
    let (vk, vb) = derive(id, b"vault", l.key);
    need(*vault.key == vk && *sol.key == ata_of(&vk, &wsol::ID) && *holder_sol.key == ata_of(holders.key, &wsol::ID), WRONG_ACCOUNT)?;
    let amount = Check::load(&mut check.try_borrow_mut_data()?).map_err(logic)?.take_holders();
    {
        let mut v = holders.try_borrow_mut_data()?;
        let mut v = Vault::load(&mut v).map_err(holder_logic)?;
        v.fees_arrive(amount).map_err(holder_logic)?;
        match v.share_out(now()?) { Ok(()) | Err(holder_vault::Error::NotEnoughHolders) => {} Err(e) => return Err(holder_logic(e)) }
    }
    move_tokens(sol.key, holder_sol.key, &vk, amount, a, &[&[b"vault", l.key.as_ref(), &[vb]]])
}

/// Pays a seat's owner what it earned. Anyone may call this, the destination is fixed. A seat with no coins left is closed,
/// and its storage deposit goes back to whoever paid it. Accounts: caller, launch, holders, seat, whoever paid for the seat,
/// holders SOL, destination, owner, SOL mint, token, system, associated token program.
fn claim(id: &Pubkey, a: &[AccountInfo]) -> ProgramResult {
    let [caller, l, holders, seat, payer, sol, to, owner, ..] = a else { return Err(ProgramError::NotEnoughAccountKeys) };
    let bump = holders_of(id, l, holders)?;
    seat_of(id, l, seat)?;
    need(seat.try_borrow_data()?[Seat::SIZE..Seat::SIZE + 32] == payer.key.to_bytes(), WRONG_ACCOUNT)?;
    let (who, amount, empty) = with_seat(holders, seat, |v, s| { let x = v.claim(s)?; Ok((s.owner(), x, s.is_empty())) })?;
    need(owner.key.to_bytes() == who && *to.key == ata_of(owner.key, &wsol::ID) && *sol.key == ata_of(holders.key, &wsol::ID), WRONG_ACCOUNT)?;
    create_ata(caller.key, to.key, owner.key, &wsol::ID, a)?;
    move_tokens(sol.key, to.key, holders.key, amount, a, &[&[b"holders", l.key.as_ref(), &[bump]]])?;
    if empty { close(seat, payer)?; }
    Ok(())
}
/// Closes an empty account of ours and returns its storage deposit. If the deposit can't be returned, the account stays open
/// instead, so this can never block a payment or a decision.
fn close(x: &AccountInfo, payer: &AccountInfo) -> ProgramResult {
    if !payer.is_writable || payer.executable || payer.key == x.key { return Ok(()); }
    let rent = x.lamports();
    **payer.try_borrow_mut_lamports()? = payer.lamports().checked_add(rent).ok_or(ProgramError::ArithmeticOverflow)?;
    **x.try_borrow_mut_lamports()? = 0;
    x.try_borrow_mut_data()?.fill(0);
    x.assign(&system::ID);
    x.resize(0)
}

/// Emergency exit, for a coin that still hasn't launched 3 days after its window closed. Anyone may call this for
/// any buyer, and the SOL only goes to that buyer. Accounts: launch, receipt, buyer, vault, system.
fn refund(id: &Pubkey, a: &[AccountInfo]) -> ProgramResult {
    let [l, receipt, buyer, vault, ..] = a else { return Err(ProgramError::NotEnoughAccountKeys) };
    ours(id, l)?;
    need(l.try_borrow_data()?[0] == 0, ALREADY_DONE)?;
    need(now()? >= get(l, 41)? + REFUND_AFTER, TOO_EARLY)?;
    let (vk, vb) = derive(id, b"vault", l.key);
    let key = Pubkey::find_program_address(&[b"buy", l.key.as_ref(), buyer.key.as_ref()], id).0;
    need(*receipt.key == key && receipt.owner == id && *vault.key == vk, WRONG_ACCOUNT)?;
    need(receipt.try_borrow_data()?[8] == 0, ALREADY_DONE)?;
    receipt.try_borrow_mut_data()?[8] = 1;
    pay(&vk, buyer.key, get(receipt, 0)?, a, &[&[b"vault", l.key.as_ref(), &[vb]]])
}

/// Our check account for this launch.
fn check_of(id: &Pubkey, l: &AccountInfo, check: &AccountInfo) -> ProgramResult {
    need(check.owner == id && *check.key == derive(id, b"check", l.key).0, WRONG_ACCOUNT)
}
/// The live price, straight from Meteora's pool account. If the layout ever changes, the limits we set at launch
/// won't be where we expect them, and the reading is refused instead of guessed.
fn root_price(pool: &AccountInfo) -> Res<u128> {
    need(*pool.owner == damm::ID, WRONG_ACCOUNT)?;
    let d = pool.try_borrow_data()?;
    let at = |i: usize| -> Res<u128> { Ok(u128::from_le_bytes(d.get(i..i + 16).ok_or(ProgramError::Custom(UNREADABLE_POOL))?.try_into().unwrap())) };
    need(d.get(..8) == Some(&[241, 154, 109, 4, 17, 177, 109, 188]) && at(424)? == MIN_SQRT_PRICE && at(440)? == MAX_SQRT_PRICE, UNREADABLE_POOL)?;
    let root = at(456)?;
    need((MIN_SQRT_PRICE..=MAX_SQRT_PRICE).contains(&root), UNREADABLE_POOL)?;
    Ok(root)
}
/// Checks the accounts and reads the coin's own pool.
fn read_pool(id: &Pubkey, l: &AccountInfo, check: &AccountInfo, pool: &AccountInfo) -> Res<u128> {
    ours(id, l)?;
    check_of(id, l, check)?;
    need(l.try_borrow_data()?[65..97] == pool.key.to_bytes(), WRONG_ACCOUNT)?;
    root_price(pool)
}

/// Records the price. Anyone may call this at any time. Accounts: launch, check, pool.
fn record(id: &Pubkey, a: &[AccountInfo]) -> ProgramResult {
    let [l, check, pool, ..] = a else { return Err(ProgramError::NotEnoughAccountKeys) };
    let root = read_pool(id, l, check, pool)?;
    Check::load(&mut check.try_borrow_mut_data()?).map_err(logic)?.record(now()?, root).map_err(logic)
}

/// Records the price (if it can be read), collects the pool's fees and books them at the right mark. Anyone may call this,
/// about once an hour. An earlier try fails as a whole, so its reading is lost too: use `record` in between.
/// Accounts: payer, launch, check, day, system, Meteora, then Meteora's `claim_position_fee` accounts.
fn collect(id: &Pubkey, a: &[AccountInfo]) -> ProgramResult {
    let [payer, l, check, day, _, meteora, claim @ ..] = a else { return Err(ProgramError::NotEnoughAccountKeys) };
    let claim = claim.get(..15).ok_or(ProgramError::NotEnoughAccountKeys)?;
    need(*meteora.key == damm::ID, WRONG_ACCOUNT)?;
    let price = read_pool(id, l, check, &claim[1]);
    {
        let mut c = check.try_borrow_mut_data()?;
        let mut c = Check::load(&mut c).map_err(logic)?;
        match price {
            Ok(root) => c.record(now()?, root).map_err(logic)?,
            // Meteora changed its layout. The fees are still collected, at the last known mark, so they can't get
            // stuck in the pool. Without readings the days are bad, so they end up with holders.
            Err(ProgramError::Custom(UNREADABLE_POOL)) => c.close_days(now()?).map_err(logic)?,
            Err(e) => return Err(e),
        }
    }
    // Only the position made at launch. A stranger could give the vault another, empty one, and collecting from
    // that would lower the mark without collecting the real fees.
    need(l.try_borrow_data()?[97..129] == claim[2].key.to_bytes(), WRONG_ACCOUNT)?;
    let ((vk, vb), mk) = (derive(id, b"vault", l.key), derive(id, b"mint", l.key).0);
    need(*claim[3].key == ata_of(&vk, &mk) && *claim[4].key == ata_of(&vk, &wsol::ID), WRONG_ACCOUNT)?;
    let before = get(&claim[4], 64)?;
    let metas = claim.iter().map(|x| AccountMeta { pubkey: *x.key, is_signer: *x.key == vk, is_writable: x.is_writable }).collect();
    call(damm::ID, metas, vec![180, 38, 154, 17, 133, 33, 162, 211], a, &[&[b"vault", l.key.as_ref(), &[vb]]])?;
    // Only what this claim brought in. SOL sent to the account by strangers is ignored.
    let received = get(&claim[4], 64)?.checked_sub(before).ok_or(ProgramError::ArithmeticOverflow)?;

    let mut c = check.try_borrow_mut_data()?;
    let mut c = Check::load(&mut c).map_err(logic)?;
    if received == 0 { return c.collect(now()?, 0, None).map_err(logic); }
    let n = c.today().to_le_bytes();
    let (key, bump) = Pubkey::find_program_address(&[b"day", l.key.as_ref(), &n], id);
    need(*day.key == key, WRONG_DAY)?;
    if day.owner != id {
        if !payer.is_signer { return Err(ProgramError::MissingRequiredSignature); }
        create(payer.key, &[], day, &[b"day", l.key.as_ref(), &n, &[bump]], Day::SIZE, *id, &[payer.clone(), day.clone()])?;
        Day::create(&mut day.try_borrow_mut_data()?, c.today(), &payer.key.to_bytes()).map_err(logic)?;
    }
    c.collect(now()?, received, Some(&mut Day::load(&mut day.try_borrow_mut_data()?).map_err(logic)?)).map_err(logic)
}

/// Decides one day of fees as far as possible. Moves no money, it only changes who is owed what. Anyone may call this.
/// Works without Meteora. Accounts: launch, check, day, whoever paid for the day's storage.
fn settle(id: &Pubkey, a: &[AccountInfo]) -> ProgramResult {
    let [l, check, day, payer, ..] = a else { return Err(ProgramError::NotEnoughAccountKeys) };
    ours(id, l)?;
    check_of(id, l, check)?;
    need(day.owner == id, WRONG_ACCOUNT)?;
    let finished = {
        let (mut c, mut d) = (check.try_borrow_mut_data()?, day.try_borrow_mut_data()?);
        let (mut c, mut d) = (Check::load(&mut c).map_err(logic)?, Day::load(&mut d).map_err(logic)?);
        let key = Pubkey::find_program_address(&[b"day", l.key.as_ref(), &d.day().to_le_bytes()], id).0;
        need(*day.key == key && d.payer() == payer.key.to_bytes(), WRONG_ACCOUNT)?;
        c.close_days(now()?).map_err(logic)?;
        c.settle(&mut d).map_err(logic)?
    };
    // Nothing left in it, and a finished day can't get new fees, so it can never be needed again.
    if finished { close(day, payer)?; }
    Ok(())
}

/// Pays the team (0) or the platform (1) what it is owed. Anyone may call this, the destination is fixed.
/// Accounts: caller, launch, check, vault, vault SOL, destination, destination owner, SOL mint, token, system,
/// associated token program.
fn pay_out(id: &Pubkey, a: &[AccountInfo], d: &[u8]) -> ProgramResult {
    let [caller, l, check, vault, sol, to, to_owner, ..] = a else { return Err(ProgramError::NotEnoughAccountKeys) };
    ours(id, l)?;
    check_of(id, l, check)?;
    let (vk, vb) = derive(id, b"vault", l.key);
    let (owner, amount) = {
        let mut c = check.try_borrow_mut_data()?;
        let mut c = Check::load(&mut c).map_err(logic)?;
        match d {
            [0] => (Pubkey::new_from_array(l.try_borrow_data()?[1..33].try_into().unwrap()), c.take_team()),
            [1] => (PLATFORM, c.take_platform()),
            _ => return Err(ProgramError::InvalidInstructionData),
        }
    };
    need(*vault.key == vk && *sol.key == ata_of(&vk, &wsol::ID) && *to_owner.key == owner && *to.key == ata_of(&owner, &wsol::ID), WRONG_ACCOUNT)?;
    create_ata(caller.key, to.key, &owner, &wsol::ID, a)?;
    move_tokens(sol.key, to.key, &vk, amount, a, &[&[b"vault", l.key.as_ref(), &[vb]]])
}

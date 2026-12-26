//! The Stay Put holder vault as plain logic. No Solana code, no dependencies, no unsafe code.
//!
//! It works on two byte buffers, so the same code runs on-chain and in tests:
//! - [`Vault`]: one per coin. How many coins are in, how many count, and the running totals.
//! - [`Seat`]: one per opening buyer and one per later deposit.
//!
//! The rules are in `docs/holder-vault.md`. Each function here is one move of the proven model in
//! `proofs/Launchpad/HolderVault.lean`. Moves that aren't allowed return an error and change nothing.
//!
//! Taking coins out and claiming don't read the clock and can't fail on arithmetic, so nothing else that goes wrong can lock
//! coins in.
#![no_std]
#![forbid(unsafe_code)]

/// Coins put in after trading opened start earning after this many seconds.
pub const WAIT: u64 = 21 * 86_400;
/// Fees are only shared while at least this many coins count: 1% of the supply.
pub const LEAST_COINS: u64 = 10_000_000_000_000;
/// And only over at least this many coin-seconds: a day of that.
pub const LEAST_WEIGHT: u128 = LEAST_COINS as u128 * 86_400;
/// The most coins a vault takes. The supply is 10^15, which is less.
pub const MOST_COINS: u64 = 1 << 50;
/// Time stops here, 136 years after trading opens, so nothing can overflow.
const LAST_SECOND: u64 = u32::MAX as u64;

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum Error { BadAccount, NotOwner, NotEnough, StillWaiting, AlreadyCounting, NotEnoughHolders, Overflow }
type Res<T> = Result<T, Error>;

fn get(b: &[u8], at: usize) -> u64 { let mut x = [0; 8]; x.copy_from_slice(&b[at..at + 8]); u64::from_le_bytes(x) }
fn set(b: &mut [u8], at: usize, v: u64) { b[at..at + 8].copy_from_slice(&v.to_le_bytes()) }
fn wide(b: &[u8], at: usize) -> u128 { let mut x = [0; 16]; x.copy_from_slice(&b[at..at + 16]); u128::from_le_bytes(x) }
fn set_wide(b: &mut [u8], at: usize, v: u128) { b[at..at + 16].copy_from_slice(&v.to_le_bytes()) }

/// `p * 2^80 / weight`, rounded down. `weight` is below 2^96 and at least `LEAST_WEIGHT`.
fn per_weight(p: u64, weight: u128) -> u128 {
    let top = (p as u128) << 64;
    ((top / weight) << 16) + ((top % weight) << 16) / weight
}

/// `coins * x / 2^80`, rounded down.
fn part(coins: u64, x: u128) -> u128 {
    let low = coins as u128 * (x as u64) as u128;
    (coins as u128 * (x >> 64) + (low >> 64)) >> 16
}

// Where things are in the vault's bytes.
const OPENS: usize = 8;
const NOW: usize = 16; // seconds since trading opened, as of the last move that read the clock
const COINS: usize = 24;
const COUNTED: usize = 32;
const UNSEATED: usize = 40; // opening coins whose buyers don't have a seat yet
const WAITING: usize = 48;
const SOL: usize = 56;
const ARRIVED: usize = 64;
const PAID: usize = 72;
const START: usize = 80; // 16 bytes
const INDEX0: usize = 96; // 16 bytes
const INDEX1: usize = 112; // 16 bytes
const VAULT_TAG: u8 = 0xE1;
const SEAT_TAG: u8 = 0xF1;

pub struct Vault<'a>(&'a mut [u8]);

impl<'a> Vault<'a> {
    pub const SIZE: usize = 128;

    /// Makes the vault with every opening buyer's coins already in it and counting from `opens`, before anyone has a
    /// seat. That way it makes no difference when each buyer's seat is made.
    pub fn create(b: &'a mut [u8], opens: u64, opening_coins: u64) -> Res<Self> {
        if b.len() != Self::SIZE || b.iter().any(|x| *x != 0) { return Err(Error::BadAccount); }
        if opening_coins > MOST_COINS { return Err(Error::Overflow); }
        b[0] = VAULT_TAG;
        set(b, OPENS, opens);
        for at in [COINS, COUNTED, UNSEATED] { set(b, at, opening_coins); }
        Ok(Self(b))
    }
    pub fn load(b: &'a mut [u8]) -> Res<Self> {
        if b.len() != Self::SIZE || b[0] != VAULT_TAG { return Err(Error::BadAccount); }
        Ok(Self(b))
    }

    pub fn now(&self) -> u64 { get(self.0, NOW) }
    /// Coins in the vault, waiting ones included.
    pub fn coins(&self) -> u64 { get(self.0, COINS) }
    pub fn counted(&self) -> u64 { get(self.0, COUNTED) }
    pub fn unseated(&self) -> u64 { get(self.0, UNSEATED) }
    /// SOL for holders that isn't shared yet.
    pub fn waiting(&self) -> u64 { get(self.0, WAITING) }
    /// SOL shared and not claimed yet.
    pub fn sol(&self) -> u64 { get(self.0, SOL) }
    pub fn arrived(&self) -> u64 { get(self.0, ARRIVED) }
    pub fn paid(&self) -> u64 { get(self.0, PAID) }
    pub fn start(&self) -> u128 { wide(self.0, START) }
    pub fn index0(&self) -> u128 { wide(self.0, INDEX0) }
    pub fn index1(&self) -> u128 { wide(self.0, INDEX1) }

    /// Seconds since trading opened. Never goes back.
    fn time(&self, clock: u64) -> u64 { clock.saturating_sub(get(self.0, OPENS)).min(LAST_SECOND).max(self.now()) }

    /// Gives an opening buyer their seat. The caller makes sure each buyer gets one, once, with the coins they bought.
    pub fn seat_opening_buyer(&mut self, b: &mut [u8], owner: &[u8; 32], coins: u64) -> Res<()> {
        let left = self.unseated().checked_sub(coins).ok_or(Error::NotEnough)?;
        let seat = Seat::blank(b, owner, coins)?;
        seat.0[COUNTS] = 1;
        set(self.0, UNSEATED, left);
        Ok(())
    }

    /// Puts coins in, in a new seat that starts earning after [`WAIT`].
    pub fn put_in(&mut self, b: &mut [u8], owner: &[u8; 32], coins: u64, clock: u64) -> Res<()> {
        let all = self.coins().checked_add(coins).filter(|x| *x <= MOST_COINS).ok_or(Error::Overflow)?;
        let now = self.time(clock);
        let mut seat = Seat::blank(b, owner, coins)?;
        set(seat.0, SINCE, now);
        self.mark_seen(&mut seat);
        set(self.0, NOW, now);
        set(self.0, COINS, all);
        Ok(())
    }

    /// Starts a seat counting once it has waited. Its full time counts. Anyone may do this.
    pub fn activate(&mut self, seat: &mut Seat, clock: u64) -> Res<()> {
        let now = self.time(clock);
        if seat.counts() { return Err(Error::AlreadyCounting); }
        if now - seat.since() < WAIT { return Err(Error::StillWaiting); }
        let counted = self.counted().checked_add(seat.coins()).ok_or(Error::Overflow)?;
        let start = self.start().checked_add(seat.coins() as u128 * seat.since() as u128).ok_or(Error::Overflow)?;
        seat.0[COUNTS] = 1;
        self.mark_seen(seat);
        set(self.0, NOW, now);
        set(self.0, COUNTED, counted);
        set_wide(self.0, START, start);
        Ok(())
    }

    /// Takes coins out for `who`, who must be the seat's owner. What the seat earned stays claimable.
    pub fn take_out(&mut self, seat: &mut Seat, who: &[u8; 32], coins: u64) -> Res<()> {
        if seat.owner() != *who { return Err(Error::NotOwner); }
        let left = seat.coins().checked_sub(coins).ok_or(Error::NotEnough)?;
        self.settle_up(seat);
        // These can't go below zero (`coins_all_there` in the proofs). If they ever did, the owner still gets out.
        let coins_in = self.coins().saturating_sub(coins);
        set(self.0, COINS, coins_in);
        if seat.counts() {
            let counted = self.counted().saturating_sub(coins);
            let start = self.start().saturating_sub(coins as u128 * seat.since() as u128);
            set(self.0, COUNTED, counted);
            set_wide(self.0, START, start);
        }
        set(seat.0, SEAT_COINS, left);
        Ok(())
    }

    /// SOL for holders came in. It waits until someone calls [`Self::share_out`].
    pub fn fees_arrive(&mut self, lamports: u64) -> Res<()> {
        let arrived = self.arrived().checked_add(lamports).ok_or(Error::Overflow)?;
        let waiting = self.waiting().checked_add(lamports).ok_or(Error::Overflow)?;
        set(self.0, ARRIVED, arrived);
        set(self.0, WAITING, waiting);
        Ok(())
    }

    /// Shares out all the SOL that is waiting. Anyone may do this.
    pub fn share_out(&mut self, clock: u64) -> Res<()> {
        let now = self.time(clock);
        let weight = (self.counted() as u128 * now as u128).checked_sub(self.start()).ok_or(Error::Overflow)?;
        if self.counted() < LEAST_COINS || weight < LEAST_WEIGHT { return Err(Error::NotEnoughHolders); }
        let each = per_weight(self.waiting(), weight);
        let index0 = self.index0().checked_add(each).ok_or(Error::Overflow)?;
        let index1 = each.checked_mul(now as u128).and_then(|x| x.checked_add(self.index1())).ok_or(Error::Overflow)?;
        let sol = self.sol().checked_add(self.waiting()).ok_or(Error::Overflow)?;
        set(self.0, NOW, now);
        set_wide(self.0, INDEX0, index0);
        set_wide(self.0, INDEX1, index1);
        set(self.0, SOL, sol);
        set(self.0, WAITING, 0);
        Ok(())
    }

    /// Clears what a seat is owed and returns it. The caller pays it to the seat's owner and nobody else.
    pub fn claim(&mut self, seat: &mut Seat) -> Res<u64> {
        let owed = seat.owed().saturating_add(self.earned(seat));
        // Always covered (`claims_are_always_covered` in the proofs).
        let sol = self.sol().checked_sub(owed).ok_or(Error::Overflow)?;
        let paid = self.paid().checked_add(owed).ok_or(Error::Overflow)?;
        self.mark_seen(seat);
        set(seat.0, OWED, 0);
        set(self.0, SOL, sol);
        set(self.0, PAID, paid);
        Ok(owed)
    }

    /// What a seat has earned since it was last worked out.
    fn earned(&self, seat: &Seat) -> u64 {
        if !seat.counts() { return 0; }
        let shared = self.index0().saturating_sub(wide(seat.0, SEEN0));
        let each = self.index1().saturating_sub(wide(seat.0, SEEN1)).saturating_sub(shared.saturating_mul(seat.since() as u128));
        part(seat.coins(), each).min(u64::MAX as u128) as u64
    }
    fn mark_seen(&self, seat: &mut Seat) { set_wide(seat.0, SEEN0, self.index0()); set_wide(seat.0, SEEN1, self.index1()); }
    fn settle_up(&self, seat: &mut Seat) {
        let owed = seat.owed().saturating_add(self.earned(seat));
        set(seat.0, OWED, owed);
        self.mark_seen(seat);
    }
    /// What a seat could claim now.
    pub fn claimable(&self, seat: &Seat) -> u64 { seat.owed().saturating_add(self.earned(seat)) }
}

// Where things are in a seat's bytes.
const COUNTS: usize = 1; // 1 byte, 1 once the seat earns
const OWNER: usize = 8; // 32 bytes
const SEAT_COINS: usize = 40;
const SINCE: usize = 48;
const OWED: usize = 56;
const SEEN0: usize = 64; // 16 bytes
const SEEN1: usize = 80; // 16 bytes

pub struct Seat<'a>(&'a mut [u8]);

impl<'a> Seat<'a> {
    pub const SIZE: usize = 96;

    fn blank(b: &'a mut [u8], owner: &[u8; 32], coins: u64) -> Res<Self> {
        if b.len() != Self::SIZE || b.iter().any(|x| *x != 0) { return Err(Error::BadAccount); }
        if coins == 0 { return Err(Error::NotEnough); }
        b[0] = SEAT_TAG;
        b[OWNER..OWNER + 32].copy_from_slice(owner);
        set(b, SEAT_COINS, coins);
        Ok(Self(b))
    }
    pub fn load(b: &'a mut [u8]) -> Res<Self> {
        if b.len() != Self::SIZE || b[0] != SEAT_TAG || b[COUNTS] > 1 { return Err(Error::BadAccount); }
        Ok(Self(b))
    }
    pub fn owner(&self) -> [u8; 32] { let mut o = [0; 32]; o.copy_from_slice(&self.0[OWNER..OWNER + 32]); o }
    pub fn coins(&self) -> u64 { get(self.0, SEAT_COINS) }
    pub fn since(&self) -> u64 { get(self.0, SINCE) }
    pub fn counts(&self) -> bool { self.0[COUNTS] == 1 }
    pub fn owed(&self) -> u64 { get(self.0, OWED) }
    pub fn seen(&self) -> (u128, u128) { (wide(self.0, SEEN0), wide(self.0, SEEN1)) }
    /// Nothing left in it, so its account can be closed.
    pub fn is_empty(&self) -> bool { self.coins() == 0 && self.owed() == 0 }
}

#[cfg(test)]
mod tests;

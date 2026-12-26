extern crate std;
use super::*;
use std::{vec, vec::Vec};

const DAY: u64 = 86_400;
const OPEN: u64 = 1_800_000_000;
const SOL_: u64 = 1_000_000_000;
const ONE: u64 = 1_000_000_000_000; // 0.1% of the supply
fn who(n: u8) -> [u8; 32] { [n; 32] }

/// A vault and its seats. `person` n owns the n-th opening seat.
struct World { vault: Vec<u8>, seats: Vec<Vec<u8>> }
impl World {
    fn new(opening: &[u64]) -> Self {
        let mut vault = vec![0; Vault::SIZE];
        let mut v = Vault::create(&mut vault, OPEN, opening.iter().sum()).unwrap();
        let seats = opening.iter().enumerate().map(|(i, c)| {
            let mut b = vec![0; Seat::SIZE]; v.seat_opening_buyer(&mut b, &who(i as u8), *c).unwrap(); b
        }).collect();
        World { vault, seats }
    }
    fn v(&mut self) -> Vault<'_> { Vault::load(&mut self.vault).unwrap() }
    fn put(&mut self, n: u8, coins: u64, day: u64) -> usize {
        let mut b = vec![0; Seat::SIZE];
        self.v().put_in(&mut b, &who(n), coins, OPEN + day * DAY).unwrap();
        self.seats.push(b); self.seats.len() - 1
    }
    fn with<T>(&mut self, i: usize, f: impl FnOnce(&mut Vault, &mut Seat) -> T) -> T {
        f(&mut Vault::load(&mut self.vault).unwrap(), &mut Seat::load(&mut self.seats[i]).unwrap())
    }
    fn activate(&mut self, i: usize, day: u64) -> Res<()> { self.with(i, |v, s| v.activate(s, OPEN + day * DAY)) }
    fn take(&mut self, n: u8, i: usize, coins: u64) -> Res<()> { self.with(i, |v, s| v.take_out(s, &who(n), coins)) }
    fn claim(&mut self, i: usize) -> u64 { self.with(i, |v, s| v.claim(s)).unwrap() }
    fn share(&mut self, lamports: u64, day: u64) -> Res<()> { self.v().fees_arrive(lamports)?; self.v().share_out(OPEN + day * DAY) }
}
/// At most `off` lamports less than `want`, never more.
fn near(got: u64, want: u64, off: u64) { assert!(got <= want && want - got <= off, "got {got}, want {want}"); }

#[test]
fn shares_by_coins_and_time() {
    let mut w = World::new(&[10 * ONE, 10 * ONE]);
    let late = w.put(5, 10 * ONE, 30);
    w.activate(late, 51).unwrap();
    w.share(25 * SOL_, 60).unwrap(); // 60, 60 and 30 days
    near(w.claim(0), 10 * SOL_, 1); near(w.claim(1), 10 * SOL_, 1); near(w.claim(late), 5 * SOL_, 1);
}

#[test]
fn newcomers_wait_21_days_then_all_their_time_counts() {
    let mut w = World::new(&[10 * ONE]);
    w.share(SOL_, 9).unwrap();
    let late = w.put(5, 90 * ONE, 10);
    assert!(w.with(late, |_, s| s.seen().0 > 0), "older fees are marked as seen");
    assert_eq!(w.with(late, |v, s| v.activate(s, OPEN + 31 * DAY - 1)), Err(Error::StillWaiting));
    w.share(SOL_, 30).unwrap();
    near(w.claim(0), 2 * SOL_, 2);
    w.activate(late, 31).unwrap();
    assert_eq!(w.activate(late, 40), Err(Error::AlreadyCounting));
    assert_eq!(w.claim(late), 0, "starting doesn't give older fees");
    w.share(1900 * SOL_, 40).unwrap(); // 10 x 40 against 90 x 30
    near(w.claim(late), 1900 * SOL_ * 27 / 31, 1); near(w.claim(0), 1900 * SOL_ * 4 / 31, 1);
}

#[test]
fn only_the_owner_takes_coins_out() {
    let mut w = World::new(&[10 * ONE, 10 * ONE]);
    let before = (w.vault.clone(), w.seats.clone());
    assert_eq!(w.take(1, 0, 1), Err(Error::NotOwner));
    assert_eq!(w.take(0, 0, 10 * ONE + 1), Err(Error::NotEnough));
    assert!(before == (w.vault.clone(), w.seats.clone()), "a refused move changes nothing");
    w.take(0, 0, 10 * ONE).unwrap(); w.take(1, 1, 4 * ONE).unwrap();
    assert_eq!((w.v().coins(), w.v().counted()), (6 * ONE, 6 * ONE));
}

#[test]
fn waiting_coins_can_leave_too() {
    let mut w = World::new(&[10 * ONE]);
    let late = w.put(5, 7 * ONE, 3);
    assert_eq!((w.v().coins(), w.v().counted()), (17 * ONE, 10 * ONE));
    w.take(5, late, 7 * ONE).unwrap();
    assert_eq!((w.v().coins(), w.v().counted()), (10 * ONE, 10 * ONE));
    assert_eq!(w.with(late, |v, s| (v.claim(s).unwrap(), s.is_empty())), (0, true));
}

#[test]
fn leaving_keeps_what_was_earned_and_the_age_of_the_rest() {
    let mut w = World::new(&[20 * ONE, 20 * ONE]);
    w.share(8 * SOL_, 10).unwrap();
    w.take(0, 0, 10 * ONE).unwrap();
    w.share(3 * SOL_, 20).unwrap(); // 10 against 20, same age
    w.take(0, 0, 0).unwrap(); // works out the second payout on top of the first
    near(w.claim(0), 5 * SOL_, 2); near(w.claim(1), 6 * SOL_, 2);
    w.take(0, 0, 10 * ONE).unwrap();
    assert!(w.with(0, |_, s| s.is_empty()));
}

#[test]
fn claiming_twice_pays_once() {
    let mut w = World::new(&[10 * ONE]);
    w.share(SOL_, 5).unwrap();
    near(w.claim(0), SOL_, 1); assert_eq!(w.claim(0), 0);
    let v = w.v(); assert_eq!(v.arrived(), v.waiting() + v.sol() + v.paid());
}

#[test]
fn it_makes_no_difference_when_a_buyer_gets_their_seat() {
    let mut vault = vec![0; Vault::SIZE];
    let mut v = Vault::create(&mut vault, OPEN, 20 * ONE).unwrap();
    let (mut a, mut b) = (vec![0; Seat::SIZE], vec![0; Seat::SIZE]);
    v.seat_opening_buyer(&mut a, &who(0), 10 * ONE).unwrap();
    v.fees_arrive(10 * SOL_).unwrap(); v.share_out(OPEN + 9 * DAY).unwrap();
    v.seat_opening_buyer(&mut b, &who(1), 10 * ONE).unwrap();
    let (mut a, mut b) = (Seat::load(&mut a).unwrap(), Seat::load(&mut b).unwrap());
    near(v.claim(&mut a).unwrap(), 5 * SOL_, 1); near(v.claim(&mut b).unwrap(), 5 * SOL_, 1);
    assert_eq!(v.seat_opening_buyer(&mut vec![0; Seat::SIZE], &who(2), 1), Err(Error::NotEnough), "no seats beyond the opening");
}

#[test]
fn an_almost_empty_vault_waits() {
    let mut w = World::new(&[LEAST_COINS - 1]);
    assert_eq!(w.share(SOL_, 4000), Err(Error::NotEnoughHolders)); // time can't replace coins
    let late = w.put(5, 1, 4000); w.activate(late, 4021).unwrap();
    assert_eq!(w.v().waiting(), SOL_);
    w.v().share_out(OPEN + 4021 * DAY).unwrap();
    assert_eq!((w.v().waiting(), w.v().sol()), (0, SOL_));
    let mut w = World::new(&[LEAST_COINS]);
    w.v().fees_arrive(SOL_).unwrap();
    assert_eq!(w.v().share_out(OPEN + DAY - 1), Err(Error::NotEnoughHolders));
    w.v().share_out(OPEN + DAY).unwrap();
}

#[test]
fn clock_going_back_or_very_far_ahead_is_harmless() {
    let mut w = World::new(&[10 * ONE]);
    w.share(SOL_, 50).unwrap();
    let late = w.put(5, ONE, 20);
    assert_eq!(w.with(late, |_, s| s.since()), 50 * DAY);
    w.v().share_out(OPEN - 5).unwrap();
    assert_eq!(w.v().now(), 50 * DAY);
    w.v().fees_arrive(SOL_).unwrap(); w.v().share_out(u64::MAX).unwrap();
    w.with(late, |v, s| v.activate(s, u64::MAX)).unwrap();
    w.take(5, late, ONE).unwrap(); w.take(0, 0, 10 * ONE).unwrap(); near(w.claim(0), 2 * SOL_, 2);
}

/// The biggest numbers `numbers_fit` allows: the whole vault full, all the SOL a token account can hold, 136 years.
#[test]
fn the_biggest_numbers_work() {
    let mut w = World::new(&[LEAST_COINS]);
    w.share(u64::MAX / 2, 1).unwrap(); // the most per coin-second there can be
    let late = w.put(5, MOST_COINS - LEAST_COINS, 1);
    w.with(late, |v, s| v.activate(s, u64::MAX)).unwrap();
    w.v().fees_arrive(u64::MAX / 2 + 1).unwrap(); w.v().share_out(u64::MAX).unwrap();
    assert_eq!(w.v().fees_arrive(1), Err(Error::Overflow));
    w.take(5, late, MOST_COINS - LEAST_COINS).unwrap(); w.take(0, 0, LEAST_COINS).unwrap();
    let paid = w.claim(0) as u128 + w.claim(late) as u128;
    near((u64::MAX as u128 - paid) as u64, 4, 4);
    assert_eq!((w.v().coins(), w.v().counted(), w.v().start()), (0, 0, 0));
}

#[test]
fn too_many_coins_are_refused() {
    let mut w = World::new(&[MOST_COINS]);
    assert_eq!(w.v().put_in(&mut vec![0; Seat::SIZE], &who(1), 1, OPEN), Err(Error::Overflow));
    assert!(Vault::create(&mut vec![0; Vault::SIZE], OPEN, MOST_COINS + 1).is_err());
}

#[test]
fn wrong_or_used_accounts_are_refused() {
    let mut w = World::new(&[ONE]);
    let (mut vault, mut seat) = (w.vault.clone(), w.seats[0].clone());
    assert!(Vault::create(&mut vault, OPEN, 1).is_err() && Vault::load(&mut vault[1..]).is_err());
    assert!(w.v().put_in(&mut seat, &who(1), 1, OPEN).is_err());
    assert!(Seat::load(&mut vault).is_err() && Seat::load(&mut vec![0; Seat::SIZE]).is_err() && Vault::load(&mut vec![0; Vault::SIZE]).is_err());
    assert_eq!(w.v().put_in(&mut vec![0; Seat::SIZE], &who(1), 0, OPEN), Err(Error::NotEnough));
}

/// Division and multiplication in pieces, against doing it one bit at a time.
#[test]
fn wide_arithmetic_is_exact() {
    let slow_div = |p: u64, w: u128| { let (mut q, mut r) = (p as u128 / w, p as u128 % w); for _ in 0..80 { r <<= 1; q <<= 1; if r >= w { r -= w; q += 1; } } q };
    let slow_part = |c: u64, x: u128| { let (mut hi, mut lo) = (0u128, 0u128); // hi * 2^80 + lo
        for bit in (0..64).rev() { hi = (hi << 1) + (lo >> 79); lo = (lo << 1) & ((1 << 80) - 1);
            if c >> bit & 1 == 1 { lo += x & ((1 << 80) - 1); hi += (x >> 80) + (lo >> 80); lo &= (1 << 80) - 1; } } hi };
    let mut s = 7u64; let mut next = || { s ^= s << 13; s ^= s >> 7; s ^= s << 17; s };
    for i in 0..200_000u32 {
        let (p, c) = (next() >> (i % 64), next() >> (i % 61));
        let w = LEAST_WEIGHT + ((next() as u128) << 18 >> (i % 70)); let x = ((next() as u128) << 64 | next() as u128) >> (i % 127);
        assert_eq!(per_weight(p, w), slow_div(p, w)); assert_eq!(part(c, x), slow_part(c, x));
    }
    assert_eq!(per_weight(u64::MAX, LEAST_WEIGHT), slow_div(u64::MAX, LEAST_WEIGHT)); assert_eq!(part(u64::MAX, u128::MAX), slow_part(u64::MAX, u128::MAX));
}

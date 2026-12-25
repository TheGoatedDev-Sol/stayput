extern crate std;
use super::*;
use std::{vec, vec::Vec};

const OPEN: u64 = 1_800_000_000;
const ROOT: u128 = 5_000_000_000_000_000_000;
/// The root for a price `num/den` of the opening price.
fn at(num: u128, den: u128) -> u128 {
    let target = ROOT / 1_000_000 * (ROOT / 1_000_000) * num / den;
    let mut r = 0u128;
    for bit in (0..64).rev() { let t = r | 1 << bit; if t * t <= target { r = t } }
    r * 1_000_000
}
struct Coin { check: Vec<u8>, days: Vec<Vec<u8>>, now: u64 }
impl Coin {
    fn new() -> Self {
        let mut check = vec![0; Check::SIZE];
        Check::create(&mut check, OPEN, ROOT).unwrap();
        Coin { check, days: vec![], now: OPEN }
    }
    fn c(&mut self) -> Check<'_> { Check::load(&mut self.check).unwrap() }
    fn read(&mut self, root: u128) { let n = self.now; self.c().record(n, root).unwrap(); }
    fn collect(&mut self, amount: u64) { self.try_collect(amount).unwrap() }
    fn try_collect(&mut self, amount: u64) -> Res<()> {
        let now = self.now; let today = self.c().today();
        while self.days.len() as u64 <= today { let mut d = vec![0; Day::SIZE]; Day::create(&mut d, self.days.len() as u64, &[7; 32]).unwrap(); self.days.push(d); }
        Check::load(&mut self.check).unwrap().collect(now, amount, Some(&mut Day::load(&mut self.days[today as usize]).unwrap()))
    }
    /// `hours` at one price, read every 60 seconds, so two readings a slot.
    fn hold(&mut self, hours: u64, root: u128) { for _ in 0..hours * 60 { self.now += 60; self.read(root); } }
    fn settle(&mut self, day: usize) -> Res<bool> { Check::load(&mut self.check).unwrap().settle(&mut Day::load(&mut self.days[day]).unwrap()) }
    fn money(&mut self) -> (u64, u64, u64, u64) { let c = self.c(); (c.pending(), c.owed_team(), c.owed_holders(), c.owed_platform()) }
}

#[test]
fn bands_are_eight_per_doubling() {
    let b = |r| band_of_root(r).unwrap() as i32;
    assert_eq!(b(ROOT * 2) - b(ROOT), 16);
    assert!((7..=8).contains(&(b(ROOT) - b(at(1, 2)))));
    for k in 32..96 { assert_eq!(b(1 << k), k * 16); assert_eq!(b((1 << k) - 1), k * 16 - 1); }
    assert_eq!(band_of_root(0), Err(Error::BadPrice));
    assert_eq!(b(u128::MAX), 127 * 16 + 15);
}
#[test]
fn healthy_coin_pays_the_team() {
    let mut c = Coin::new(); c.hold(1, ROOT); c.collect(6_001);
    assert_eq!(c.money(), (5_001, 0, 0, 1_000));
    assert_eq!(c.settle(0), Err(Error::DayNotOver));
    c.hold(24, ROOT); assert_eq!(c.settle(0), Ok(false)); assert_eq!(c.money().1, 0);   // day 1 isn't over yet
    c.hold(24, ROOT); assert_eq!(c.settle(0), Ok(false)); assert_eq!(c.money(), (2_501, 2_500, 0, 1_000));
    assert_eq!(c.settle(0), Ok(false)); assert_eq!(c.money().1, 2_500);                  // settling twice pays once
    c.hold(24 * 6, ROOT); assert_eq!(c.settle(0), Ok(true)); assert_eq!(c.money(), (0, 5_001, 0, 1_000));
}
#[test]
fn crashed_coin_pays_holders_on_the_fifth_check() {
    let mut c = Coin::new(); c.hold(1, ROOT); c.collect(6_000);
    c.hold(24 * 5, at(4, 10)); assert_eq!(c.settle(0), Ok(false)); assert_eq!(c.money(), (5_000, 0, 0, 1_000));
    c.hold(24, at(4, 10)); assert_eq!(c.settle(0), Ok(false)); assert_eq!(c.money(), (2_500, 0, 2_500, 1_000));
    c.hold(24 * 6, at(4, 10)); assert_eq!(c.settle(0), Ok(true)); assert_eq!(c.money(), (0, 0, 5_000, 1_000));
}
#[test]
fn recovery_needs_three_good_days() {
    let mut c = Coin::new(); c.hold(1, ROOT); c.collect(6_000); c.hold(23, ROOT);
    c.hold(24, at(4, 10)); c.hold(48, ROOT); c.settle(0).unwrap(); assert_eq!(c.money().1, 0);
    c.hold(24, ROOT); c.settle(0).unwrap(); assert_eq!(c.money().1, 2_500);
}
#[test]
fn exactly_360_slots_are_enough() {
    // Exact numbers on purpose, so changing a constant fails here.
    for (low, good) in [(360, true), (361, false)] {
        let mut c = Coin::new();
        for slot in 0..720 { c.now = OPEN + slot * 120 + 7; c.read(if slot < low { at(3, 10) } else { ROOT }); }
        c.now = OPEN + 86_400; c.read(ROOT);
        assert_eq!(good_day(c.c().past(0), 24), good);
    }
}
#[test]
fn one_honest_reading_per_slot_beats_any_spikes() {
    // The cheater records a spike right after every honest reading and right before the next one.
    let mut c = Coin::new();
    for slot in 0..1440 {
        let t = OPEN + slot * 120; c.now = t; c.read(ROOT * 9); c.now = t + 60; c.read(at(3, 10)); c.read(ROOT * 9); c.now = t + 119; c.read(ROOT * 9);
    }
    c.now += 1; c.read(at(3, 10));
    assert!(!good_day(c.c().past(0), 24) && !good_day(c.c().past(1), 24));
    assert_eq!(c.c().mark(), 10);                                                                      // the spikes didn't reach the mark either
}
#[test]
fn one_slot_cannot_raise_the_mark() {
    // The only reading in one slot lands exactly while a cheater holds the price up.
    let mut c = Coin::new(); c.hold(1, ROOT); c.now += 120; c.read(ROOT * 9); c.now += 120; c.read(ROOT);
    assert_eq!(c.c().mark(), 24); c.collect(600);
    c.hold(2, ROOT); assert_eq!(c.c().mark(), 24);                                                     // and it doesn't linger
    c.now += 120; c.read(ROOT * 2); c.now += 120; c.read(ROOT * 3); c.now += 120; c.read(ROOT); assert_eq!(c.c().mark(), 40);   // two slots do
}
#[test]
fn one_dip_cannot_lower_the_mark() {
    // Dip, collect, collect again. The second collection has to wait until 30 more slots were recorded.
    let mut c = Coin::new(); c.hold(1, ROOT * 2); c.now += 120; c.read(at(1, 3)); c.now += 120; c.read(ROOT * 2); c.collect(600);
    assert_eq!(c.try_collect(600), Err(Error::TooSoon));
    for slot in 1..30 { c.now += 120; c.read(if slot < 29 { at(1, 3) } else { ROOT * 2 }); assert_eq!(c.try_collect(600), Err(Error::TooSoon), "{slot}"); }
    c.now += 120; c.read(ROOT * 2); assert_eq!(c.c().mark(), 40); c.collect(600);                       // 28 dips weren't enough
    assert_eq!((c.money().0, c.days[0][48 + 40 * 8] as u64 + 256 * c.days[0][49 + 40 * 8] as u64), (1_000, 1_000));
}
#[test]
fn a_fast_start_is_marked_at_its_high_price() {
    let mut c = Coin::new(); c.now += 10; c.read(ROOT * 3); let early = c.now;
    while c.now < OPEN + 3_600 { assert_eq!(c.try_collect(5), Err(Error::TooSoon)); c.now += 10; c.read(if c.now < early + 600 { ROOT * 3 } else { at(1, 2) }); }
    assert_eq!(c.c().mark(), 50); c.collect(600);
}
#[test]
fn silence_never_blocks_collecting_for_good() {
    let mut c = Coin::new(); c.now += 120; c.read(ROOT * 9); c.now += 120; c.read(ROOT); let n = OPEN + 86_400;
    assert_eq!(c.c().collect(n - 1, 0, None), Err(Error::TooSoon)); assert_eq!(c.c().mark(), 24);       // one slot isn't enough to move it
    c.c().collect(n, 0, None).unwrap(); assert_eq!(c.c().collect(n + 86_399, 0, None), Err(Error::TooSoon));
    c.c().collect(n + 86_400, 0, None).unwrap(); assert_eq!(c.c().mark(), 24);
    assert_eq!(c.c().collect(n, 0, None), Err(Error::TooSoon));                                       // an older clock doesn't help
}
#[test]
fn gaps_and_silence_count_as_bad() {
    let mut c = Coin::new(); c.hold(1, ROOT); c.collect(600);
    for _ in 0..300 { c.now += 300; c.read(ROOT); }                          // one reading every 5 minutes is too few
    assert_eq!(c.c().past(0), 0);
    let mut c = Coin::new(); c.hold(1, ROOT); c.collect(600); c.now = OPEN + 6 * DAY + GRACE - 1;
    let n = c.now; c.c().close_days(n).unwrap(); c.settle(0).unwrap(); assert_eq!(c.money().2, 0);
    c.c().close_days(n + 1).unwrap(); c.settle(0).unwrap(); assert_eq!(c.money(), (250, 0, 250, 100));
}
#[test]
fn collecting_needs_the_right_day() {
    let mut c = Coin::new(); c.hold(25, ROOT); let mut old = vec![0; Day::SIZE]; let mut old = Day::create(&mut old, 0, &[0; 32]).unwrap();
    let n = c.now; assert_eq!(c.c().collect(n, 5, Some(&mut old)), Err(Error::BadAccount)); assert_eq!(c.c().collect(n, 5, None), Err(Error::BadAccount));
    assert_eq!(c.c().collect(n, 0, None), Ok(())); assert_eq!(c.money(), (0, 0, 0, 0));
}
#[test]
fn clock_going_backwards_changes_no_finished_slot() {
    let mut c = Coin::new(); c.hold(2, ROOT); let before = c.check.clone();
    let n = c.now; c.c().record(n - 5_000, ROOT).unwrap(); assert_eq!(before, c.check);
    assert_eq!(c.c().record(OPEN - 1, ROOT), Err(Error::NotOpen));
    c.c().close_days(OPEN + 86_400 + 600).unwrap(); c.now = OPEN + 80_000; c.read(ROOT);           // a late reading of a closed day
    assert_eq!((c.c().today(), c.c().past(0)), (1, 0));
}
#[test]
fn very_old_fees_go_to_holders() {
    let mut c = Coin::new(); c.hold(1, ROOT); c.collect(600); c.hold(24 * 14, ROOT);
    let n = OPEN + (HISTORY + 2) * DAY + GRACE; c.now = n; c.c().close_days(n).unwrap(); c.settle(0).unwrap();
    assert_eq!(c.money(), (0, 0, 500, 100));
    let mut c = Coin::new(); c.hold(1, ROOT); c.collect(600); c.hold(24 * 14, ROOT);
    let n = OPEN + (HISTORY + 1) * DAY + GRACE; c.now = n; c.c().close_days(n).unwrap(); c.settle(0).unwrap();
    assert_eq!(c.money(), (0, 500, 0, 100));                                 // one day earlier the history still answers
}
#[test]
fn wrong_buffers_are_refused() {
    let (mut a, mut b) = (vec![0; Check::SIZE], vec![0; Day::SIZE]);
    assert!(Check::load(&mut a).is_err()); assert!(Day::load(&mut b).is_err());
    Check::create(&mut a, OPEN, ROOT).unwrap(); assert!(Check::create(&mut a, OPEN, ROOT).is_err());
    assert!(Check::load(&mut b).is_err()); assert!(Check::load(&mut a[1..]).is_err());
}
#[test]
fn days_can_be_closed_ten_minutes_after_they_end() {
    let mut c = Coin::new();
    c.c().close_days(OPEN + 86_400 + 599).unwrap(); assert_eq!(c.c().today(), 0);
    c.c().close_days(OPEN + 86_400 + 600).unwrap(); assert_eq!(c.c().today(), 1);
}
#[test]
fn reused_history_is_wiped() {
    let mut c = Coin::new(); c.hold(24 * 5, ROOT); assert_eq!(c.c().past(3), 24);
    c.c().close_days(OPEN + 1_030 * 86_400 + 600).unwrap();
    for d in 1_024..1_030 { assert_eq!(c.c().past(d), 0, "day {d}"); }
    let mut c = Coin::new(); c.hold(24 * 5, ROOT);
    c.c().close_days(OPEN + 1_000_000 * 86_400 + 600).unwrap();                // thousands of years, still quick
    for d in 1_000_000 - 1_024..1_000_000 { assert_eq!(c.c().past(d), 0); }
}
#[test]
fn the_last_slot_of_a_silent_day_still_counts() {
    let mut c = Coin::new(); for slot in 360..720 { c.now = OPEN + slot * 120; c.read(ROOT); }
    c.c().close_days(OPEN + 86_400 + 600).unwrap(); assert_eq!(c.c().past(0), 24);
}
#[test]
fn old_timestamps_add_nothing_to_the_next_day() {
    let mut c = Coin::new(); c.c().close_days(OPEN + 86_400 + 600).unwrap();
    for slot in 0..5 { c.now = OPEN + slot * 120; c.read(ROOT); }                                     // all join one slot
    for slot in 721..720 + 359 { c.now = OPEN + slot * 120; c.read(ROOT); }
    c.now = OPEN + 2 * 86_400; c.read(ROOT); assert_eq!(c.c().past(1), 0);                            // 359 slots, one short
}
#[test]
fn collecting_nothing_still_starts_a_new_period() {
    let mut c = Coin::new(); c.hold(1, ROOT * 2); c.now += 120; c.read(ROOT); assert_eq!(c.c().mark(), 40); let n = c.now;
    c.c().collect(n, 0, None).unwrap(); c.hold(2, ROOT); assert_eq!(c.c().mark(), 24);
}
#[test]
fn waiting_many_hours_to_collect_is_fine() {
    let mut c = Coin::new(); c.hold(9, ROOT * 2); assert_eq!(c.c().mark(), 40); c.collect(600);         // 270 slots, more than one byte holds
}
#[test]
fn an_older_clock_cannot_shorten_the_wait() {
    let mut c = Coin::new(); c.hold(2, ROOT); let n = c.now; c.c().collect(n, 0, None).unwrap();
    c.hold(2, ROOT); c.c().collect(n - 5_000, 0, None).unwrap();                                       // enough slots, but the clock went back
    assert_eq!(c.c().collect(n - 5_000 + 86_400, 0, None), Err(Error::TooSoon));
    c.c().collect(n + 86_400, 0, None).unwrap();
}
#[test]
fn marks_lag_a_fast_rise_by_at_most_six_minutes() {
    let mut c = Coin::new(); c.read(ROOT); let mut moved = 0;
    for t in 1..=600 { c.now = OPEN + t; c.read(ROOT * 3); if moved == 0 && c.c().mark() == 50 { moved = t; } }
    assert_eq!(moved, 360);
}

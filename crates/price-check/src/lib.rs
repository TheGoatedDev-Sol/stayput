//! The Stay Put price check as plain logic. No Solana code, no dependencies, no unsafe code.
//!
//! It works on two byte buffers, so the same code runs on-chain and in tests:
//! - [`Check`]: one per coin. The running day, the results of past days, and who is owed what.
//! - [`Day`]: one per day of fees, sorted by the price band they were earned at.
//!
//! The rules are in `docs/price-check.md` and the proofs in `proofs/Launchpad/Recorder.lean`.
#![no_std]
#![forbid(unsafe_code)]

pub const DAY: u64 = 86_400;
/// Time is cut into two-minute slots. A slot counts at the lowest price anyone recorded in it.
pub const SLOT: u64 = 120;
const SLOTS_PER_DAY: u64 = DAY / SLOT;
/// A day is good when at least this many slots, 12 hours of them, were at or above the line.
pub const NEED: u64 = 360;
/// Fees can be collected once this many slots were recorded since the last time, or after a whole day.
pub const COLLECT_AFTER: u8 = 30;
/// How long after a day ends it can be closed without a reading.
pub const GRACE: u64 = 600;
/// Half the price is 8 bands lower.
pub const HALF_PRICE: u16 = 8;
/// How many finished days are remembered.
pub const HISTORY: u64 = 1024;
const BANDS: usize = 256;
/// Where the opening price sits. The pool can't fall below a quarter of it, which is 16 bands lower.
const OPENING: i32 = 24;

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum Error { NotOpen, BadPrice, BadAccount, DayNotOver, Overflow, TooSoon }
type Res<T> = Result<T, Error>;

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum Outcome { Team, Holders }

/// `cutPoints` in `Recorder.lean`, proven exact there: the smallest 128-bit root in each of 16 steps.
const CUTS: [u128; 15] = [
    177673977198940748734846910156470796723,
    185540276208459938995127072211809418385,
    193754846028835562878586879676558002649,
    202333105926173297125496651828617737975,
    211291157835811571604829080310840425938,
    220645816586670650115817656573116837916,
    230414641463747966403128794248390520517,
    240615969168004511545033772477625056928,
    251268948235510060089083770641341984635,
    262393574980454143267275523703833468728,
    274010731029490069825493413672447559406,
    286142222517866327586855861304318312415,
    298810821020918978684200823256618578891,
    312040306297756043528438546211487503611,
    325855510927366467338765757798166302660,
];

/// 16 bands per doubling of the root is 8 per doubling of the price.
pub fn band_of_root(root: u128) -> Res<u16> {
    if root == 0 { return Err(Error::BadPrice); }
    let zeros = root.leading_zeros();
    let scaled = root << zeros;
    let step = CUTS.iter().filter(|c| scaled >= **c).count() as u16;
    Ok((127 - zeros as u16) * 16 + step)
}
/// Bands counted from the opening price, so one byte is enough. 0 is kept free to mean "none".
fn near_opening(band: u16, opening: u16) -> u8 { (band as i32 - opening as i32 + OPENING).clamp(1, 255) as u8 }

pub fn good_day(day_band: u8, mark: u8) -> bool { day_band > 0 && mark as u16 <= day_band as u16 + HALF_PRICE }

/// `days` are the finished days in order, starting with the first check. `None` means not decided yet.
pub fn decide(mark: u8, days: impl Iterator<Item = u8>) -> Option<Outcome> {
    let (mut strikes, mut good) = (0, 0);
    for day in days {
        if good_day(day, mark) {
            if strikes == 0 || good >= 2 { return Some(Outcome::Team); }
            good += 1;
        } else {
            strikes += 1;
            good = 0;
            if strikes >= 5 { return Some(Outcome::Holders); }
        }
    }
    None
}

fn get(b: &[u8], at: usize) -> u64 { let mut x = [0; 8]; x.copy_from_slice(&b[at..at + 8]); u64::from_le_bytes(x) }
fn set(b: &mut [u8], at: usize, v: u64) { b[at..at + 8].copy_from_slice(&v.to_le_bytes()) }
fn add(b: &mut [u8], at: usize, v: u64) -> Res<()> { let x = get(b, at).checked_add(v).ok_or(Error::Overflow)?; set(b, at, x); Ok(()) }
fn sub(b: &mut [u8], at: usize, v: u64) -> Res<()> { let x = get(b, at).checked_sub(v).ok_or(Error::Overflow)?; set(b, at, x); Ok(()) }

// Check layout.
const TAG: usize = 0; // 1 byte
const LOW: usize = 1; // 1 byte, lowest band recorded in the slot in progress, 0 if none
const HIGHEST: usize = 2; // 1 byte, highest finished slot since the last collection
const SECOND: usize = 3; // 1 byte, second highest
const OPENING_BAND: usize = 4; // 2 bytes
const LAST_MARK: usize = 6; // 1 byte, the mark used by the last collection
const FINISHED: usize = 7; // 1 byte, recorded slots finished since the last collection, stops at 255
const OPENS: usize = 8;
const SLOT_NUMBER: usize = 16; // the slot of the latest reading, counted from opening
const TODAY: usize = 24;
const PENDING: usize = 32;
const TEAM: usize = 40;
const HOLDERS: usize = 48;
const PLATFORM: usize = 56;
const COLLECTED: usize = 64; // when fees were last collected
const SLOTS: usize = 72; // 256 x 4 bytes, today's finished slots in each band
const PAST: usize = SLOTS + BANDS * 4; // 1024 x 1 byte
const CHECK_TAG: u8 = 0xC1;
const DAY_TAG: u8 = 0xD1;

pub struct Check<'a>(&'a mut [u8]);

impl<'a> Check<'a> {
    pub const SIZE: usize = PAST + HISTORY as usize;

    /// Sets up a zeroed buffer. Marks start from the opening price.
    pub fn create(b: &'a mut [u8], opens: u64, opening_root: u128) -> Res<Self> {
        if b.len() != Self::SIZE || b[TAG] != 0 { return Err(Error::BadAccount); }
        let band = band_of_root(opening_root)?;
        b[TAG] = CHECK_TAG;
        b[OPENING_BAND..OPENING_BAND + 2].copy_from_slice(&band.to_le_bytes());
        b[LAST_MARK] = near_opening(band, band);
        set(b, OPENS, opens);
        set(b, COLLECTED, opens);
        Ok(Self(b))
    }
    pub fn load(b: &'a mut [u8]) -> Res<Self> {
        if b.len() != Self::SIZE || b[TAG] != CHECK_TAG { return Err(Error::BadAccount); }
        Ok(Self(b))
    }

    /// When trading opens.
    pub fn opens(&self) -> u64 { get(self.0, OPENS) }
    /// The day in progress. Every earlier day is final.
    pub fn today(&self) -> u64 { get(self.0, TODAY) }
    pub fn pending(&self) -> u64 { get(self.0, PENDING) }
    pub fn owed_team(&self) -> u64 { get(self.0, TEAM) }
    pub fn owed_holders(&self) -> u64 { get(self.0, HOLDERS) }
    pub fn owed_platform(&self) -> u64 { get(self.0, PLATFORM) }
    /// The band new fees would be booked at: the second-highest finished slot since the last collection, so no single
    /// slot can decide it. With fewer than two slots, the last mark stays.
    pub fn mark(&self) -> u8 { if self.0[FINISHED] >= 2 { self.0[SECOND] } else { self.0[LAST_MARK] } }
    /// The result of a finished day that is still remembered.
    pub fn past(&self, day: u64) -> u8 { self.0[PAST + (day % HISTORY) as usize] }

    fn day_at(&self, now: u64) -> Res<u64> { Ok(now.checked_sub(get(self.0, OPENS)).ok_or(Error::NotOpen)? / DAY) }
    fn start_of(&self, day: u64) -> u64 { get(self.0, OPENS) + day * DAY }

    fn slots_in(&self, band: usize) -> u32 {
        let mut x = [0; 4];
        x.copy_from_slice(&self.0[SLOTS + band * 4..SLOTS + band * 4 + 4]);
        u32::from_le_bytes(x)
    }
    /// Counts the slot in progress, once nobody can add a reading to it any more.
    fn finish_slot(&mut self) {
        let low = self.0[LOW];
        if low == 0 { return; }
        let (at, n) = (SLOTS + low as usize * 4, self.slots_in(low as usize) + 1);
        self.0[at..at + 4].copy_from_slice(&n.to_le_bytes());
        if low >= self.0[HIGHEST] {
            self.0[SECOND] = self.0[HIGHEST];
            self.0[HIGHEST] = low;
        } else {
            self.0[SECOND] = self.0[SECOND].max(low);
        }
        self.0[FINISHED] = self.0[FINISHED].saturating_add(1);
        self.0[LOW] = 0;
    }
    /// The highest band where at least 12 hours were spent at or above it, or 0.
    fn day_band(&self) -> u8 {
        let mut above = 0u64;
        for band in (1..BANDS).rev() {
            above += self.slots_in(band) as u64;
            if above >= NEED { return band as u8; }
        }
        0
    }
    /// Closes every day before `day`. Days nobody recorded get 0.
    fn close_until(&mut self, day: u64) {
        let today = self.today();
        if day <= today { return; }
        self.finish_slot(); // a slot in progress always belongs to today
        let band = self.day_band();
        self.0[PAST + (today % HISTORY) as usize] = band;
        self.0[SLOTS..PAST].fill(0);
        let empty_from = (today + 1).max(day.saturating_sub(HISTORY));
        for d in empty_from..day { self.0[PAST + (d % HISTORY) as usize] = 0; }
        set(self.0, TODAY, day);
    }

    /// Records the pool's price. Safe for anyone to call at any time after trading opens.
    pub fn record(&mut self, now: u64, root: u128) -> Res<()> {
        let since = now.checked_sub(get(self.0, OPENS)).ok_or(Error::NotOpen)?;
        let mut o = [0; 2];
        o.copy_from_slice(&self.0[OPENING_BAND..OPENING_BAND + 2]);
        let band = near_opening(band_of_root(root)?, u16::from_le_bytes(o));
        // If the clock goes backwards, the reading joins the slot in progress. It can't reopen a finished one.
        let last = get(self.0, SLOT_NUMBER);
        let slot = (since / SLOT).max(last).max(self.today() * SLOTS_PER_DAY);
        if slot > last { self.finish_slot(); }
        self.close_until(slot / SLOTS_PER_DAY);
        set(self.0, SLOT_NUMBER, slot);
        self.0[LOW] = if self.0[LOW] == 0 { band } else { self.0[LOW].min(band) };
        Ok(())
    }

    /// Closes finished days without a reading, 10 minutes after they end.
    pub fn close_days(&mut self, now: u64) -> Res<()> {
        let day = self.day_at(now)?;
        if now >= self.start_of(day) + GRACE { self.close_until(day); } else if day > 0 { self.close_until(day - 1); }
        Ok(())
    }

    /// Books fees that just arrived. The slot in progress is left out of the mark: its price could be a spike that
    /// nobody has had the chance to contradict yet. `day` is only needed when something arrived.
    ///
    /// The wait matters. If a team could collect whenever it liked, one dip or a fast start would decide the mark.
    pub fn collect(&mut self, now: u64, received: u64, day: Option<&mut Day>) -> Res<()> {
        let last = get(self.0, COLLECTED);
        if self.0[FINISHED] < COLLECT_AFTER && now < last.checked_add(DAY).ok_or(Error::Overflow)? { return Err(Error::TooSoon); }
        let mark = self.mark();
        if received > 0 {
            let day = day.ok_or(Error::BadAccount)?;
            if day.day() != self.today() { return Err(Error::BadAccount); }
            let platform = received / 6;
            let team = received - platform;
            add(self.0, PLATFORM, platform)?;
            add(self.0, PENDING, team)?;
            add(day.0, AMOUNTS + mark as usize * 8, team)?;
        }
        self.0[LAST_MARK] = mark;
        self.0[HIGHEST] = 0;
        self.0[SECOND] = 0;
        self.0[FINISHED] = 0;
        set(self.0, COLLECTED, now.max(last));
        Ok(())
    }

    /// Decides whatever can be decided for one day of fees. Returns true when nothing is left in it.
    pub fn settle(&mut self, day: &mut Day) -> Res<bool> {
        let (d, today) = (day.day(), self.today());
        if d >= today { return Err(Error::DayNotOver); }
        let forgotten = today > d + 1 + HISTORY;
        let mut finished = true;
        for band in 1..BANDS {
            let amount = get(day.0, AMOUNTS + band * 8);
            if amount == 0 { continue; }
            for (half, first, share) in [(0, 1, amount / 2), (1, 7, amount - amount / 2)] {
                let (at, bit) = (DONE + half * 32 + band / 8, 1u8 << (band % 8));
                if day.0[at] & bit != 0 { continue; }
                let outcome = if forgotten { Some(Outcome::Holders) } else {
                    decide(band as u8, (d + first..today.min(d + first + 13)).map(|x| self.past(x)))
                };
                match outcome {
                    None => { finished = false; continue; }
                    Some(Outcome::Team) => add(self.0, TEAM, share)?,
                    Some(Outcome::Holders) => add(self.0, HOLDERS, share)?,
                }
                sub(self.0, PENDING, share)?;
                day.0[at] |= bit;
            }
        }
        Ok(finished)
    }

    /// Takes what the team is owed, to be paid out now.
    pub fn take_team(&mut self) -> u64 { let x = self.owed_team(); set(self.0, TEAM, 0); x }
    /// Takes what holders are owed, to be moved to the holder vault now.
    pub fn take_holders(&mut self) -> u64 { let x = self.owed_holders(); set(self.0, HOLDERS, 0); x }
    /// Takes what the platform is owed, to be paid out now.
    pub fn take_platform(&mut self) -> u64 { let x = self.owed_platform(); set(self.0, PLATFORM, 0); x }
}

// Day layout.
const DAY_NUMBER: usize = 8;
const PAYER: usize = 16; // 32 bytes
const AMOUNTS: usize = 48; // 256 x 8 bytes
const DONE: usize = AMOUNTS + BANDS * 8; // 2 x 32 bytes, one bit per band and half

pub struct Day<'a>(&'a mut [u8]);

impl<'a> Day<'a> {
    pub const SIZE: usize = DONE + 64;

    pub fn create(b: &'a mut [u8], day: u64, payer: &[u8; 32]) -> Res<Self> {
        if b.len() != Self::SIZE || b[TAG] != 0 { return Err(Error::BadAccount); }
        b[TAG] = DAY_TAG;
        set(b, DAY_NUMBER, day);
        b[PAYER..PAYER + 32].copy_from_slice(payer);
        Ok(Self(b))
    }
    pub fn load(b: &'a mut [u8]) -> Res<Self> {
        if b.len() != Self::SIZE || b[TAG] != DAY_TAG { return Err(Error::BadAccount); }
        Ok(Self(b))
    }
    pub fn day(&self) -> u64 { get(self.0, DAY_NUMBER) }
    /// Whoever paid for this account's storage gets it back when it closes.
    pub fn payer(&self) -> [u8; 32] { let mut p = [0; 32]; p.copy_from_slice(&self.0[PAYER..PAYER + 32]); p }
}

#[cfg(test)]
mod tests;

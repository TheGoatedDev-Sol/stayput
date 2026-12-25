//! Prints random event sequences and what the program logic did with them, for `cross_check.py` to replay.
use price_check::*;
use std::io::Write;
struct Rng(u64);
impl Rng {
    fn next(&mut self) -> u64 { self.0 ^= self.0 << 13; self.0 ^= self.0 >> 7; self.0 ^= self.0 << 17; self.0.wrapping_mul(0x2545F4914F6CDD1D) >> 16 }
    fn below(&mut self, n: u64) -> u64 { self.next() % n }
}
fn main() {
    let out = std::io::stdout(); let mut out = std::io::BufWriter::new(out.lock());
    let runs: u64 = std::env::args().nth(1).map_or(30, |x| x.parse().unwrap());
    let seed: u64 = std::env::args().nth(2).map_or(1, |x| x.parse().unwrap());
    for run in 0..runs {
        let mut r = Rng(0x9E3779B97F4A7C15 ^ (seed * 1_000_003 + run + 1)); for _ in 0..8 { r.next(); }
        let open = 1_700_000_000 + r.below(100_000_000);
        let root0 = (1u128 << (50 + r.below(16))) + r.next() as u128;
        let mut check = vec![0; Check::SIZE]; Check::create(&mut check, open, root0).unwrap();
        writeln!(out, "S {open} {root0}").unwrap();
        let (mut now, mut root, mut days) = (open, root0, std::collections::BTreeMap::<u64, Vec<u8>>::new());
        let mood = r.below(4);
        while now < open + 24 * DAY {
            // Mostly regular readings, sometimes short, long or very long gaps.
            now += match r.below(1000) { 0..=1 => r.below(3 * DAY), 2..=8 => r.below(3600), 9..=100 => r.below(5), _ => 60 + r.below(90) };
            let up = r.below(if mood == 0 { 2 } else { 1000 }); // some coins jump around at every reading
            if up == 0 { root = root0 * (300 + r.below(1500) as u128) / 1000; } else { root = root * (9990 + r.below(21) as u128) / 10000; }
            root = root.clamp(root0 / 2, root0 * 1000);
            let mut c = Check::load(&mut check).unwrap();
            match r.below(400) {
                0 => { c.close_days(now).unwrap(); writeln!(out, "X {now}").unwrap(); }
                1..=20 => {
                    c.record(now, root).unwrap(); let amount = if r.below(6) == 0 { 0 } else { r.below(1_000_000_000_000) };
                    let today = c.today();
                    let d = days.entry(today).or_insert_with(|| { let mut b = vec![0; Day::SIZE]; Day::create(&mut b, today, &[0; 32]).unwrap(); b });
                    let ok = match c.collect(now, amount, Some(&mut Day::load(d).unwrap())) { Ok(()) => 1, Err(e) => { assert_eq!(e, Error::TooSoon); 0 } };
                    writeln!(out, "C {now} {root} {amount} {ok}").unwrap();
                }
                21..=23 => for (n, d) in days.iter_mut() {
                    match c.settle(&mut Day::load(d).unwrap()) { Ok(f) => writeln!(out, "T {n} {}", f as u8).unwrap(), Err(e) => { assert_eq!(e, Error::DayNotOver); writeln!(out, "T {n} -").unwrap() } }
                },
                _ => { c.record(now, root).unwrap(); writeln!(out, "R {now} {root}").unwrap(); }
            }
            let c = Check::load(&mut check).unwrap();
            writeln!(out, "= {} {} {} {} {} {}", c.today(), c.pending(), c.owed_team(), c.owed_holders(), c.owed_platform(), c.mark()).unwrap();
        }
        let c = Check::load(&mut check).unwrap();
        writeln!(out, "P {}", (0..c.today()).map(|d| c.past(d).to_string()).collect::<Vec<_>>().join(" ")).unwrap();
        for _ in 0..200 {
            let mark = 1 + r.below(60) as u8; let days: Vec<u8> = (0..r.below(16)).map(|_| if r.below(8) == 0 { 0 } else { (mark as u64 + r.below(20)).saturating_sub(18) as u8 }).collect();
            let o = match decide(mark, days.iter().copied()) { None => "pending", Some(Outcome::Team) => "team", Some(Outcome::Holders) => "holders" };
            writeln!(out, "D {o} {mark} {}", days.iter().map(|d| d.to_string()).collect::<Vec<_>>().join(" ")).unwrap();
        }
    }
}

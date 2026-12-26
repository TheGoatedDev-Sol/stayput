//! Prints random histories and what the vault logic did with them. `proofs/VaultCheck.lean` replays them with the proven model.
//! After each move comes `=` with the vault, then every seat (`-` for an opening buyer whose seat isn't made yet).
use holder_vault::*;
use std::io::Write;
struct Rng(u64);
impl Rng {
    fn next(&mut self) -> u64 { self.0 ^= self.0 << 13; self.0 ^= self.0 >> 7; self.0 ^= self.0 << 17; self.0.wrapping_mul(0x2545F4914F6CDD1D) >> 1 }
    fn below(&mut self, n: u64) -> u64 { self.next() % n }
    /// Small and huge numbers are both likely.
    fn size(&mut self, most: u64) -> u64 { let bits = 64 - most.leading_zeros() as u64; (self.next() >> (63 - 1 - self.below(bits))).clamp(1, most) }
}
fn who(n: u64) -> [u8; 32] { let mut k = [0; 32]; k[..8].copy_from_slice(&n.to_le_bytes()); k }
fn owner(s: &Seat) -> u64 { let mut x = [0; 8]; x.copy_from_slice(&s.owner()[..8]); u64::from_le_bytes(x) }
fn main() {
    let out = std::io::stdout(); let mut out = std::io::BufWriter::new(out.lock());
    let runs: u64 = std::env::args().nth(1).map_or(100, |x| x.parse().unwrap());
    let seed: u64 = std::env::args().nth(2).map_or(1, |x| x.parse().unwrap());
    for run in 0..runs {
        let mut r = Rng(0x9E3779B97F4A7C15 ^ (seed * 1_000_003 + run + 1)); for _ in 0..8 { r.next(); }
        let open = 1_700_000_000 + r.below(100_000_000);
        let opening: Vec<u64> = (0..1 + r.below(6)).map(|_| r.size(150_000_000_000_000)).collect();
        writeln!(out, "O {}", opening.iter().map(|c| c.to_string()).collect::<Vec<_>>().join(" ")).unwrap();
        let mut bytes = vec![0; Vault::SIZE]; let mut v = Vault::create(&mut bytes, open, opening.iter().sum()).unwrap();
        let mut seats: Vec<Option<Vec<u8>>> = vec![None; opening.len()];
        let (mut clock, rich) = (open, r.below(4) == 0);
        for _ in 0..300 {
            let i = r.below(seats.len() as u64) as usize;
            let mut b = seats[i].take(); let mut s = b.as_mut().map(|b| Seat::load(b).unwrap());
            match r.below(12) {
                0..=2 => { let t = if r.below(3) == 0 { r.below(100) } else { r.size(60 * 86_400) }; clock += t; writeln!(out, "W {t}").unwrap(); }
                3 if seats.len() < 16 => {
                    let x = r.size(150_000_000_000_000); let n = r.below(9); let mut new = vec![0; Seat::SIZE];
                    if v.put_in(&mut new, &who(n), x, clock).is_ok() { seats.push(Some(new)); writeln!(out, "P {n} {x}").unwrap(); }
                }
                4 | 5 => if let Some(s) = &mut s { let ok = v.activate(s, clock).is_ok(); writeln!(out, "A {i} {}", ok as u8).unwrap(); },
                6 => if let Some(s) = &mut s {
                    let n = if r.below(4) == 0 { r.below(9) } else { owner(s) };
                    let x = match r.below(4) { 0 => s.coins(), 1 => s.coins() + 1, _ => if s.coins() == 0 { 0 } else { r.size(s.coins()) } };
                    let ok = v.take_out(s, &who(n), x).is_ok(); writeln!(out, "T {n} {i} {x} {}", ok as u8).unwrap();
                },
                7 => { let p = r.size(if rich { u64::MAX / 200 } else { 100_000_000_000 }); v.fees_arrive(p).unwrap(); writeln!(out, "F {p}").unwrap(); }
                8 | 9 => { let ok = v.share_out(clock).is_ok(); writeln!(out, "S {}", ok as u8).unwrap(); }
                10 => if let Some(s) = &mut s { let c = v.claimable(s); let p = v.claim(s).unwrap(); assert_eq!(c, p); writeln!(out, "C {i} {p}").unwrap(); },
                _ => if b.is_none() && i < opening.len() { let mut new = vec![0; Seat::SIZE]; v.seat_opening_buyer(&mut new, &who(i as u64), opening[i]).unwrap(); b = Some(new); },
            }
            seats[i] = b;
            write!(out, "= {} {} {} {} {} {} {} {} {}", v.coins(), v.counted(), v.start(), v.index0(), v.index1(), v.waiting(), v.sol(), v.arrived(), v.paid()).unwrap();
            for b in &mut seats { match b {
                None => write!(out, " | -").unwrap(),
                Some(b) => { let s = Seat::load(b).unwrap(); let (a, b) = s.seen(); write!(out, " | {} {} {} {} {a} {b} {}", owner(&s), s.coins(), s.since(), s.counts() as u8, s.owed()).unwrap() }
            } }
            writeln!(out).unwrap();
        }
    }
}

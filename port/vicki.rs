//! Vicki Love 1.3.1 by Apolinario. Ported to VODKA 0.9.1 on 2026-12-23.
//! Bank integrity and speech matching follow the original implementation.
// The original source-build host uses tracing. The standalone DLL logs
// in Vicki-Love beside the bank, without depending on the host's logger.
#![allow(unexpected_cfgs)]
#[cfg(feature = "standalone")]
use crate::report;
#[cfg(not(feature = "standalone"))]
fn report(line: &str) {
    tracing::info!("{line}");
}
#[path = "key.rs"]
mod key;
use key::RECORD;
use kodecs_opus::{Decoder, Mapping};
use std::sync::{
    OnceLock,
    atomic::{AtomicU64, Ordering::Relaxed},
};
static BANK: OnceLock<Bank> = OnceLock::new();
static MATCHED: AtomicU64 = AtomicU64::new(0);
pub fn init() {
    if let Err(err) = load() {
        report(&format!("Vicki audio disabled: {err}"));
    }
}
fn load() -> Result<(), String> {
    let dir = std::env::current_exe()
        .map_err(|e| e.to_string())?
        .with_file_name("Vicki-Love");
    // Each host checks for the native visual mod before starting this load.
    BANK.set(read_bank(&dir.join("audio/dialogue.bin"))?)
        .map_err(|_| "Audio already loaded")?;
    report("Vicki dialogue bank ready");
    Ok(())
}
fn read_bank(path: &std::path::Path) -> Result<Bank, String> {
    use sha2::{Digest, Sha256};
    if path.metadata().map_err(|e| e.to_string())?.len() != 624839336 {
        return Err("Incomplete Vicki dialogue bank".into());
    }
    let data = std::fs::read(path).map_err(|e| e.to_string())?;
    if format!("{:x}", Sha256::digest(&data))
        != "cb2bccdca5445914456003d41b98fd1f8142dfdbdb5f259d39615facb4cbe290"
    {
        return Err("Incorrect Vicki dialogue bank".into());
    }
    Bank::load(data)
}
struct Bank {
    data: Vec<u8>,
    index: Vec<([u8; 16], u32)>,
}
impl Bank {
    fn load(data: Vec<u8>) -> Result<Self, String> {
        if data.is_empty() || data.len() % RECORD != 0 || data[0] & 128 == 0 {
            return Err("Invalid Vicki audio bank".into());
        }
        let mut index = Vec::with_capacity(data.len() / RECORD);
        for (i, r) in data.chunks_exact(RECORD).enumerate() {
            let mut k: [u8; 16] = r[..16].try_into().unwrap();
            k[0] &= 127;
            if k != [0; 16] {
                index.push((k, i as u32));
            }
        }
        index.sort_unstable();
        Ok(Self { data, index })
    }
}
pub(crate) struct Stream {
    reference: Decoder,
    decoder: Decoder,
    next: usize,
    bank: &'static Bank,
}
impl Stream {
    pub(crate) fn new() -> Option<Box<Self>> {
        Self::with_bank(BANK.get()?)
    }
    fn with_bank(bank: &'static Bank) -> Option<Box<Self>> {
        let map = Mapping::family0(1).ok()?;
        Some(Box::new(Self {
            bank,
            reference: Decoder::new(48000, &map).ok()?,
            decoder: Decoder::new(48000, &map).ok()?,
            next: usize::MAX,
        }))
    }
    pub(crate) fn replace(&mut self, packet: &[u8], pcm: &mut [f32]) -> bool {
        let bank = self.bank;
        let mut reference = [0.; 5760];
        if !matches!(self.reference.decode_float(packet, &mut reference), Ok(960))
            || pcm.len() != 960
        {
            return false;
        }
        let k = key::key(&reference[..960]);
        if k == [0; 16] {
            return false;
        }
        let j = bank.index.partition_point(|x| x.0 < k);
        if bank.index.get(j).is_none_or(|p| p.0 != k)
            || bank.index.get(j + 1).is_some_and(|p| p.0 == k)
        {
            return false;
        }
        let i = bank.index[j].1 as usize;
        let mut frame = [0.; 960];
        let mut first = i;
        if self.next != i || bank.data[i * RECORD] & 128 != 0 {
            if self.decoder.reset().is_err() {
                return false;
            }
            while first > i.saturating_sub(4) && bank.data[first * RECORD] & 128 == 0 {
                first -= 1
            }
        }
        self.next = usize::MAX;
        for n in first..=i {
            if !matches!(
                self.decoder
                    .decode_float(&bank.data[n * RECORD + 16..(n + 1) * RECORD], &mut frame,),
                Ok(960)
            ) {
                return false;
            }
        }
        self.next = i + 1;
        pcm.copy_from_slice(&frame[960 - pcm.len()..]);
        let count = MATCHED.fetch_add(1, Relaxed) + 1;
        if count == 1 || count % 1000 == 0 {
            report(&format!("Vicki replacements: {count}"));
        }
        true
    }
}

#[cfg(all(test, feature = "standalone"))]
#[path = "../dialogue/bank_tests.rs"]
pub(crate) mod bank_tests;

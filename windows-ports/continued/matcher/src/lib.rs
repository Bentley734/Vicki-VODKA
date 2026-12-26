//! Vicki Love 1.3.2, using Apolinario's 1.3.1 voice bank and matching algorithm.
//! The host loads the bank off the audio thread and submits mono packets in order.
#[path = "../../../pengvin/src/key.rs"]
mod key;
#[cfg(test)]
mod tests;

use key::RECORD;
use kodecs_opus::{Decoder, Mapping};
use sha2::{Digest, Sha256};
use std::collections::HashMap;
use std::ffi::OsString;
use std::fs::File;
use std::io::Read;
use std::os::windows::ffi::OsStringExt;
use std::panic::{AssertUnwindSafe, catch_unwind};
use std::path::Path;
use std::sync::{
    LazyLock, Mutex, OnceLock,
    atomic::{AtomicU64, Ordering::Relaxed},
};

const BANK_BYTES: usize = 624_839_336;
const BANK_SHA256: &str = "cb2bccdca5445914456003d41b98fd1f8142dfdbdb5f259d39615facb4cbe290";
const FRAME: usize = 960; // 20 ms at 48 kHz
const MAX_FRAMES: usize = 5760; // 120 ms
const MAX_STREAMS: usize = 500; // Continued's limit per connection, also our total cache budget.
type Id = (usize, u32);
static BANK: OnceLock<Option<Bank>> = OnceLock::new();
static MATCHER: LazyLock<Mutex<Matcher>> = LazyLock::new(|| Mutex::new(Matcher::default()));
static HITS: AtomicU64 = AtomicU64::new(0);

struct Bank {
    data: Vec<u8>,
    index: Vec<([u8; 16], u32)>,
}

impl Bank {
    fn read(path: &Path) -> Option<Self> {
        let mut file = File::open(path).ok()?;
        if file.metadata().ok()?.len() != BANK_BYTES as u64 {
            return None;
        }
        let mut data = Vec::new();
        data.try_reserve_exact(BANK_BYTES).ok()?;
        data.resize(BANK_BYTES, 0);
        file.read_exact(&mut data).ok()?;
        if format!("{:x}", Sha256::digest(&data)) != BANK_SHA256 {
            return None;
        }
        Self::from_records(data)
    }

    fn from_records(data: Vec<u8>) -> Option<Self> {
        if data.is_empty() || data.len() % RECORD != 0 || data[0] & 128 == 0 {
            return None;
        }
        let mut index = Vec::new();
        index.try_reserve_exact(data.len() / RECORD).ok()?;
        for (i, r) in data.chunks_exact(RECORD).enumerate() {
            let mut k: [u8; 16] = r[..16].try_into().ok()?;
            k[0] &= 127;
            if k != [0; 16] {
                index.push((k, i as u32));
            }
        }
        index.sort_unstable();
        Some(Self { data, index })
    }

    fn lookup(&self, samples: &[f32]) -> Option<usize> {
        let k = key::key(samples);
        if k == [0; 16] {
            return None;
        }
        let j = self.index.partition_point(|x| x.0 < k);
        let &(found, i) = self.index.get(j)?;
        // Never guess between two recordings of the same source frame.
        (found == k && !self.index.get(j + 1).is_some_and(|x| x.0 == k)).then_some(i as usize)
    }
}

fn mono() -> Option<Decoder> {
    Decoder::new(48_000, &Mapping::family0(1).ok()?).ok()
}

struct Stream {
    reference: Decoder,
    replacement: Option<Decoder>,
    next: Option<usize>,
    last_use: u64,
}

impl Stream {
    fn decode(&mut self, packet: &[u8], bank: &Bank, scratch: &mut [f32]) -> bool {
        if !matches!(self.reference.decode_float(packet, scratch), Ok(FRAME)) {
            return false;
        }
        let Some(i) = bank.lookup(&scratch[..FRAME]) else {
            return false;
        };
        // Most mono packets are unrelated to the protagonist. Allocate a second
        // predictor only on the first unique match.
        if self.replacement.is_none() {
            self.replacement = mono();
        }
        let Some(decoder) = &mut self.replacement else {
            return false;
        };
        let mut first = i;
        if self.next.take() != Some(i) || bank.data[i * RECORD] & 128 != 0 {
            if decoder.reset().is_err() {
                return false;
            }
            while first > i.saturating_sub(4) && bank.data[first * RECORD] & 128 == 0 {
                first -= 1;
            }
        }
        for n in first..=i {
            let encoded = &bank.data[n * RECORD + 16..(n + 1) * RECORD];
            if !matches!(
                decoder.decode_float(encoded, &mut scratch[..FRAME]),
                Ok(FRAME)
            ) {
                return false;
            }
        }
        self.next = Some(i + 1);
        true
    }
}

#[derive(Default)]
struct Matcher {
    enabled: bool,
    clock: u64,
    streams: HashMap<Id, Stream>,
    scratch: Vec<f32>,
}

impl Matcher {
    fn decode(&mut self, id: Id, packet: &[u8], bank: &Bank) -> bool {
        if !self.enabled {
            return false;
        }
        self.clock = self.clock.wrapping_add(1);
        if !self.streams.contains_key(&id) {
            if self.streams.len() == MAX_STREAMS {
                // Bound all connection IDs together, even after a missed disconnect.
                if let Some((&oldest, _)) = self.streams.iter().min_by_key(|(_, s)| s.last_use) {
                    self.streams.remove(&oldest);
                }
            }
            let Some(reference) = mono() else {
                return false;
            };
            self.streams.insert(
                id,
                Stream {
                    reference,
                    replacement: None,
                    next: None,
                    last_use: 0,
                },
            );
        }
        let Some(stream) = self.streams.get_mut(&id) else {
            return false;
        };
        stream.last_use = self.clock;
        self.scratch.resize(MAX_FRAMES, 0.);
        stream.decode(packet, bank, &mut self.scratch)
    }
}

/// Validate and index the bank once. Loading holds no audio lock.
///
/// # Safety
/// `path` must provide `len` readable UTF-16 code units, excluding the terminator.
#[unsafe(no_mangle)]
pub unsafe extern "C" fn vl_load(path: *const u16, len: usize) -> i32 {
    if path.is_null() || !path.is_aligned() || !(1..=32767).contains(&len) {
        return 0;
    }
    catch_unwind(|| {
        let bank = BANK.get_or_init(|| {
            // SAFETY: Caller owns the UTF-16 string for this call.
            let units = unsafe { std::slice::from_raw_parts(path, len) };
            Bank::read(Path::new(&OsString::from_wide(units)))
        });
        i32::from(bank.is_some())
    })
    .unwrap_or(0)
}

#[unsafe(no_mangle)]
pub extern "C" fn vl_enable(enabled: i32) {
    let mut state = MATCHER.lock().unwrap_or_else(|e| e.into_inner());
    if state.enabled != (enabled != 0) {
        state.enabled = enabled != 0;
        state.streams.clear();
    }
}

/// Use UINT32_MAX for a disconnect. Reset/activation/deactivation affect one stream.
#[unsafe(no_mangle)]
pub extern "C" fn vl_reset(connection: usize, stream: u32) {
    let mut state = MATCHER.lock().unwrap_or_else(|e| e.into_inner());
    if stream == u32::MAX {
        state.streams.retain(|&(conn, _), _| conn != connection);
    } else {
        state.streams.remove(&(connection, stream));
    }
}

/// # Safety
/// Submit each successful 48 kHz mono packet once, in order. Input must remain
/// readable for `bytes` bytes. For 960 frames output must have 3840 writable
/// bytes. No alignment is needed. Trimmed results advance both predictors only.
#[unsafe(no_mangle)]
pub unsafe extern "C" fn vl_process(
    connection: usize,
    stream: u32,
    input: *const u8,
    bytes: usize,
    output: *mut u8,
    frames: usize,
) -> i32 {
    if stream as usize >= MAX_STREAMS
        || input.is_null()
        || !(1..=65535).contains(&bytes)
        || frames > MAX_FRAMES
        || (frames == FRAME && output.is_null())
    {
        return 0;
    }
    let Some(Some(bank)) = BANK.get() else {
        return 0;
    };
    let id = (connection, stream);
    let mut state = MATCHER.lock().unwrap_or_else(|e| e.into_inner());
    let result = catch_unwind(AssertUnwindSafe(|| {
        // SAFETY: The caller supplied a readable packet. End the borrow before copying.
        let packet = unsafe { std::slice::from_raw_parts(input, bytes) };
        state.decode(id, packet, bank)
    }));
    match result {
        Ok(true) if frames == FRAME => {
            // SAFETY: Output is separate from the private scratch buffer. Copy
            // bytes, never form a possibly unaligned f32 reference to guest PCM.
            unsafe {
                std::ptr::copy_nonoverlapping(
                    state.scratch.as_ptr().cast::<u8>(),
                    output,
                    FRAME * 4,
                );
            }
            HITS.fetch_add(1, Relaxed);
            1
        }
        Err(_) => {
            state.streams.remove(&id);
            0
        }
        _ => 0,
    }
}

#[unsafe(no_mangle)]
pub extern "C" fn vl_hits() -> u64 {
    HITS.load(Relaxed)
}

// Only linked into the offline C++ check. Two synthetic 20 ms mono packets.
#[cfg(feature = "test-fixture")]
#[unsafe(no_mangle)]
pub extern "C" fn vl_fixture() {
    let mut src = [29; 100];
    let mut dst = [55; 100];
    src[0] = 0xf8;
    dst[0] = 0xf8;
    let mut frame = [0.; FRAME];
    assert_eq!(mono().unwrap().decode_float(&src, &mut frame).unwrap(), FRAME);
    let mut k = key::key(&frame);
    k[0] |= 128;
    let mut record = k.to_vec();
    record.extend_from_slice(&dst);
    assert!(BANK.set(Bank::from_records(record)).is_ok());
}

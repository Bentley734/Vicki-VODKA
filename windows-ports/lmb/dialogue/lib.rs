// SPDX-License-Identifier: GPL-3.0-or-later
//! VISE adapter for the native Opus backend in LMB 0.8.1 for Windows x64.
#![cfg(all(windows, target_arch = "x86_64"))]

use std::collections::HashMap;
use std::ffi::c_void;
use std::io::Write;
use std::sync::atomic::{AtomicBool, Ordering};
use std::sync::{LazyLock, Mutex, Once, OnceLock};

mod vicki;

#[link(name = "kernel32")]
unsafe extern "system" {
    fn GetModuleHandleW(name: *const u16) -> *mut c_void;
}

type Decode = unsafe extern "C" fn(*mut c_void, *const u8, i32, *mut f32, i32, i32) -> i32;
static ORIGINAL: OnceLock<Decode> = OnceLock::new();
static START: Once = Once::new();
static ACTIVE: AtomicBool = AtomicBool::new(false);

// Both verified builds use libopus 1.5.2 with the same float-decoder
// layout. Only inspect the sample format and previous duration, before the
// original decoder runs. Init and OPUS_RESET_STATE both clear the duration.
#[repr(C)]
struct OpusHeader {
    offsets: [i32; 2],
    channels: i32,
    rate: i32,
    reserved: [i32; 16],
    last_duration: i32,
}
const _: () = assert!(std::mem::offset_of!(OpusHeader, last_duration) == 0x50);

fn decoder_rva(path: &std::path::Path) -> Option<u32> {
    use sha2::{Digest, Sha256};
    let leaf = path.file_name()?.to_str()?.to_ascii_lowercase();
    let (hash, address) = match leaf.as_str() {
        "larp.exe" => (
            "b5c223483973cadf346830588501bda7d236e008aa8fbc70b55db7ea39efda3d",
            0x1e3430,
        ),
        "larp-znver5.exe" => (
            "cde07a26fa27976267251d26699509898adb6dcdcd6ea228aff314637f8909b7",
            0x1f4420,
        ),
        _ => return None,
    };
    let mut file = std::fs::File::open(path).ok()?;
    let mut sha = Sha256::new();
    std::io::copy(&mut file, &mut sha).ok()?;
    (format!("{:x}", sha.finalize()) == hash).then_some(address)
}

#[unsafe(no_mangle)]
pub extern "C" fn VickiLmbDecoder() -> u32 {
    std::panic::catch_unwind(|| {
        let enabled = std::env::var("LARP_NATIVE_OPUS").unwrap_or_default();
        if matches!(enabled.trim(), "0" | "false" | "off" | "no") {
            return None;
        }
        decoder_rva(&std::env::current_exe().ok()?)
    })
    .ok()
    .flatten()
    .unwrap_or(0)
}

#[unsafe(no_mangle)]
pub extern "C" fn VickiBind(callback: Option<Decode>) -> i32 {
    i32::from(callback.is_some_and(|decode| ORIGINAL.set(decode).is_ok()))
}

#[unsafe(no_mangle)]
pub extern "C" fn VickiSetActive(active: i32) {
    ACTIVE.store(active != 0, Ordering::Release);
}

fn report(message: &str) {
    let _ = writeln!(std::io::stderr(), "{message}");
    if let Ok(exe) = std::env::current_exe() {
        let log = exe.with_file_name("Vicki-Love").join("dialogue.log");
        if let Ok(mut file) = std::fs::OpenOptions::new()
            .create(true)
            .append(true)
            .open(log)
        {
            let _ = writeln!(file, "{message}");
        }
    }
}

fn start_bank() {
    // Don't block audio workers on disk reads, hashing or index creation.
    if std::thread::Builder::new()
        .name("Vicki dialogue".into())
        .spawn(vicki::init)
        .is_err()
    {
        report("Could not start Vicki dialogue. Keeping the original voices.");
    }
}

// LMB serializes commands per decoder but can switch worker threads.
// Move each state out during decoding so different streams run in parallel.
// A bounded pool also covers decoders freed without a final reset.
#[derive(Default)]
struct Streams {
    entries: HashMap<usize, (u64, Box<vicki::Stream>)>,
    step: u64,
}
impl Streams {
    fn take(&mut self, id: usize, reset: bool) -> Option<Box<vicki::Stream>> {
        let old = self.entries.remove(&id);
        if reset {
            None
        } else {
            old.map(|(_, state)| state)
        }
    }
    fn put(&mut self, id: usize, state: Box<vicki::Stream>) {
        if self.entries.len() >= 512 {
            if let Some((&oldest, _)) = self.entries.iter().min_by_key(|(_, (age, _))| *age) {
                self.entries.remove(&oldest);
            }
        }
        self.step = self.step.wrapping_add(1);
        self.entries.insert(id, (self.step, state));
    }
}
static STREAMS: LazyLock<Mutex<Streams>> = LazyLock::new(Default::default);

fn process(id: usize, reset: bool, packet: &[u8], pcm: &mut [f32]) {
    let old = STREAMS
        .lock()
        .unwrap_or_else(|e| e.into_inner())
        .take(id, reset);
    if let Some(mut stream) = old.or_else(vicki::Stream::new) {
        stream.replace(packet, pcm);
        STREAMS
            .lock()
            .unwrap_or_else(|e| e.into_inner())
            .put(id, stream);
    }
}

/// # Safety
/// Called exclusively with the normal libopus decoder ABI by the two
/// supported hosts. The input and output buffers must be disjoint.
#[unsafe(no_mangle)]
pub unsafe extern "C" fn VickiDecodeFloat(
    state: *mut c_void,
    input: *const u8,
    len: i32,
    output: *mut f32,
    size: i32,
    fec: i32,
) -> i32 {
    let Some(decode) = ORIGINAL.get().copied() else {
        return -6; // OPUS_INVALID_STATE
    };
    if state.is_null() {
        return -6;
    }
    // SAFETY: the verified builds supply a live, aligned decoder. Read only
    // the three initialized fields and keep no references across decode.
    let (mono, reset) = unsafe {
        let header = state.cast::<OpusHeader>();
        (
            (*header).channels == 1 && (*header).rate == 48_000,
            (*header).last_duration == 0,
        )
    };
    // SAFETY: preserve every argument, error and frame count.
    let frames = unsafe { decode(state, input, len, output, size, fec) };
    if ACTIVE.load(Ordering::Acquire)
        && frames > 0
        && frames <= size
        && !output.is_null()
        && !input.is_null()
        && len > 0
        && fec == 0
    {
        let _ = std::panic::catch_unwind(|| {
            if !START.is_completed() {
                // The VISE and native mod loaders can start in either order.
                // Try again on a later frame if the visual mod is still loading.
                static VISUAL: OnceLock<Vec<u16>> = OnceLock::new();
                let name = VISUAL.get_or_init(|| "vicki-love.dll\0".encode_utf16().collect());
                if unsafe { GetModuleHandleW(name.as_ptr()) }.is_null() {
                    return;
                }
                START.call_once(start_bank);
            }
            if mono {
                // SAFETY: for a mono frame the decoder wrote exactly this
                // many samples. The packet remains valid until we return.
                let packet = unsafe { std::slice::from_raw_parts(input, len as usize) };
                let pcm = unsafe { std::slice::from_raw_parts_mut(output, frames as usize) };
                process(state as usize, reset, packet, pcm);
            }
        });
    }
    frames
}

#[cfg(test)]
mod tests;

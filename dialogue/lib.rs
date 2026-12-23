// SPDX-License-Identifier: GPL-3.0-or-later
//! Vicki Love 1.3.1 dialogue adapter for the two checked Windows builds.
//! Both hosts call this entry via a normal static import. No DllMain work,
//! runtime code changes, or extra launcher are needed.
#![cfg(all(windows, target_arch = "x86_64"))]

use std::collections::HashMap;
use std::ffi::{c_char, c_void};
use std::io::Write;
use std::sync::{LazyLock, Mutex, Once, OnceLock};

#[path = "../port/vicki.rs"]
mod vicki;

#[link(name = "kernel32")]
unsafe extern "system" {
    fn GetModuleHandleW(name: *const u16) -> *mut c_void;
    fn GetProcAddress(module: *mut c_void, name: *const c_char) -> *mut c_void;
}

type Decode = unsafe extern "C" fn(*mut c_void, *const u8, i32, *mut f32, i32, i32) -> i32;
static ORIGINAL: OnceLock<Option<Decode>> = OnceLock::new();
static START: Once = Once::new();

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

fn original() -> Option<Decode> {
    // SAFETY: the main module lives until process exit. New-VickiCore
    // publishes this name for the host's original opus_decode_float.
    unsafe {
        let host = GetModuleHandleW(std::ptr::null());
        if host.is_null() {
            return None;
        }
        let address = GetProcAddress(host, c"VickiOpusDecodeFloat".as_ptr());
        (!address.is_null()).then(|| std::mem::transmute::<*mut c_void, Decode>(address))
    }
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
    let visual: Vec<_> = "vicki-love.dll\0".encode_utf16().collect();
    // SAFETY: mod loading finishes before the host starts game audio.
    if unsafe { GetModuleHandleW(visual.as_ptr()) }.is_null() {
        report("Vicki dialogue off. Enable the vicki-love.dll native mod.");
        return;
    }
    // Don't block audio workers on disk reads, hashing or index creation.
    if std::thread::Builder::new()
        .name("Vicki dialogue".into())
        .spawn(vicki::init)
        .is_err()
    {
        report("Could not start Vicki dialogue. Keeping the original voices.");
    }
}

// VODKA serializes commands per decoder but can switch worker threads.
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
    let Some(decode) = *ORIGINAL.get_or_init(original) else {
        return -6; // OPUS_INVALID_STATE
    };
    if state.is_null() {
        return -6;
    }
    // SAFETY: the validated host supplies a live, aligned decoder. Do not
    // hold the shared borrow while the original libopus function runs.
    let (mono, reset) = unsafe {
        let header = &*state.cast::<OpusHeader>();
        (
            header.channels == 1 && header.rate == 48_000,
            header.last_duration == 0,
        )
    };
    // SAFETY: preserve every argument, error and frame count.
    let frames = unsafe { decode(state, input, len, output, size, fec) };
    if frames > 0 && frames <= size && !output.is_null() && !input.is_null() && len > 0 && fec == 0
    {
        let _ = std::panic::catch_unwind(|| {
            START.call_once(start_bank);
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

use super::*;

// Deterministic mono packets from the Continued Vicki tests. No game assets.
fn packet(seed: u8) -> [u8; 100] {
    let mut encoded = [seed; 100];
    encoded[0] = 0xf8;
    encoded
}

fn decode(decoder: &mut Decoder, seed: u8) -> [f32; FRAME] {
    let mut pcm = [0.; FRAME];
    assert_eq!(
        decoder.decode_float(&packet(seed), &mut pcm).unwrap(),
        FRAME
    );
    pcm
}

fn records() -> Vec<u8> {
    let mut src = mono().unwrap();
    let mut data = Vec::new();
    for (from, to) in [(29, 55), (31, 65)] {
        let mut k = key::key(&decode(&mut src, from));
        assert_ne!(k, [0; 16]);
        if data.is_empty() {
            k[0] |= 128;
        }
        data.extend_from_slice(&k);
        data.extend_from_slice(&packet(to));
    }
    data
}

#[test]
fn rejects_missing_or_malformed_banks() {
    assert!(Bank::read(Path::new("Cargo.toml")).is_none());
    assert!(Bank::read(Path::new("not-a-bank.bin")).is_none());
    assert!(Bank::from_records(vec![]).is_none());
    assert!(Bank::from_records(vec![0; RECORD]).is_none());
    assert!(Bank::from_records(vec![128; RECORD - 1]).is_none());
}

#[test]
fn rejects_silence_ambiguous_keys_and_bad_replacement_packets() {
    let mut state = Matcher {
        enabled: true,
        ..Matcher::default()
    };
    let ambiguous = Bank::from_records(records().repeat(2)).unwrap();
    assert!(!state.decode((1, 0), &packet(29), &ambiguous));
    let mut data = records();
    data[16..RECORD].fill(0xff);
    let broken = Bank::from_records(data).unwrap();
    assert!(!state.decode((1, 1), &packet(29), &broken));
    let bank = Bank::from_records(records()).unwrap();
    assert!(!state.decode((1, 2), &[0xf8, 0xff, 0xfe], &bank));
    assert!(!state.decode((1, 3), &packet(55), &bank));
}

#[test]
fn limits_cache_across_connections_and_keeps_recent_streams() {
    let mut state = Matcher {
        enabled: true,
        ..Matcher::default()
    };
    let bank = Bank::from_records(records()).unwrap();
    for connection in 0..MAX_STREAMS {
        assert!(!state.decode((connection, 1), &[0xf8, 0xff, 0xfe], &bank));
    }
    state.decode((0, 1), &[0xf8, 0xff, 0xfe], &bank);
    state.decode((MAX_STREAMS, 1), &[0xf8, 0xff, 0xfe], &bank);
    assert_eq!(state.streams.len(), MAX_STREAMS);
    assert!(!state.streams.contains_key(&(1, 1)));
    assert!(state.streams.contains_key(&(0, 1)));
}

// Only this test owns the global bank and the exported matcher.
#[test]
fn ffi_preserves_pcm_on_miss_and_advances_trimmed_packets() {
    let mut expected = mono().unwrap();
    let first = decode(&mut expected, 55);
    let second = decode(&mut expected, 65);
    assert_ne!(second, decode(&mut mono().unwrap(), 65));
    let check = |conn, stream, seed, frames, replacement: Option<&[f32; FRAME]>| {
        let input = packet(seed);
        let mut buffer = [0xa5; FRAME * 4 + 2];
        let before = vl_hits();
        // Offset one byte to check unaligned writes, with guard bytes on both sides.
        let result = unsafe {
            vl_process(
                conn,
                stream,
                input.as_ptr(),
                input.len(),
                buffer.as_mut_ptr().add(1),
                frames,
            )
        };
        assert_eq!(result, i32::from(replacement.is_some()));
        assert_eq!(vl_hits() - before, result as u64);
        if let Some(pcm) = replacement {
            assert_eq!(buffer[0], 0xa5);
            assert_eq!(buffer[FRAME * 4 + 1], 0xa5);
            for (bytes, value) in buffer[1..].chunks_exact(4).zip(pcm) {
                assert_eq!(bytes, value.to_le_bytes());
            }
        } else {
            assert!(buffer.iter().all(|b| *b == 0xa5));
        }
    };
    check(1, 0, 29, FRAME, None);
    assert!(BANK.set(Bank::from_records(records())).is_ok());
    check(1, 0, 29, FRAME, None);
    vl_enable(1);
    check(1, 0, 29, 480, None);
    check(1, 1, 29, FRAME, Some(&first));
    check(2, 0, 29, FRAME, Some(&first));
    vl_enable(1); // Re-reading identical settings must preserve the predictors.
    check(1, 0, 31, FRAME, Some(&second));
    vl_reset(1, 0);
    check(1, 0, 29, FRAME, Some(&first));
    check(1, 1, 31, FRAME, Some(&second));
    vl_reset(1, u32::MAX);
    check(1, 1, 29, FRAME, Some(&first));
    check(2, 0, 31, FRAME, Some(&second));
    check(3, 0, 55, FRAME, None);
    check(4, 0, 29, 0, None);
    check(4, 0, 31, FRAME, Some(&second));
    check(5, MAX_STREAMS as u32, 29, FRAME, None);
    vl_enable(0);
    check(1, 1, 29, FRAME, None);
    vl_enable(1);
    check(1, 1, 29, FRAME, Some(&first));
    vl_enable(0);
    assert!(MATCHER.lock().unwrap().streams.is_empty());
}

#[test]
#[ignore = "set VICKI_TEST_BANK to the original dialogue.bin"]
fn original_bank() {
    let path = std::env::var_os("VICKI_TEST_BANK").unwrap();
    let bank = Bank::read(Path::new(&path)).expect("original Vicki bank");
    assert!(!bank.index.is_empty());
    let mut decoder = mono().unwrap();
    let mut frame = [0.; FRAME];
    let mut audible = 0;
    for r in bank.data.chunks_exact(RECORD).take(4096) {
        if r[0] & 128 != 0 {
            decoder.reset().unwrap();
        }
        assert_eq!(decoder.decode_float(&r[16..], &mut frame).unwrap(), FRAME);
        assert!(frame.iter().all(|v| v.is_finite()));
        audible += usize::from(frame.iter().any(|v| v.abs() > 0.005));
    }
    assert!(audible > 0);
    println!(
        "Validated {} keys, decoded 4096 frames ({audible} audible)",
        bank.index.len()
    );
}

use super::*;

// Deterministic, synthetic mono Opus frames. No recording or game data.
pub(crate) fn packet(seed: u8) -> [u8; 100] {
    let mut data = [seed; 100];
    data[0] = 0xf8;
    data
}
pub(crate) fn decode(data: &[u8]) -> [f32; 960] {
    let mut decoder = Decoder::new(48000, &Mapping::family0(1).unwrap()).unwrap();
    let mut samples = [0.0; 960];
    assert_eq!(decoder.decode_float(data, &mut samples).unwrap(), 960);
    samples
}
fn record() -> Vec<u8> {
    let mut fingerprint = key::key(&decode(&packet(29)));
    assert_ne!(fingerprint, [0; 16]);
    fingerprint[0] |= 128;
    let mut record = fingerprint.to_vec();
    record.extend_from_slice(&packet(55));
    record
}
pub(crate) fn install_fixture() {
    assert!(BANK.set(Bank::load(record()).unwrap()).is_ok());
}
fn stream(data: Vec<u8>) -> Box<Stream> {
    Stream::with_bank(Box::leak(Box::new(Bank::load(data).unwrap()))).unwrap()
}

#[test]
fn ambiguous_match_stays_untouched() {
    let mut stream = stream(record().repeat(2));
    let mut out = [0.25; 960];
    assert!(!stream.replace(&packet(29), &mut out));
    assert_eq!(out, [0.25; 960]);
}

#[test]
fn mismatches_and_silence_keep_original() {
    for sample in [&packet(55)[..], &[0xf8, 0xff, 0xfe], &[]] {
        let mut out = [0.25; 960];
        assert!(!stream(record()).replace(sample, &mut out));
        assert_eq!(out, [0.25; 960]);
    }
    let mut short = [0.75; 480];
    assert!(!stream(record()).replace(&packet(29), &mut short));
    assert_eq!(short, [0.75; 480]);
}

#[test]
fn rejects_broken_bank() {
    assert!(Bank::load(vec![]).is_err());
    assert!(Bank::load(vec![0; RECORD]).is_err());
    assert!(Bank::load(vec![128; RECORD - 1]).is_err());
}

#[test]
#[ignore = "requires an original Vicki Love 1.3.1 dialogue.bin"]
fn original_bank() {
    let path = std::env::var_os("VICKI_TEST_BANK").unwrap();
    let bank = read_bank(std::path::Path::new(&path)).unwrap();
    assert!(!bank.index.is_empty());
    let mut dec = Decoder::new(48000, &Mapping::family0(1).unwrap()).unwrap();
    let mut frame = [0.0; 960];
    let mut audible = 0;
    for r in bank.data.chunks_exact(RECORD).take(4096) {
        if r[0] & 128 != 0 {
            dec.reset().unwrap();
        }
        assert_eq!(dec.decode_float(&r[16..], &mut frame).unwrap(), 960);
        assert!(frame.iter().all(|s| s.is_finite()));
        audible += usize::from(frame.iter().any(|s| s.abs() > 0.005));
    }
    assert!(audible > 0);
    println!("Verified original bank and decoded 4096 frames ({audible} audible)");
}

use super::*;
use vicki::bank_tests::{decode, install_fixture, packet};

// Stand in for the stock decoder at the actual DLL export. The marker
// makes any unintended change to the original PCM easy to detect.
unsafe extern "C" fn stock(
    state: *mut c_void,
    _: *const u8,
    _: i32,
    output: *mut f32,
    size: i32,
    _: i32,
) -> i32 {
    if size < 960 {
        return -2;
    }
    unsafe {
        let header = &mut *state.cast::<OpusHeader>();
        std::slice::from_raw_parts_mut(output, 960 * header.channels as usize).fill(0.25);
        header.last_duration = 960;
    }
    960
}

#[test]
fn exported_decoder_handles_matches_resets_stereo_rates_and_errors() {
    START.call_once(|| {});
    assert_eq!(VickiBind(Some(stock)), 1);
    VickiSetActive(1);
    install_fixture();
    let mut a = OpusHeader {
        offsets: [0; 2],
        channels: 1,
        rate: 48000,
        reserved: [0; 16],
        last_duration: 0,
    };
    let source = packet(29);
    let expected = decode(&packet(55));
    assert_ne!(expected, [0.25; 960]);
    let play = |header: &mut OpusHeader, max: i32| {
        let mut pcm = [0.0; 1920];
        let status = unsafe {
            VickiDecodeFloat(
                (header as *mut OpusHeader).cast(),
                source.as_ptr(),
                100,
                pcm.as_mut_ptr(),
                max,
                0,
            )
        };
        (status, pcm)
    };
    for _ in 0..3 {
        a.last_duration = 0;
        let (status, pcm) = play(&mut a, 960);
        assert_eq!(status, 960);
        assert_eq!(&pcm[..960], expected);
        assert_eq!(&pcm[960..], [0.0; 960]);
    }
    a.channels = 2;
    assert_eq!(play(&mut a, 960).1, [0.25; 1920]);
    a.channels = 1;
    a.rate = 24000;
    assert_eq!(&play(&mut a, 960).1[..960], [0.25; 960]);
    assert_eq!(play(&mut a, 480), (-2, [0.0; 1920]));
    VickiSetActive(0);
    a.rate = 48000;
    a.last_duration = 0;
    assert_eq!(play(&mut a, 960).1[..960], [0.25; 960]);
}

#[test]
fn absent_host_has_no_decoder() {
    assert_eq!(VickiLmbDecoder(), 0);
}

#[test]
#[ignore = "requires installed LMB 0.8.1 files"]
fn both_081_cores() {
    let base = std::path::PathBuf::from(std::env::var_os("LMB_TEST_BIN").unwrap());
    assert_eq!(decoder_rva(&base.join("larp.exe")), Some(0x1e3430));
    assert_eq!(decoder_rva(&base.join("larp-znver5.exe")), Some(0x1f4420));
    assert_eq!(decoder_rva(&base.join("SDL3.dll")), None);
}

// Offline test driver for Apolinario's Vicki 1.3.1 audio port.
// Build with rustc --test, using the exact VODKA release dependencies.
#[path = "vodka/crates/larp-hle/src/modules/apu/vicki.rs"]
mod vicki;

#[test]
fn load_validated_bank_and_keep_unmatched_speech() {
    assert!(vicki::Stream::new().is_none());
    vicki::init();
    let mut stream = vicki::Stream::new().expect("Vicki bank missing or invalid");
    let mut pcm = [0.25_f32; 960];
    assert!(!stream.replace(&[0xf8,0xff,0xfe], &mut pcm));
    assert_eq!(pcm, [0.25_f32; 960]);
    let mut short = [0.125_f32; 480];
    assert!(!stream.replace(&[0xf8,0xff,0xfe], &mut short));
    assert_eq!(short, [0.125_f32; 480]);
    let mut other = vicki::Stream::new().unwrap();
    assert!(!other.replace(&[], &mut pcm));
    assert_eq!(pcm, [0.25_f32; 960]);
}

#[test]
fn play_converted_dialogue_samples_offline() {
    use std::io::Read;
    use kodecs_opus::{Decoder, Mapping};
    let path = std::env::current_exe().unwrap().with_file_name("Vicki-Love").join("audio/dialogue.bin");
    let mut file = std::io::BufReader::new(std::fs::File::open(path).unwrap());
    let mut packet=[0u8;116];
    let mut frame=[0f32;960];
    let mut dec=Decoder::new(48000, &Mapping::family0(1).unwrap()).unwrap();
    let mut non_silent=0;
    let mut starts=0;
    for _ in 0..4096 {
        file.read_exact(&mut packet).unwrap();
        if packet[0]&128!=0 {dec.reset().unwrap(); starts+=1;}
        assert_eq!(dec.decode_float(&packet[16..], &mut frame).unwrap(), 960);
        assert!(frame.iter().all(|s| s.is_finite()));
        if frame.iter().any(|s| s.abs()>0.005) {non_silent+=1;}
    }
    assert!(non_silent>0 && starts>0);
    println!("Decoded 4096 mono frames, {starts} track starts, {non_silent} audible frames");
}

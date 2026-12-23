use sha2::{Digest, Sha256};
pub const RECORD: usize = 116;
pub fn key(samples: &[f32]) -> [u8; 16] {
    if samples.len() < 480 {
        return [0; 16];
    }
    let mut data = [0u8; 960];
    let mut peak = 0;
    for (s, b) in samples[samples.len() - 480..]
        .iter()
        .zip(data.chunks_exact_mut(2))
    {
        let i = (*s * 32768.).round() as i16;
        peak = peak.max(i.unsigned_abs());
        b.copy_from_slice(&i.to_le_bytes());
    }
    if peak < 8 {
        return [0; 16];
    }
    let mut k: [u8; 16] = Sha256::digest(data)[..16].try_into().unwrap();
    k[0] &= 127;
    k
}

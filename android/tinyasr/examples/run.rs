//! The app's own code on a computer: MODEL.tzf SILERO.onnx FIRST.pcm THREADS SLOWER QUIET_MS [VOLUME|- [NAMES.txt]], .f32 paths on stdin
//! -> path, ms from stop to text on a device SLOWER times as slow, text, last live text.
//! QUIET_MS is how long after the last word the seller stops.
use std::io::BufRead;
use std::time::Instant;
fn main() {
    let a: Vec<String> = std::env::args().collect();
    let first = std::fs::read(&a[3]).unwrap().chunks_exact(2).map(|c| i16::from_le_bytes([c[0], c[1]]) as f32 / 32768.0).collect();
    let mut voice = tiny_voice::Voice::open(&a[1], &a[2], first, a[4].parse().unwrap()).unwrap();
    let (slower, quiet): (f64, usize) = (a[5].parse().unwrap(), a[6].parse().unwrap());
    if let Some(names) = a.get(8) {
        voice.names(std::fs::read_to_string(names).unwrap().lines().map(str::to_string).collect());
    }
    voice.slower = slower;
    let volume: f32 = a.get(7).and_then(|v| v.parse().ok()).unwrap_or(1.0);
    // A real recording has its own room.
    let room = if a.get(7).is_some_and(|v| v == "-") { 0.0 } else { 0.002 };
    for path in std::io::stdin().lock().lines() {
        let path = path.unwrap();
        let mut sound: Vec<f32> = std::fs::read(path.trim()).unwrap().chunks_exact(4).map(|c| f32::from_le_bytes(c.try_into().unwrap())).collect();
        let mut r = 1u32;
        sound.extend((0..quiet * 16).map(|_| {
            r = r.wrapping_mul(1664525).wrapping_add(1013904223);
            (r as f32 / u32::MAX as f32 - 0.5) * 0.002
        }));
        // As quiet as asked, in a room that is not.
        for x in &mut sound {
            r = r.wrapping_mul(1664525).wrapping_add(1013904223);
            *x = *x * volume + (r as f32 / u32::MAX as f32 - 0.5) * room;
        }
        let stop = sound.len() as f64 / 16.0;
        let (mut live, mut free, mut at) = (String::new(), 0f64, 0f64);
        for piece in sound.chunks(3200) {
            at += piece.len() as f64 / 16.0;
            free = free.max(at);
            let start = Instant::now();
            // Still waiting when the seller stops: only kept.
            if free <= stop { live = voice.hear(piece, true).unwrap() } else { voice.hear(piece, false).unwrap(); }
            free += start.elapsed().as_secs_f64() * 1000.0 * slower;
        }
        let start = Instant::now();
        let text = voice.finish();
        free += start.elapsed().as_secs_f64() * 1000.0 * slower;
        println!("{}\t{:.0}\t{text}\t{live}", path.trim(), free - stop);
    }
}

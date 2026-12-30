//! The app's own code on a computer: MODEL.tzf SILERO.onnx FIRST.pcm, .f32 paths on stdin -> path, ms of finish, text, last live text.
use std::io::BufRead;
fn main() {
    let a: Vec<String> = std::env::args().collect();
    let first = std::fs::read(&a[3]).unwrap().chunks_exact(2).map(|c| i16::from_le_bytes([c[0], c[1]]) as f32 / 32768.0).collect();
    let mut voice = tiny_voice::Voice::open(&a[1], &a[2], first, 1).unwrap();
    for path in std::io::stdin().lock().lines() {
        let path = path.unwrap();
        let sound: Vec<f32> = std::fs::read(path.trim()).unwrap().chunks_exact(4).map(|c| f32::from_le_bytes(c.try_into().unwrap())).collect();
        let mut live = String::new();
        for piece in sound.chunks(3200) {
            live = voice.hear(piece).unwrap();
        }
        let start = std::time::Instant::now();
        let text = voice.finish().unwrap();
        println!("{}\t{}\t{text}\t{live}", path.trim(), start.elapsed().as_millis());
    }
}

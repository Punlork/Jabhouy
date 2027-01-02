//! What the app needs of TinyASR: sound in, all words so far out. jni.c hands it to Kotlin (Tiny.kt).
//!
//! TinyASR writes nothing for many short words said alone. So, like Kiri, it always hears a recording of `FIRST`
//! before the seller; that word is taken out of the text again.
use std::ffi::{CStr, CString, c_char};
use std::panic::{AssertUnwindSafe, catch_unwind};
use tinyasr::{Event, Models, Options, Session, Word};

/// The recorded word, and what TinyASR makes of it at times.
const FIRST: [&str; 3] = ["តម្លៃ", "តម្លែក", "កម្លែក"];

/// 40 ms, the piece in which loudness is measured.
const FRAME: usize = 640;
/// A phone gives a voice at arm's length very quietly (Android asks for that), and the models miss it then. So it is
/// turned up until its loudest moment is this, but never more than MOST times.
const LOUD: f32 = 0.25;
const MOST: f32 = 40.0;

/// How strongly the shop's names are preferred. More, and they replace words that were said.
const NAMES: f32 = 2.0;

/// Short words said alone often come out as nothing, also after FIRST. Then the same sound is played again, this many
/// times in a row with PAUSE between; that brings back about a third of them. Only for sound up to SHORT.
const AGAIN: usize = 4;
const PAUSE: usize = 2400;
const SHORT: usize = 2 * 16000;
const MOST_KEPT: usize = 10 * 16000;

pub struct Voice {
    // Before `models`, which it borrows.
    session: Option<Session<'static>>,
    models: *mut Models,
    first: Vec<f32>,
    /// Names of the shop's customers and items, which the model would not know.
    names: Vec<String>,
    fixed: Vec<Word>,
    open: Vec<Word>,
    /// The highest sample of each FRAME of the seller's sound.
    peaks: Vec<f32>,
    /// The seller's sound, turned up; only its start when it is long.
    sound: Vec<f32>,
    /// How much the last piece was turned up.
    gain: f32,
    /// For tests of a slower device: it writes less often when writing takes long.
    pub slower: f64,
}

impl Voice {
    pub fn open(asr: &str, vad: &str, first: Vec<f32>, threads: usize) -> Result<Voice, String> {
        let mut models = Models::load_file(asr, vad)?;
        models.set_threads(threads);
        Ok(Voice { session: None, models: Box::into_raw(Box::new(models)), first, names: vec![], fixed: vec![], open: vec![], peaks: vec![], sound: vec![], gain: 0.0, slower: 1.0 })
    }

    fn models(&self) -> &'static Models {
        // SAFETY: freed only in drop, after the session.
        unsafe { &*self.models }
    }

    /// For the next round on; TinyASR takes the first 64.
    pub fn names(&mut self, names: Vec<String>) {
        self.names = names;
    }

    fn session(&self) -> Result<Session<'static>, String> {
        let start = std::time::Instant::now();
        let slower = self.slower;
        let clock = move || start.elapsed().as_secs_f64() * slower;
        let mut session = Session::new(self.models(), "km", Options { clock: Some(Box::new(clock)), ..Default::default() })?;
        if !self.names.is_empty() {
            session.set_context_phrases(&self.names.iter().map(String::as_str).collect::<Vec<_>>(), NAMES);
        }
        Ok(session)
    }

    /// The next piece of 16 kHz mono sound; all words so far, the last ones may still change.
    /// Not `live`: the seller has stopped, so nothing is written before finish(), which then decodes only once.
    pub fn hear(&mut self, sound: &[f32], live: bool) -> Result<String, String> {
        if self.session.is_none() {
            let session = self.session()?;
            self.session = Some(session);
            let first = self.first.clone();
            self.take(|session| session.push(&first));
        }
        self.peaks.extend(sound.chunks(FRAME).map(|frame| frame.iter().fold(0.0, |a: f32, x| x.abs().max(a))));
        let louder = self.louder(sound);
        if self.sound.len() <= MOST_KEPT {
            self.sound.extend(&louder);
        }
        self.take(|session| {
            session.ending = !live;
            session.push(&louder)
        });
        Ok(if live { self.text() } else { String::new() })
    }

    fn wanted(&self) -> f32 {
        (LOUD / loudest(&self.peaks).max(1e-6)).clamp(1.0, MOST)
    }

    /// A piece turned up by what was heard so far; the change goes over 10 ms, or it would click.
    fn louder(&mut self, sound: &[f32]) -> Vec<f32> {
        let next = self.wanted();
        let before = if self.gain == 0.0 { next } else { self.gain };
        self.gain = next;
        let gain = |i: usize| before + (next - before) * (i as f32 / 160.0).min(1.0);
        sound.iter().enumerate().map(|(i, x)| (x * gain(i)).clamp(-1.0, 1.0)).collect()
    }

    fn take(&mut self, step: impl FnOnce(&mut Session<'static>) -> Vec<Event>) {
        let Some(session) = &mut self.session else { return };
        for event in step(session) {
            match event {
                Event::Commit(words) => {
                    self.fixed.extend(words);
                    self.open.clear();
                }
                Event::Partial { open, tail } => {
                    self.open = open;
                    self.open.extend(tail);
                }
                _ => {}
            }
        }
    }

    fn text(&self) -> String {
        self.without_first(self.fixed.iter().chain(&self.open))
    }

    /// All words. When only quiet came after the last live words, these are the same ones, at once.
    pub fn finish(&mut self) -> String {
        self.take(Session::finish);
        let mut text = self.text();
        if text.is_empty() {
            text = self.again().unwrap_or_default();
        }
        self.forget();
        text
    }

    /// What a short sound says when it is heard AGAIN times; only words heard the same at least twice.
    fn again(&self) -> Option<String> {
        if self.sound.len() > MOST_KEPT {
            return None;
        }
        // The part with a voice in it, and a little around it.
        let peaks: Vec<f32> = self.sound.chunks(FRAME).map(|frame| frame.iter().fold(0.0, |a: f32, x| x.abs().max(a))).collect();
        let voice = loudest(&peaks) * 0.1;
        let (from, to) = (peaks.iter().position(|&x| x > voice)?, peaks.iter().rposition(|&x| x > voice)? + 1);
        let sound = &self.sound[from.saturating_sub(8) * FRAME..((to + 8) * FRAME).min(self.sound.len())];
        if sound.len() > SHORT {
            return None;
        }
        let mut session = self.session().ok()?;
        session.ending = true;
        let mut events = vec![];
        for _ in 0..AGAIN {
            events.extend(session.push(sound));
            events.extend(session.push(&[0.0; PAUSE]));
        }
        events.extend(session.finish());
        let words: Vec<Word> = events.into_iter().filter_map(|e| if let Event::Commit(words) = e { Some(words) } else { None }).flatten().collect();
        let step = (sound.len() + PAUSE) as f32 / 16000.0;
        let heard: Vec<String> = (0..AGAIN)
            .map(|i| join(words.iter().filter(|w| ((w.start + w.end) / 2.0 / step) as usize == i)).trim_matches([' ', ',', '.', '។']).to_string())
            .collect();
        (0..AGAIN).find(|&i| !heard[i].is_empty() && heard[i + 1..].contains(&heard[i])).map(|i| heard[i].clone())
    }

    pub fn forget(&mut self) {
        self.session = None;
        self.fixed.clear();
        self.open.clear();
        self.peaks.clear();
        self.sound.clear();
        self.gain = 0.0;
    }

    fn without_first<'a>(&self, words: impl Iterator<Item = &'a Word> + Clone) -> String {
        let text = join(words.clone());
        if let Some(rest) = FIRST.iter().find_map(|first| text.strip_prefix(first)) {
            return rest.trim_start_matches([' ', ',', '.', '។']).to_string();
        }
        // Not all of it written yet: nothing of the seller either.
        if FIRST[0].starts_with(text.as_str()) {
            return String::new();
        }
        // Heard as something else: by its time.
        let end = self.first.len() as f32 / 16000.0;
        join(words.filter(|w| (w.start + w.end) / 2.0 >= end))
    }
}

impl Drop for Voice {
    fn drop(&mut self) {
        self.session = None;
        // SAFETY: from Box::into_raw, and nothing borrows it any more.
        drop(unsafe { Box::from_raw(self.models) });
    }
}

/// The loudest of these but for two: a knock on the phone is no voice.
fn loudest(all: &[f32]) -> f32 {
    let mut top = [0f32; 3];
    for &x in all {
        if x > top[2] {
            top[2] = x;
            top.sort_by(|a, b| b.total_cmp(a));
        }
    }
    if all.len() < 10 { top[0] } else { top[2] }
}

fn join<'a>(words: impl Iterator<Item = &'a Word>) -> String {
    let mut out = String::new();
    for word in words {
        if !word.join && !out.is_empty() {
            out.push(' ');
        }
        out.push_str(&word.text);
    }
    out
}

fn give(text: Result<String, String>) -> *mut c_char {
    match text {
        Ok(text) => CString::new(text.replace('\0', "")).map_or(std::ptr::null_mut(), CString::into_raw),
        Err(_) => std::ptr::null_mut(),
    }
}

/// Runs `work`; a panic in it becomes an error, so the app says "try again" instead of closing.
fn guard<T>(work: impl FnOnce() -> Result<T, String>) -> Result<T, String> {
    catch_unwind(AssertUnwindSafe(work)).unwrap_or_else(|_| Err("panic".into()))
}

/// guard() for a round: one that panicked is dropped, for its session may be half done.
fn guard_round(voice: &mut Voice, work: impl FnOnce(&mut Voice) -> Result<String, String>) -> *mut c_char {
    let text = guard(|| work(voice));
    if text.is_err() {
        let _ = guard(|| Ok(voice.forget()));
    }
    give(text)
}

/// # Safety
/// Paths end in NUL; `first` holds `n` samples. Null when a model does not load.
#[unsafe(no_mangle)]
pub unsafe extern "C" fn voice_open(asr: *const c_char, vad: *const c_char, first: *const f32, n: usize, threads: usize) -> *mut Voice {
    let path = |p| unsafe { CStr::from_ptr(p) }.to_str().map_err(|e| e.to_string());
    let first = unsafe { std::slice::from_raw_parts(first, n) }.to_vec();
    let voice = path(asr).and_then(|asr| path(vad).and_then(|vad| guard(|| Voice::open(asr, vad, first, threads))));
    voice.map_or(std::ptr::null_mut(), |v| Box::into_raw(Box::new(v)))
}

/// # Safety
/// `voice` is from voice_open; `sound` holds `n` samples. Free the text with voice_free_text.
#[unsafe(no_mangle)]
pub unsafe extern "C" fn voice_hear(voice: *mut Voice, sound: *const f32, n: usize, live: bool) -> *mut c_char {
    let sound = unsafe { std::slice::from_raw_parts(sound, n) };
    guard_round(unsafe { &mut *voice }, |v| v.hear(sound, live))
}

/// # Safety
/// `voice` is from voice_open; `names` ends in NUL, one name on each line.
#[unsafe(no_mangle)]
pub unsafe extern "C" fn voice_names(voice: *mut Voice, names: *const c_char) {
    let names = unsafe { CStr::from_ptr(names) }.to_string_lossy();
    unsafe { &mut *voice }.names(names.lines().map(str::to_string).collect());
}

/// # Safety
/// As voice_hear.
#[unsafe(no_mangle)]
pub unsafe extern "C" fn voice_finish(voice: *mut Voice) -> *mut c_char {
    guard_round(unsafe { &mut *voice }, |v| Ok(v.finish()))
}

/// # Safety
/// `voice` is from voice_open.
#[unsafe(no_mangle)]
pub unsafe extern "C" fn voice_forget(voice: *mut Voice) {
    let voice = unsafe { &mut *voice };
    let _ = guard(|| Ok(voice.forget()));
}

/// # Safety
/// `voice` is from voice_open and not used again.
#[unsafe(no_mangle)]
pub unsafe extern "C" fn voice_close(voice: *mut Voice) {
    let voice = unsafe { Box::from_raw(voice) };
    let _ = guard(|| Ok(drop(voice)));
}

/// # Safety
/// `text` is from voice_hear or voice_finish, or null.
#[unsafe(no_mangle)]
pub unsafe extern "C" fn voice_free_text(text: *mut c_char) {
    if !text.is_null() {
        drop(unsafe { CString::from_raw(text) });
    }
}

#[cfg(test)]
mod tests {
    use super::guard;

    #[test]
    fn a_panic_is_an_error() {
        assert_eq!(guard(|| Ok(1)), Ok(1));
        assert!(guard::<()>(|| panic!("in TinyASR")).is_err());
    }
}

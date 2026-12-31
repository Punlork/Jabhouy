//! What the app needs of TinyASR: sound in, all words so far out. jni.c hands it to Kotlin (Tiny.kt).
//!
//! TinyASR writes nothing for many short words said alone. So, like Kiri, it always hears a recording of `FIRST`
//! before the seller; that word is taken out of the text again.
use std::ffi::{CStr, CString, c_char};
use std::panic::{AssertUnwindSafe, catch_unwind};
use tinyasr::{Event, Models, Options, Session, Transcription, Word};

/// The recorded word, and what TinyASR makes of it at times.
const FIRST: [&str; 3] = ["តម្លៃ", "តម្លែក", "កម្លែក"];

pub struct Voice {
    // Before `models`, which it borrows.
    session: Option<Session<'static>>,
    models: *mut Models,
    first: Vec<f32>,
    /// All sound of this round, with the first word: finish() reads it again as a whole.
    sound: Vec<f32>,
    fixed: Vec<Word>,
    open: Vec<Word>,
}

impl Voice {
    pub fn open(asr: &str, vad: &str, first: Vec<f32>, threads: usize) -> Result<Voice, String> {
        let mut models = Models::load_file(asr, vad)?;
        models.set_threads(threads);
        Ok(Voice { session: None, models: Box::into_raw(Box::new(models)), first, sound: vec![], fixed: vec![], open: vec![] })
    }

    fn models(&self) -> &'static Models {
        // SAFETY: freed only in drop, after the session.
        unsafe { &*self.models }
    }

    /// The next piece of 16 kHz mono sound; all words so far, the last ones may still change.
    pub fn hear(&mut self, sound: &[f32]) -> Result<String, String> {
        if self.session.is_none() {
            let start = std::time::Instant::now();
            let clock = move || start.elapsed().as_secs_f64();
            let options = Options { clock: Some(Box::new(clock)), beam: 1, low_cpu: true, ..Default::default() };
            self.session = Some(Session::new(self.models(), "km", options)?);
            let first = self.first.clone();
            self.take(&first);
        }
        self.take(sound);
        Ok(self.without_first(self.fixed.iter().chain(&self.open)))
    }

    fn take(&mut self, sound: &[f32]) {
        self.sound.extend_from_slice(sound);
        let Some(session) = &mut self.session else { return };
        for event in session.push(sound) {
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

    /// All words, from one careful pass over the whole sound: better than what was written live.
    pub fn finish(&mut self) -> Result<String, String> {
        let sound = std::mem::take(&mut self.sound);
        self.forget();
        if sound.is_empty() {
            return Ok(String::new());
        }
        let mut all = Transcription::new(self.models(), "km", 4)?;
        all.push(&sound);
        all.finish();
        let words: Vec<Word> = all.flatten().collect();
        Ok(self.without_first(words.iter()))
    }

    pub fn forget(&mut self) {
        self.session = None;
        self.sound.clear();
        self.fixed.clear();
        self.open.clear();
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
pub unsafe extern "C" fn voice_hear(voice: *mut Voice, sound: *const f32, n: usize) -> *mut c_char {
    let sound = unsafe { std::slice::from_raw_parts(sound, n) };
    guard_round(unsafe { &mut *voice }, |v| v.hear(sound))
}

/// # Safety
/// As voice_hear.
#[unsafe(no_mangle)]
pub unsafe extern "C" fn voice_finish(voice: *mut Voice) -> *mut c_char {
    guard_round(unsafe { &mut *voice }, Voice::finish)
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

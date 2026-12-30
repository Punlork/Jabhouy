//! What the app needs of TinyASR: sound in, all words so far out. jni.c hands it to Kotlin (Tiny.kt).
//!
//! TinyASR writes nothing for many short words said alone. So, like Kiri, it always hears a recording of `FIRST`
//! before the seller; that word is taken out of the text again.
use std::ffi::{CStr, CString, c_char};
use tinyasr::{Event, Models, Options, Session, Transcription, Word};

/// The recorded word, and what TinyASR makes of it at times.
const FIRST: [&str; 3] = ["តម្លៃ", "តម្លែក", "កម្លែក"];

/// A pause this long (samples) starts the careful pass, so its words are mostly there when the seller stops.
const PAUSE: usize = 16000 * 3 / 10;
/// 40 ms, the piece in which loudness is measured.
const FRAME: usize = 640;
/// Quieter than this part of the loudest moment is no speech.
const QUIET: f32 = 0.08;

/// What the careful pass wrote, and how much of the sound it read.
struct Careful {
    text: String,
    until: usize,
}

pub struct Voice {
    // Before `models`, which it borrows.
    session: Option<Session<'static>>,
    models: *mut Models,
    first: Vec<f32>,
    /// All sound of this round, with the first word: finish() reads it again as a whole.
    sound: Vec<f32>,
    fixed: Vec<Word>,
    open: Vec<Word>,
    /// Loudness of the seller's sound, by FRAME.
    loud: Vec<f32>,
    careful: Option<Careful>,
}

impl Voice {
    pub fn open(asr: &str, vad: &str, first: Vec<f32>, threads: usize) -> Result<Voice, String> {
        let mut models = Models::load_file(asr, vad)?;
        models.set_threads(threads);
        Ok(Voice { session: None, models: Box::into_raw(Box::new(models)), first, sound: vec![], fixed: vec![], open: vec![], loud: vec![], careful: None })
    }

    fn models(&self) -> &'static Models {
        // SAFETY: freed only in drop, after the session.
        unsafe { &*self.models }
    }

    /// The next piece of 16 kHz mono sound; all words so far, the last ones may still change.
    /// Not `live`: the seller has stopped, so it is only kept for finish(), which writes it all.
    pub fn hear(&mut self, sound: &[f32], live: bool) -> Result<String, String> {
        if !live {
            if self.sound.is_empty() {
                self.sound.extend_from_slice(&self.first);
            }
            self.keep(sound);
            return Ok(String::new());
        }
        if self.session.is_none() {
            let start = std::time::Instant::now();
            let clock = move || start.elapsed().as_secs_f64();
            let options = Options { clock: Some(Box::new(clock)), beam: 1, low_cpu: true, ..Default::default() };
            self.session = Some(Session::new(self.models(), "km", options)?);
            let first = self.first.clone();
            self.sound.extend_from_slice(&first);
            self.take(&first);
        }
        self.keep(sound);
        self.take(sound);
        if self.spoke_since_careful() && self.quiet_from(self.sound.len().saturating_sub(PAUSE)) {
            let text = self.read_all()?;
            self.careful = Some(Careful { text, until: self.sound.len() });
        }
        let words = self.fixed.iter().chain(&self.open);
        let Some(careful) = &self.careful else { return Ok(self.without_first(words)) };
        // The careful words stay; the live ones go on after them.
        let end = careful.until as f32 / 16000.0;
        let more = join(words.filter(|w| (w.start + w.end) / 2.0 >= end));
        let space = if careful.text.is_empty() || more.is_empty() { "" } else { " " };
        Ok(format!("{}{space}{more}", careful.text))
    }

    fn keep(&mut self, sound: &[f32]) {
        self.sound.extend_from_slice(sound);
        let said = &self.sound[self.first.len()..];
        for frame in said[self.loud.len() * FRAME..].chunks_exact(FRAME) {
            self.loud.push((frame.iter().map(|x| x * x).sum::<f32>() / FRAME as f32).sqrt());
        }
    }

    /// No speech from this sample on.
    fn quiet_from(&self, sample: usize) -> bool {
        let Some(from) = sample.checked_sub(self.first.len()) else { return false };
        let limit = self.loud.iter().copied().fold(0.0, f32::max) * QUIET;
        self.loud[(from / FRAME).min(self.loud.len())..].iter().all(|&l| l < limit)
    }

    fn spoke_since_careful(&self) -> bool {
        !self.quiet_from(self.careful.as_ref().map_or(self.first.len(), |c| c.until))
    }

    fn take(&mut self, sound: &[f32]) {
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

    /// All words, from a careful pass over the whole sound: better than what was written live.
    pub fn finish(&mut self) -> Result<String, String> {
        let text = match self.careful.take() {
            Some(careful) if self.quiet_from(careful.until) => Ok(careful.text),
            _ if self.sound.is_empty() => Ok(String::new()),
            _ => self.read_all(),
        };
        self.forget();
        text
    }

    fn read_all(&self) -> Result<String, String> {
        let mut all = Transcription::new(self.models(), "km", 4)?;
        all.push(&self.sound);
        all.finish();
        let words: Vec<Word> = all.flatten().collect();
        Ok(self.without_first(words.iter()))
    }

    pub fn forget(&mut self) {
        self.session = None;
        self.sound.clear();
        self.fixed.clear();
        self.open.clear();
        self.loud.clear();
        self.careful = None;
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

/// # Safety
/// Paths end in NUL; `first` holds `n` samples. Null when a model does not load.
#[unsafe(no_mangle)]
pub unsafe extern "C" fn voice_open(asr: *const c_char, vad: *const c_char, first: *const f32, n: usize, threads: usize) -> *mut Voice {
    let path = |p| unsafe { CStr::from_ptr(p) }.to_str().map_err(|e| e.to_string());
    let first = unsafe { std::slice::from_raw_parts(first, n) }.to_vec();
    let voice = path(asr).and_then(|asr| path(vad).and_then(|vad| Voice::open(asr, vad, first, threads)));
    voice.map_or(std::ptr::null_mut(), |v| Box::into_raw(Box::new(v)))
}

/// # Safety
/// `voice` is from voice_open; `sound` holds `n` samples. Free the text with voice_free_text.
#[unsafe(no_mangle)]
pub unsafe extern "C" fn voice_hear(voice: *mut Voice, sound: *const f32, n: usize, live: bool) -> *mut c_char {
    let sound = unsafe { std::slice::from_raw_parts(sound, n) };
    give(unsafe { &mut *voice }.hear(sound, live))
}

/// # Safety
/// As voice_hear.
#[unsafe(no_mangle)]
pub unsafe extern "C" fn voice_finish(voice: *mut Voice) -> *mut c_char {
    give(unsafe { &mut *voice }.finish())
}

/// # Safety
/// `voice` is from voice_open.
#[unsafe(no_mangle)]
pub unsafe extern "C" fn voice_forget(voice: *mut Voice) {
    unsafe { &mut *voice }.forget();
}

/// # Safety
/// `voice` is from voice_open and not used again.
#[unsafe(no_mangle)]
pub unsafe extern "C" fn voice_close(voice: *mut Voice) {
    drop(unsafe { Box::from_raw(voice) });
}

/// # Safety
/// `text` is from voice_hear or voice_finish, or null.
#[unsafe(no_mangle)]
pub unsafe extern "C" fn voice_free_text(text: *mut c_char) {
    if !text.is_null() {
        drop(unsafe { CString::from_raw(text) });
    }
}

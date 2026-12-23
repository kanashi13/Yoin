//! Text utilities: normalization, WER, SRT/VTT export.

/// A transcribed segment with millisecond timing.
#[derive(Debug, Clone, PartialEq)]
pub struct TimedSegment {
    pub start_ms: u64,
    pub end_ms: u64,
    pub text: String,
}

/// Display/search normalization: Arabic ي/ك -> Persian ی/ک, unify digits.
/// Raw text must never be overwritten by this; apply only for display, search, WER.
pub fn normalize_display(s: &str) -> String {
    s.chars()
        .map(|c| match c {
            'ي' | 'ى' => 'ی',
            'ك' => 'ک',
            '٠'..='٩' => char::from_u32('0' as u32 + (c as u32 - '٠' as u32)).unwrap(),
            '۰'..='۹' => char::from_u32('0' as u32 + (c as u32 - '۰' as u32)).unwrap(),
            _ => c,
        })
        .collect()
}

/// Normalization used before WER: display normalization, drop punctuation,
/// lowercase Latin, treat ZWNJ (half-space) as a normal space.
pub fn normalize_for_wer(s: &str) -> String {
    let s = normalize_display(s);
    let mapped: String = s
        .chars()
        .map(|c| {
            if c == '\u{200C}' {
                ' '
            } else if c.is_alphanumeric() || c.is_whitespace() {
                c
            } else {
                ' '
            }
        })
        .collect();
    mapped
        .to_lowercase()
        .split_whitespace()
        .collect::<Vec<_>>()
        .join(" ")
}

/// Word error rate in percent (substitutions + deletions + insertions) / reference words.
pub fn wer(reference: &str, hypothesis: &str) -> f64 {
    let r: Vec<String> = normalize_for_wer(reference)
        .split(' ')
        .filter(|w| !w.is_empty())
        .map(String::from)
        .collect();
    let h: Vec<String> = normalize_for_wer(hypothesis)
        .split(' ')
        .filter(|w| !w.is_empty())
        .map(String::from)
        .collect();
    if r.is_empty() {
        return if h.is_empty() { 0.0 } else { 100.0 };
    }
    let mut prev: Vec<usize> = (0..=h.len()).collect();
    for i in 1..=r.len() {
        let mut cur = vec![i; h.len() + 1];
        for j in 1..=h.len() {
            let cost = if r[i - 1] == h[j - 1] { 0 } else { 1 };
            cur[j] = (prev[j] + 1).min(cur[j - 1] + 1).min(prev[j - 1] + cost);
        }
        prev = cur;
    }
    100.0 * prev[h.len()] as f64 / r.len() as f64
}

fn ts(ms: u64, sep: char) -> String {
    format!(
        "{:02}:{:02}:{:02}{}{:03}",
        ms / 3_600_000,
        ms / 60_000 % 60,
        ms / 1000 % 60,
        sep,
        ms % 1000
    )
}

pub fn to_srt(segs: &[TimedSegment]) -> String {
    let mut out = String::new();
    for (i, s) in segs.iter().enumerate() {
        out.push_str(&format!(
            "{}\n{} --> {}\n{}\n\n",
            i + 1,
            ts(s.start_ms, ','),
            ts(s.end_ms, ','),
            s.text.trim()
        ));
    }
    out
}

pub fn to_vtt(segs: &[TimedSegment]) -> String {
    let mut out = String::from("WEBVTT\n\n");
    for s in segs {
        out.push_str(&format!(
            "{} --> {}\n{}\n\n",
            ts(s.start_ms, '.'),
            ts(s.end_ms, '.'),
            s.text.trim()
        ));
    }
    out
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn arabic_letters_unified() {
        assert_eq!(normalize_display("كتاب علي"), "کتاب علی");
    }

    #[test]
    fn digits_unified() {
        assert_eq!(normalize_display("۱۲٣"), "123");
    }

    #[test]
    fn wer_ignores_punctuation_and_zwnj() {
        assert_eq!(wer("می‌روم، خانه.", "می روم خانه"), 0.0);
    }

    #[test]
    fn wer_counts_errors() {
        assert_eq!(wer("a b c d", "a x c"), 50.0);
    }

    #[test]
    fn srt_format() {
        let s = to_srt(&[TimedSegment {
            start_ms: 1500,
            end_ms: 3_661_001,
            text: "سلام".into(),
        }]);
        assert_eq!(s, "1\n00:00:01,500 --> 01:01:01,001\nسلام\n\n");
    }
}

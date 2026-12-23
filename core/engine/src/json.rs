//! Parsers for the JSON that tinyasr returns (see include/tinyasr.h). Times are seconds there, ms here.
use serde_json::Value;

use crate::{EngineError, Event, Segment, Word};

fn ms(v: Option<&Value>) -> u64 {
    (v.and_then(Value::as_f64).unwrap_or(0.0) * 1000.0)
        .round()
        .max(0.0) as u64
}

fn words(v: Option<&Value>) -> Vec<Word> {
    v.and_then(Value::as_array)
        .map(|a| {
            a.iter()
                .map(|w| Word {
                    text: w
                        .get("text")
                        .and_then(Value::as_str)
                        .unwrap_or("")
                        .to_string(),
                    start_ms: ms(w.get("start")),
                    end_ms: ms(w.get("end")),
                })
                .collect()
        })
        .unwrap_or_default()
}

/// Words are space-joined, except "\n" / "\n\n" words (paragraph formatting), which are inserted as-is.
pub fn join_words(ws: &[Word]) -> String {
    let mut out = String::new();
    for w in ws {
        let t = w.text.as_str();
        if !t.is_empty() && t.chars().all(|c| c == '\n') {
            out.push_str(t);
            continue;
        }
        if !out.is_empty() && !out.ends_with('\n') {
            out.push(' ');
        }
        out.push_str(t);
    }
    out
}

fn segment(ws: Vec<Word>) -> Option<Segment> {
    let first = ws.first()?.start_ms;
    let last = ws.last()?.end_ms;
    Some(Segment {
        start_ms: first,
        end_ms: last,
        text: join_words(&ws),
        words: ws,
    })
}

/// Parse the JSON array returned by tinyasr_session_push / tinyasr_session_finish.
pub fn parse_session_events(json: &str) -> Result<Vec<Event>, EngineError> {
    let v: Value = serde_json::from_str(json).map_err(|e| EngineError::Protocol(e.to_string()))?;
    let arr = v
        .as_array()
        .ok_or_else(|| EngineError::Protocol("expected a JSON array".into()))?;
    let mut out = Vec::new();
    for e in arr {
        match e.get("type").and_then(Value::as_str) {
            Some("commit") => {
                if let Some(s) = segment(words(e.get("words"))) {
                    out.push(Event::Final(s));
                }
            }
            Some("replace") => {
                if let Some(s) = segment(words(e.get("words"))) {
                    out.push(Event::Replace(vec![s]));
                }
            }
            Some("partial") => {
                let mut ws = words(e.get("open"));
                ws.extend(words(e.get("tail")));
                out.push(Event::Partial(join_words(&ws)));
            }
            Some("language") => {
                if let Some(l) = e.get("lang").and_then(Value::as_str) {
                    out.push(Event::Language(l.to_string()));
                }
            }
            _ => {} // "eou" and unknown types are not needed by the UI yet
        }
    }
    Ok(out)
}

/// Parse the JSON array returned by tinyasr_file_next: [{"text","start","end"}, ...].
pub fn parse_file_pieces(json: &str) -> Result<Vec<Segment>, EngineError> {
    let v: Value = serde_json::from_str(json).map_err(|e| EngineError::Protocol(e.to_string()))?;
    let arr = v
        .as_array()
        .ok_or_else(|| EngineError::Protocol("expected a JSON array".into()))?;
    Ok(arr
        .iter()
        .map(|p| Segment {
            start_ms: ms(p.get("start")),
            end_ms: ms(p.get("end")),
            text: p
                .get("text")
                .and_then(Value::as_str)
                .unwrap_or("")
                .to_string(),
            words: vec![],
        })
        .collect())
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn commit_becomes_final_segment() {
        let j = r#"[{"type":"commit","words":[{"text":"سلام،","start":0.52,"end":0.9},{"text":"دنیا","start":1.0,"end":1.4}]}]"#;
        let ev = parse_session_events(j).unwrap();
        match &ev[0] {
            Event::Final(s) => {
                assert_eq!((s.start_ms, s.end_ms), (520, 1400));
                assert_eq!(s.text, "سلام، دنیا");
                assert_eq!(s.words.len(), 2);
            }
            other => panic!("unexpected {other:?}"),
        }
    }

    #[test]
    fn partial_joins_open_and_tail() {
        let j = r#"[{"type":"partial","open":[{"text":"a","start":0,"end":1}],"tail":[{"text":"b...","start":1,"end":2}]}]"#;
        assert_eq!(
            parse_session_events(j).unwrap(),
            vec![Event::Partial("a b...".into())]
        );
    }

    #[test]
    fn language_and_unknown_events() {
        let j = r#"[{"type":"language","lang":"uk"},{"type":"eou","at":3.1,"p":0.93}]"#;
        assert_eq!(
            parse_session_events(j).unwrap(),
            vec![Event::Language("uk".into())]
        );
    }

    #[test]
    fn paragraph_words_not_space_padded() {
        let ws = vec![
            Word {
                text: "a".into(),
                start_ms: 0,
                end_ms: 1,
            },
            Word {
                text: "\n\n".into(),
                start_ms: 1,
                end_ms: 1,
            },
            Word {
                text: "b".into(),
                start_ms: 2,
                end_ms: 3,
            },
        ];
        assert_eq!(join_words(&ws), "a\n\nb");
    }

    #[test]
    fn file_pieces() {
        let p = parse_file_pieces(r#"[{"text":"hi","start":1.5,"end":2.25}]"#).unwrap();
        assert_eq!(
            (p[0].start_ms, p[0].end_ms, p[0].text.as_str()),
            (1500, 2250, "hi")
        );
    }

    #[test]
    fn bad_json_is_error() {
        assert!(parse_session_events("not json").is_err());
        assert!(parse_session_events("{}").is_err());
    }
}

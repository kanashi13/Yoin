# Third-party licenses

Initial list from the project design; to be regenerated and verified from the actual dependency tree (`cargo-deny` / `cargo-about` for Rust, Flutter's license registry for Dart) before every release.

| Component | License | Notes |
| --- | --- | --- |
| tinyasr and its models (`models/`) | GPL-3.0-or-later | https://github.com/dkaraush/tinyasr — the whole app is therefore GPL-3.0-or-later |
| Training data (YODAS v3) | CC BY 3.0 | Attribution required (About page) |
| Silero VAD | MIT | https://github.com/snakers4/silero-vad |
| Symphonia | MPL-2.0 | Compatible with GPL |
| rubato | MIT | |
| Flutter / Dart | BSD-3-Clause | |
| Vazirmatn, JetBrains Mono | OFL-1.1 | Bundling with the app is allowed |

Licenses of the Rust crates other than the above (clap, serde_json, sha2, flate2, thiserror, ...) are permissive (MIT/Apache-2.0) and will be listed automatically.

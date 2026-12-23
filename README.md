# Yoin 余韻

**Your Voice, Our Transcription.**

Yoin is an offline-first speech transcription app built with Flutter and Rust. It is designed to turn recorded audio into readable text while keeping the recognition workflow local to your device.

<p align="center">
  <img src="assets/yoin-preview.png" alt="Yoin desktop interface preview" width="100%">
</p>

## Highlights

- **Offline speech recognition** — run transcription locally without relying on a cloud transcription service.
- **Persian and English models** — bundled recognition models for Persian and mixed Persian–English audio.
- **Audio file transcription** — import supported audio files and convert speech into text.
- **Transcript history** — keep transcription projects and review previous results.
- **Export** — save transcripts as TXT or SRT.
- **Flutter + Rust architecture** — Flutter provides the interface while the Rust core handles audio and transcription tasks.

## Supported audio formats

The file picker is configured for:

`WAV` · `MP3` · `FLAC` · `OGG` · `M4A` · `AAC` · `MP4`

Actual codec support can depend on the audio backend and platform.

## Project structure

```text
Yoin/
├── app/          # Flutter application
├── core/         # Rust workspace: audio, engine, models, bridge, CLI
├── design/       # Design tokens
├── docs/         # Architecture and build documentation
├── scripts/      # Development and utility scripts
├── third_party/  # Third-party dependencies (Git submodules)
└── tools/        # Model and benchmarking tools
```

## Tech stack

- [Flutter](https://flutter.dev/) / Dart
- [Rust](https://www.rust-lang.org/)
- [tinyasr](https://github.com/dkaraush/tinyasr) (Git submodule)
- SQLite via Drift for local project/history storage

## Getting started

### Prerequisites

Install Flutter, the Rust toolchain, and the platform-specific build dependencies.

### Flutter app

```bash
cd app
flutter pub get
flutter test
```

### Rust core

```bash
cd core
cargo test --workspace
```

For platform-specific setup and detailed build instructions, see [docs/BUILDING.md](docs/BUILDING.md).

### Clone with submodules

Clone the repository together with its third-party submodules:

```bash
git clone --recurse-submodules https://github.com/kanashi13/Yoin.git
cd Yoin
```

If you already cloned the repository without submodules:

```bash
git submodule update --init --recursive
```

## Privacy

Yoin is designed for local, offline transcription. Audio processing and storage behavior may vary by feature and platform; review [PRIVACY.md](PRIVACY.md) for the project's privacy notes.

## License

This project is licensed under the **GNU General Public License v3.0**. See [LICENSE](LICENSE).

---

<p align="center">
  Made with care by <a href="https://github.com/kanashi13">Kanashi</a>
</p>

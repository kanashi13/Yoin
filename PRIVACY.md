# Privacy

Yoin processes everything on your device.

- No telemetry, no accounts, no analytics, no cloud processing.
- The only network use is the one-time download of the speech model on first run (with resume and SHA-256 check). You can import the model file manually and use Yoin fully offline.
- Recorded audio is **not kept** by default. If you turn on "keep audio", it is stored locally as 16 kHz mono WAV (about 1.9 MB per minute).
- Transcripts, history and settings are stored in a local SQLite database on your device.

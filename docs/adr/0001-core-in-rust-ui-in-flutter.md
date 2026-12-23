# ADR-0001: Rust core, Flutter UI
Status: accepted

Context: the Python/CustomTkinter + KivyMD plan had high risk for Persian UI, animation and Android.
Decision: one shared Rust core, one Flutter UI for Windows and Android, connected by flutter_rust_bridge.
Consequences: native RTL/shaping; one UI codebase; Dart learning cost. Fallback: PySide6 (Windows) + Kotlin (Android) over the same core.

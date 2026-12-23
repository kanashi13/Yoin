class TranscriptSegment {
  const TranscriptSegment({
    required this.text,
    required this.startMs,
    required this.endMs,
  });

  final String text;
  final int startMs;
  final int endMs;

  TranscriptSegment copyWith({
    String? text,
    int? startMs,
    int? endMs,
  }) {
    return TranscriptSegment(
      text: text ?? this.text,
      startMs: startMs ?? this.startMs,
      endMs: endMs ?? this.endMs,
    );
  }
}
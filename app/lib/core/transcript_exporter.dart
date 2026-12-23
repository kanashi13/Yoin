import '../models/transcript_segment.dart';

class TranscriptExporter {
  static String toTxt(List<TranscriptSegment> segments) {
    final buffer = StringBuffer();
    var hasText = false;
    var lastChar = '';

    for (final segment in segments) {
      final text = segment.text;
      if (text.isEmpty) continue;

      if (hasText &&
          !RegExp(r'\s$').hasMatch(lastChar) &&
          !RegExp(r'^\s').hasMatch(text)) {
        buffer.write(' ');
      }

      buffer.write(text);
      lastChar = text[text.length - 1];
      hasText = true;
    }

    return buffer.toString();
  }

  static String toSrt(List<TranscriptSegment> segments) {
    final buffer = StringBuffer();
    var index = 1;

    for (final segment in segments) {
      final text = segment.text.trim();
      if (text.isEmpty) continue;

      buffer.writeln(index++);
      buffer.writeln(
        '${_formatTimestamp(segment.startMs)} --> '
        '${_formatTimestamp(segment.endMs)}',
      );
      buffer.writeln(text);
      buffer.writeln();
    }

    return buffer.toString();
  }

  static String _formatTimestamp(int milliseconds) {
    final ms = milliseconds < 0 ? 0 : milliseconds;

    final hours = ms ~/ 3600000;
    final minutes = (ms % 3600000) ~/ 60000;
    final seconds = (ms % 60000) ~/ 1000;
    final millis = ms % 1000;

    return '${hours.toString().padLeft(2, '0')}:'
        '${minutes.toString().padLeft(2, '0')}:'
        '${seconds.toString().padLeft(2, '0')},'
        '${millis.toString().padLeft(3, '0')}';
  }
}

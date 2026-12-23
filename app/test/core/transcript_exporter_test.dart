import 'package:flutter_test/flutter_test.dart';
import 'package:yoin/core/transcript_exporter.dart';
import 'package:yoin/models/transcript_segment.dart';

void main() {
  group('TranscriptExporter', () {
    final segments = [
      const TranscriptSegment(
        text: 'سلام',
        startMs: 1500,
        endMs: 3000,
      ),
      const TranscriptSegment(
        text: 'دنیا',
        startMs: 3661001,
        endMs: 3665000,
      ),
    ];

    test('exports plain TXT with correct spacing', () {
      expect(
        TranscriptExporter.toTxt(segments),
        'سلام دنیا',
      );
    });

    test('exports valid SRT timestamps and numbering', () {
      expect(
        TranscriptExporter.toSrt(segments),
        '1\n'
        '00:00:01,500 --> 00:00:03,000\n'
        'سلام\n\n'
        '2\n'
        '01:01:01,001 --> 01:01:05,000\n'
        'دنیا\n\n',
      );
    });

    test('skips empty segments and keeps numbering sequential', () {
      final input = [
        const TranscriptSegment(text: '', startMs: 0, endMs: 1000),
        const TranscriptSegment(
          text: 'متن',
          startMs: 1000,
          endMs: 2000,
        ),
      ];

      expect(
        TranscriptExporter.toSrt(input),
        '1\n'
        '00:00:01,000 --> 00:00:02,000\n'
        'متن\n\n',
      );
    });

    test('preserves raw text in TXT', () {
      const input = [
        TranscriptSegment(
          text: '  متن خام  ',
          startMs: 0,
          endMs: 1000,
        ),
      ];

      expect(TranscriptExporter.toTxt(input), '  متن خام  ');
    });
  });
}

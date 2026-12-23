import 'dart:io';

import 'package:flutter/services.dart' show rootBundle;
import 'package:path_provider/path_provider.dart';

class ModelAssets {
  static Future<String> ensureModels() async {
    final base = await getApplicationSupportDirectory();
    final dir = Directory('${base.path}/models');
    await dir.create(recursive: true);

    await _ensure(dir, 'en-fa.tzf.gz', 'en-fa.tzf');
    await _ensure(dir, 'fa.tzf.gz', 'fa.tzf');
    await _ensure(dir, 'silero_vad.onnx.gz', 'silero_vad.onnx');

    return dir.path;
  }

  static Future<void> _ensure(Directory dir, String gzName, String outName) async {
    final out = File('${dir.path}/$outName');
    if (out.existsSync() && out.lengthSync() > 0) return;

    final data = await rootBundle.load('assets/models/$gzName');
    final raw = data.buffer.asUint8List();
    final decoded = gzip.decode(raw);
    await out.writeAsBytes(decoded, flush: true);
  }
}
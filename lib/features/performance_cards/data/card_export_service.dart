import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

/// Captures 1080x1350 PNG graphics and exports/shares them on Android & iOS.
abstract final class CardExportService {
  static Future<Uint8List> capturePngBytes(GlobalKey boundaryKey) async {
    final boundary = boundaryKey.currentContext?.findRenderObject()
        as RenderRepaintBoundary?;
    if (boundary == null) {
      throw StateError('Performance card boundary is not rendered yet.');
    }

    final logicalWidth = boundary.size.width;
    final pixelRatio = logicalWidth > 0 ? (1080.0 / logicalWidth) : 1.0;

    final image = await boundary.toImage(pixelRatio: pixelRatio);
    final byteData = await image.toByteData(format: ui.ImageByteFormat.png);
    if (byteData == null) {
      throw StateError('Failed to encode PNG bytes.');
    }
    return byteData.buffer.asUint8List();
  }

  static Future<String> savePngToDevice({
    required Uint8List bytes,
    required String fileName,
  }) async {
    Directory targetDir;
    if (Platform.isAndroid) {
      final downloads = Directory('/storage/emulated/0/Download');
      targetDir = await downloads.exists()
          ? downloads
          : await getApplicationDocumentsDirectory();
    } else {
      targetDir = await getApplicationDocumentsDirectory();
    }

    final file = File('${targetDir.path}/$fileName');
    await file.writeAsBytes(bytes, flush: true);
    return file.path;
  }

  static Future<void> shareCard({
    required Uint8List bytes,
    required String fileName,
    required String shareText,
  }) async {
    final tempDir = await getTemporaryDirectory();
    final file = File('${tempDir.path}/$fileName');
    await file.writeAsBytes(bytes, flush: true);

    await SharePlus.instance.share(
      ShareParams(
        files: [XFile(file.path, mimeType: 'image/png')],
        text: shareText,
      ),
    );
  }
}

import 'dart:io';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';

/// Saves bytes through the platform "save as" dialog.
///
/// On Android/iOS/web file_picker requires the bytes up front and writes the
/// file itself; on desktop it only returns a path that we write to.
class FileSaveService {
  /// Returns true when a file was saved, false when the user cancelled.
  static Future<bool> save({
    required String dialogTitle,
    required String fileName,
    required String extension,
    required Uint8List bytes,
  }) async {
    final path = await FilePicker.platform.saveFile(
      dialogTitle: dialogTitle,
      fileName: fileName,
      type: FileType.custom,
      allowedExtensions: [extension],
      bytes: bytes,
    );
    if (path == null) return false;
    final writesItself = kIsWeb || Platform.isAndroid || Platform.isIOS;
    if (!writesItself) {
      await File(path).writeAsBytes(bytes, flush: true);
    }
    return true;
  }
}

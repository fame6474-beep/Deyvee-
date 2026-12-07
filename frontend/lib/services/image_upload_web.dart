// ignore_for_file: avoid_web_libraries_in_flutter, deprecated_member_use
import 'dart:async';
import 'dart:html' as html;
import 'dart:typed_data';

class PickedDishImage {
  final String filename;
  final Uint8List bytes;

  const PickedDishImage({required this.filename, required this.bytes});
}

/// Opens browser file picker and returns raw bytes for disk upload (never stores base64 in DB).
Future<PickedDishImage?> pickLocalImageFile() {
  final completer = Completer<PickedDishImage?>();
  final input = html.FileUploadInputElement()..accept = 'image/*';
  input.click();

  input.onChange.listen((_) {
    final files = input.files;
    if (files == null || files.isEmpty) {
      if (!completer.isCompleted) completer.complete(null);
      return;
    }
    final file = files.first;
    final reader = html.FileReader();
    reader.readAsArrayBuffer(file);
    reader.onLoadEnd.listen((_) {
      try {
        final result = reader.result;
        if (result is Uint8List) {
          if (!completer.isCompleted) {
            completer.complete(
              PickedDishImage(filename: file.name, bytes: result),
            );
          }
        } else if (result is ByteBuffer) {
          if (!completer.isCompleted) {
            completer.complete(
              PickedDishImage(
                filename: file.name,
                bytes: result.asUint8List(),
              ),
            );
          }
        } else {
          if (!completer.isCompleted) completer.complete(null);
        }
      } catch (_) {
        if (!completer.isCompleted) completer.complete(null);
      }
    });
    reader.onError.listen((_) {
      if (!completer.isCompleted) completer.complete(null);
    });
  });

  return completer.future;
}

import 'dart:async';
import 'dart:typed_data';

class PickedDishImage {
  final String filename;
  final Uint8List bytes;

  const PickedDishImage({required this.filename, required this.bytes});
}

/// Fallback stub for non-web platforms.
Future<PickedDishImage?> pickLocalImageFile() async => null;

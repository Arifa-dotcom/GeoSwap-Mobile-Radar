import 'dart:io';

import 'package:flutter_image_compress/flutter_image_compress.dart';
import 'package:path_provider/path_provider.dart';

Future<File> compressImage(XFile pickedFile) async {
  final directory = await getTemporaryDirectory();
  final outputPath =
      '${directory.path}${Platform.pathSeparator}geoswap_${DateTime.now().microsecondsSinceEpoch}.jpg';
  final compressed = await FlutterImageCompress.compressAndGetFile(
    pickedFile.path,
    outputPath,
    quality: 82,
    minWidth: 1280,
    minHeight: 1280,
    format: CompressFormat.jpeg,
  );
  if (compressed == null) {
    throw const FileSystemException('Image compression failed');
  }
  return File(compressed.path);
}

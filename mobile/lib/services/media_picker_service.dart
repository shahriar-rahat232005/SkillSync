import 'dart:io';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:image_picker/image_picker.dart';

import 'api_service.dart';

class SelectedMedia {
  final String fileName;
  final Uint8List bytes;
  final String mimeType;

  const SelectedMedia({
    required this.fileName,
    required this.bytes,
    required this.mimeType,
  });

  int get sizeBytes => bytes.lengthInBytes;

  bool get isImage => mimeType.startsWith('image/');

  bool get isPdf => mimeType == 'application/pdf';
}

class MediaPickerService {
  static final ImagePicker _imagePicker = ImagePicker();

  static const int maxImageSize = 5 * 1024 * 1024;

  static const int maxAttachmentSize = 10 * 1024 * 1024;

  static const List<String> allowedExtensions = [
    'jpg',
    'jpeg',
    'png',
    'webp',
    'pdf',
  ];

  // Select a profile picture or project cover image.
  static Future<SelectedMedia?> pickImage({
    ImageSource source = ImageSource.gallery,
  }) async {
    final file = await _imagePicker.pickImage(
      source: source,
      maxWidth: 1920,
      maxHeight: 1920,
      imageQuality: 85,
    );

    if (file == null) {
      return null;
    }

    final size = await file.length();

    if (size > maxImageSize) {
      throw const ApiException('Image size must not exceed 5 MB.');
    }

    final bytes = await file.readAsBytes();

    return _validateMedia(fileName: file.name, bytes: bytes, imageOnly: true);
  }

  // Select a PDF or image attachment.
  static Future<SelectedMedia?> pickAttachment() async {
    final files = await FilePicker.pickFiles(
      type: FileType.custom,
      allowedExtensions: allowedExtensions,
    );

    if (files.isEmpty) {
      return null;
    }

    if (files.length != 1) {
      throw const ApiException('Please select one attachment at a time.');
    }

    final file = files.first;
    final path = file.path;

    if (path == null || path.isEmpty) {
      throw const ApiException('Unable to access the selected file.');
    }

    final localFile = File(path);

    if (!await localFile.exists()) {
      throw const ApiException('The selected file could not be found.');
    }

    if (await localFile.length() > maxAttachmentSize) {
      throw const ApiException('Attachment size must not exceed 10 MB.');
    }

    final bytes = await localFile.readAsBytes();

    return _validateMedia(fileName: file.name, bytes: bytes, imageOnly: false);
  }

  // Validate file contents and size.
  static SelectedMedia _validateMedia({
    required String fileName,
    required Uint8List bytes,
    required bool imageOnly,
  }) {
    if (bytes.isEmpty) {
      throw const ApiException('The selected file is empty.');
    }

    final maxSize = imageOnly ? maxImageSize : maxAttachmentSize;

    if (bytes.lengthInBytes > maxSize) {
      throw ApiException(
        imageOnly
            ? 'Image size must not exceed 5 MB.'
            : 'Attachment size must not exceed 10 MB.',
      );
    }

    final mimeType = _detectMimeType(bytes);

    if (mimeType == null) {
      throw const ApiException('Unsupported or invalid file format.');
    }

    if (imageOnly && !mimeType.startsWith('image/')) {
      throw const ApiException('Only JPEG, PNG and WebP images are allowed.');
    }

    return SelectedMedia(fileName: fileName, bytes: bytes, mimeType: mimeType);
  }

  // Check whether bytes begin with a specific signature.
  static bool _startsWith(Uint8List bytes, List<int> signature) {
    if (bytes.length < signature.length) {
      return false;
    }

    for (var i = 0; i < signature.length; i++) {
      if (bytes[i] != signature[i]) {
        return false;
      }
    }

    return true;
  }

  // Detect MIME type using the actual file signature.
  static String? _detectMimeType(Uint8List bytes) {
    // JPEG
    if (_startsWith(bytes, [0xff, 0xd8, 0xff])) {
      return 'image/jpeg';
    }

    // PNG
    if (_startsWith(bytes, [0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a])) {
      return 'image/png';
    }

    // WebP
    if (bytes.length >= 12 &&
        String.fromCharCodes(bytes.sublist(0, 4)) == 'RIFF' &&
        String.fromCharCodes(bytes.sublist(8, 12)) == 'WEBP') {
      return 'image/webp';
    }

    // PDF
    if (_startsWith(bytes, [0x25, 0x50, 0x44, 0x46, 0x2d])) {
      return 'application/pdf';
    }

    return null;
  }
}

import 'dart:typed_data';

/// Non-web platforms: download is not implemented.
/// The UI layer checks [supportsDownload] before calling this.
void downloadFile(String filename, Uint8List bytes, String mimeType) {
  throw UnsupportedError('File download is only supported on Flutter Web.');
}

import 'dart:typed_data';
import 'certificate_ocr_stub.dart'
    if (dart.library.js_interop) 'certificate_ocr_web.dart' as impl;

class CertificateExtractionResult {
  final String text;
  final double confidence; // 0 to 100
  final String source; // 'pdf-text', 'pdf-ocr', 'image-ocr', 'plain-text', 'unsupported', 'error'
  final String? error;

  const CertificateExtractionResult({
    required this.text,
    required this.confidence,
    required this.source,
    this.error,
  });

  bool get hasReadableText => text.trim().isNotEmpty;
}

class CertificateOcrService {
  static Future<CertificateExtractionResult> extractText({
    required Uint8List bytes,
    String? extension,
    String? mimeType,
  }) {
    return impl.extractCertificateTextImpl(
      bytes: bytes,
      extension: extension,
      mimeType: mimeType,
    );
  }
}

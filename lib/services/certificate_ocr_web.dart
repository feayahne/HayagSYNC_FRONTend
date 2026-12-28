import 'dart:convert';
import 'dart:js_interop';
import 'dart:typed_data';
import 'certificate_ocr_service.dart';

@JS('hayagExtractCertificateText')
external JSPromise<JSString> _hayagExtractCertificateText(
  JSString base64Data,
  JSString mimeType,
  JSString extension,
);

String _inferMimeType(String? mimeType, String? extension) {
  if (mimeType != null && mimeType.trim().isNotEmpty) return mimeType.trim();
  switch ((extension ?? '').toLowerCase().replaceAll('.', '')) {
    case 'pdf':
      return 'application/pdf';
    case 'png':
      return 'image/png';
    case 'jpg':
    case 'jpeg':
      return 'image/jpeg';
    case 'webp':
      return 'image/webp';
    case 'bmp':
      return 'image/bmp';
    case 'gif':
      return 'image/gif';
    case 'tif':
    case 'tiff':
      return 'image/tiff';
    case 'txt':
      return 'text/plain';
    default:
      return '';
  }
}

Future<CertificateExtractionResult> extractCertificateTextImpl({
  required Uint8List bytes,
  String? extension,
  String? mimeType,
}) async {
  try {
    final base64Data = base64Encode(bytes);
    final ext = (extension ?? '').toLowerCase().replaceAll('.', '');
    final inferredMime = _inferMimeType(mimeType, ext);

    final jsResult = await _hayagExtractCertificateText(
      base64Data.toJS,
      inferredMime.toJS,
      ext.toJS,
    ).toDart;

    final decoded = jsonDecode(jsResult.toDart) as Map<String, dynamic>;
    return CertificateExtractionResult(
      text: (decoded['text'] ?? '').toString(),
      confidence: (decoded['confidence'] is num)
          ? (decoded['confidence'] as num).toDouble()
          : 0.0,
      source: (decoded['source'] ?? 'unknown').toString(),
      error: decoded['error']?.toString(),
    );
  } catch (e) {
    return CertificateExtractionResult(
      text: '',
      confidence: 0,
      source: 'error',
      error: 'Unable to run document OCR scanner: ${e.toString()}',
    );
  }
}

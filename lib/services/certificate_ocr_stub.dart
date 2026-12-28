import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'certificate_ocr_service.dart';

/// Non-web implementation:
/// - Reads plain text files directly.
/// - Attempts basic embedded text extraction from digital PDFs (raw & FlateDecode streams).
/// - For scanned PDFs or images without an on-device OCR engine configured, returns empty
///   text with a clear notice so the UI asks the parent for verification instead of guessing
///   or deriving details from the filename.
Future<CertificateExtractionResult> extractCertificateTextImpl({
  required Uint8List bytes,
  String? extension,
  String? mimeType,
}) async {
  final ext = (extension ?? '').toLowerCase().replaceAll('.', '');
  final mime = (mimeType ?? '').toLowerCase();

  if (ext == 'txt' || mime.startsWith('text/')) {
    final text = utf8.decode(bytes, allowMalformed: true).trim();
    return CertificateExtractionResult(
      text: text,
      confidence: text.isNotEmpty ? 95 : 0,
      source: 'plain-text',
      error: text.isEmpty ? 'The uploaded text file is empty.' : null,
    );
  }

  final isPdf = ext == 'pdf' ||
      mime.contains('pdf') ||
      (bytes.length >= 4 &&
          bytes[0] == 0x25 &&
          bytes[1] == 0x50 &&
          bytes[2] == 0x44 &&
          bytes[3] == 0x46);

  if (isPdf) {
    final extracted = _extractBasicPdfText(bytes);
    if (extracted.replaceAll(RegExp(r'\s+'), '').length >= 20) {
      return CertificateExtractionResult(
        text: extracted,
        confidence: 85,
        source: 'pdf-text',
      );
    }
    return const CertificateExtractionResult(
      text: '',
      confidence: 0,
      source: 'pdf-unreadable',
      error:
          'This PDF appears to be scanned or encoded as an image. Please verify the student details manually from the document.',
    );
  }

  return const CertificateExtractionResult(
    text: '',
    confidence: 0,
    source: 'ocr-unavailable',
    error:
        'Automatic image OCR is not available on this device platform. Please verify and enter the exact student details shown on the Certificate of Enrollment.',
  );
}

String _extractBasicPdfText(Uint8List bytes) {
  final latin = latin1.decode(bytes, allowInvalid: true);
  final buffer = StringBuffer();

  void collectPdfTextOperators(String content) {
    // Extract literal strings in (...) Tj or [...] TJ operators
    final tjRegex = RegExp(r'\(([^()\\]*(?:\\.[^()\\]*)*)\)\s*Tj');
    for (final m in tjRegex.allMatches(content)) {
      final raw = m.group(1) ?? '';
      final unescaped = _unescapePdfString(raw).trim();
      if (unescaped.isNotEmpty) buffer.writeln(unescaped);
    }
    final tjArrRegex = RegExp(r'\[(.*?)\]\s*TJ', dotAll: true);
    final strRegex = RegExp(r'\(([^()\\]*(?:\\.[^()\\]*)*)\)');
    for (final m in tjArrRegex.allMatches(content)) {
      final arr = m.group(1) ?? '';
      final line = strRegex
          .allMatches(arr)
          .map((sm) => _unescapePdfString(sm.group(1) ?? ''))
          .join('');
      final trimmed = line.trim();
      if (trimmed.isNotEmpty) buffer.writeln(trimmed);
    }
  }

  // Try raw text streams
  collectPdfTextOperators(latin);

  // Try decompressing FlateDecode streams
  final streamRegex = RegExp(r'stream\r?\n');
  final endStreamMarker = 'endstream';
  for (final m in streamRegex.allMatches(latin)) {
    final start = m.end;
    final end = latin.indexOf(endStreamMarker, start);
    if (end == -1 || end <= start) continue;
    var sliceEnd = end;
    while (sliceEnd > start && (bytes[sliceEnd - 1] == 0x0A || bytes[sliceEnd - 1] == 0x0D)) {
      sliceEnd--;
    }
    if (sliceEnd <= start) continue;
    try {
      final decompressed = zlib.decode(bytes.sublist(start, sliceEnd));
      final text = latin1.decode(decompressed, allowInvalid: true);
      collectPdfTextOperators(text);
    } catch (_) {
      // Not a zlib/FlateDecode stream; skip
    }
  }

  return buffer.toString().trim();
}

String _unescapePdfString(String input) {
  return input
      .replaceAll(r'\n', '\n')
      .replaceAll(r'\r', ' ')
      .replaceAll(r'\t', ' ')
      .replaceAll(r'\(', '(')
      .replaceAll(r'\)', ')')
      .replaceAll(r'\\', '\\');
}

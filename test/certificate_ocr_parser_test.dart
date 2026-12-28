import 'package:flutter_test/flutter_test.dart';
import 'package:hayagsync/services/ai_service.dart';
import 'package:hayagsync/services/database_service.dart';

void main() {
  final ai = AIService();

  group('Certificate of Enrollment document parser (no filename fallback)', () {
    test('extracts student name from DepEd narrative certificate', () async {
      const text = '''
Republic of the Philippines
Department of Education
Hayag National High School

CERTIFICATE OF ENROLLMENT

This is to certify that MARIA CLARA SANTOS is officially enrolled in Grade 7 - Mahogany for School Year 2026-2027.
Issued upon request for whatever legal purpose it may serve.
''';
      final result = await ai.scanEnrollmentCertificate(
        documentText: text,
        ocrConfidence: 92,
        extractionSource: 'pdf-text',
      );

      expect(result.studentName, 'Maria Clara Santos');
      expect(result.studentGrade, 'Grade 7');
      expect(result.studentSection, contains('Mahogany'));
      expect(result.academicYear, '2026-2027');
      expect(result.enrollmentConfirmed, isTrue);
      expect(result.needsVerification, isFalse);
      expect(result.success, isTrue);
    });

    test('extracts student name from labeled certificate with LAST, FIRST format', () async {
      const text = '''
CERTIFICATE OF ENROLLMENT
Status: ENROLLED
Student Name: DELA CRUZ, JUAN PEDRO   LRN: 10928374001
Grade Level: 11
Section: Grade 11 STEM-A
Academic Year: 2026-2027
''';
      final result = await ai.scanEnrollmentCertificate(
        documentText: text,
        ocrConfidence: 90,
        extractionSource: 'image-ocr',
      );

      expect(result.studentName, 'Dela Cruz, Juan Pedro');
      expect(result.studentGrade, 'Grade 11');
      expect(result.studentSection, 'Grade 11 STEM-A');
      expect(result.academicYear, '2026-2027');
      expect(result.needsVerification, isFalse);
    });

    test('extracts student name when label and value are on separate lines', () async {
      const text = '''
Official Certificate of Enrollment
Name of Learner:
ELENA MAE REYES
Grade 8 - Uranus
School Year 2026-2027
Currently Enrolled
''';
      final result = await ai.scanEnrollmentCertificate(
        documentText: text,
        ocrConfidence: 88,
        extractionSource: 'pdf-ocr',
      );

      expect(result.studentName, 'Elena Mae Reyes');
      expect(result.studentGrade, 'Grade 8');
      expect(result.studentSection, contains('Uranus'));
      expect(result.academicYear, '2026-2027');
      expect(result.needsVerification, isFalse);
    });

    test('asks for verification when document has no readable text', () async {
      final result = await ai.scanEnrollmentCertificate(
        documentText: '',
        ocrConfidence: 0,
        extractionSource: 'image-ocr',
      );

      expect(result.success, isFalse);
      expect(result.needsVerification, isTrue);
      expect(result.studentName, isEmpty);
      expect(result.nameConfidence, 'low');
    });

    test('does not mistake school header words for student name', () async {
      const text = '''
REPUBLIC OF THE PHILIPPINES
DEPARTMENT OF EDUCATION
CERTIFICATE OF ENROLLMENT
ENROLLED
2026-2027
''';
      final result = await ai.scanEnrollmentCertificate(
        documentText: text,
        ocrConfidence: 95,
        extractionSource: 'image-ocr',
      );

      expect(result.studentName, isEmpty);
      expect(result.needsVerification, isTrue);
      expect(result.nameConfidence, 'low');
    });

    test('rejects certificate explicitly stating NOT ENROLLED', () async {
      const text = '''
CERTIFICATE OF ENROLLMENT
Student Name: Carlo Mendoza
Status: NOT ENROLLED
School Year: 2026-2027
''';
      final result = await ai.scanEnrollmentCertificate(
        documentText: text,
        ocrConfidence: 90,
        extractionSource: 'pdf-text',
      );

      expect(result.success, isFalse);
      expect(result.needsVerification, isFalse);
      expect(result.errorMessage, contains('NOT ENROLLED'));
    });

    test('flags outdated academic year for verification', () async {
      const text = '''
This is to certify that Ana Reyes is officially enrolled in Grade 9 - Narra for School Year 2024-2025.
''';
      final result = await ai.scanEnrollmentCertificate(
        documentText: text,
        ocrConfidence: 92,
        extractionSource: 'pdf-text',
      );

      expect(result.studentName, 'Ana Reyes');
      expect(result.academicYear, '2024-2025');
      expect(result.needsVerification, isTrue);
    });

    test('flags low OCR confidence for verification instead of trusting blindly', () async {
      const text = '''
This is to certify that Miguel Torres is officially enrolled in Grade 10 - Rizal for School Year 2026-2027.
''';
      final result = await ai.scanEnrollmentCertificate(
        documentText: text,
        ocrConfidence: 42,
        extractionSource: 'image-ocr',
      );

      expect(result.studentName, 'Miguel Torres');
      expect(result.nameConfidence, 'medium');
      expect(result.needsVerification, isTrue);
    });

    test('formats ClientException Failed to fetch cleanly', () {
      final msg = DatabaseService.formatError(
        'ClientException: Failed to fetch, uri=https://pxwpdtnqkucgkrpumctg.supabase.co/rest/v1/users?select=id&email=ilike.leejemen%40gmail.com',
      );
      expect(msg, isNot(contains('ClientFailed')));
      expect(msg, isNot(contains('ClientException')));
      expect(msg.toLowerCase(), contains('internet connection'));
    });
  });
}

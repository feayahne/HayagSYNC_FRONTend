import 'package:flutter/material.dart';
import '../services/ai_service.dart';

class VerifiedChildDetails {
  final String studentName;
  final String gradeLevel;
  final String sectionName;
  final String academicYear;
  final bool manuallyVerified;

  const VerifiedChildDetails({
    required this.studentName,
    required this.gradeLevel,
    required this.sectionName,
    required this.academicYear,
    required this.manuallyVerified,
  });
}

/// Shows an interactive verification dialog after scanning a Certificate of Enrollment.
/// - Never fills or derives values from the uploaded filename.
/// - When OCR cannot clearly identify the student's name (or other fields), explicitly
///   asks the parent to verify/enter the exact details from the document.
Future<VerifiedChildDetails?> showCertificateVerificationDialog(
  BuildContext context, {
  required OCRResult ocrResult,
}) {
  return showDialog<VerifiedChildDetails>(
    context: context,
    barrierDismissible: false,
    builder: (ctx) => _CertificateVerificationDialog(ocrResult: ocrResult),
  );
}

class _CertificateVerificationDialog extends StatefulWidget {
  final OCRResult ocrResult;

  const _CertificateVerificationDialog({required this.ocrResult});

  @override
  State<_CertificateVerificationDialog> createState() =>
      _CertificateVerificationDialogState();
}

class _CertificateVerificationDialogState
    extends State<_CertificateVerificationDialog> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _nameController;
  late final TextEditingController _gradeController;
  late final TextEditingController _sectionController;
  late final TextEditingController _ayController;
  bool _confirmed = false;
  bool _showRawText = false;

  static const _gradeOptions = [
    'Grade 7',
    'Grade 8',
    'Grade 9',
    'Grade 10',
    'Grade 11',
    'Grade 12',
  ];

  @override
  void initState() {
    super.initState();
    _nameController = TextEditingController(text: widget.ocrResult.studentName ?? '');
    _gradeController = TextEditingController(text: widget.ocrResult.studentGrade ?? '');
    _sectionController = TextEditingController(text: widget.ocrResult.studentSection ?? '');
    _ayController = TextEditingController(text: widget.ocrResult.academicYear ?? '');
    // Pre-check only when all details were clearly extracted from the document
    _confirmed = !widget.ocrResult.needsVerification;
  }

  @override
  void dispose() {
    _nameController.dispose();
    _gradeController.dispose();
    _sectionController.dispose();
    _ayController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final needsVerification = widget.ocrResult.needsVerification;
    final hasName = (widget.ocrResult.studentName ?? '').trim().isNotEmpty;
    final selectedGrade = _gradeOptions.contains(_gradeController.text.trim())
        ? _gradeController.text.trim()
        : null;

    return AlertDialog(
      backgroundColor: Colors.white,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      title: Row(
        children: [
          Icon(
            needsVerification ? Icons.fact_check_outlined : Icons.verified_outlined,
            color: needsVerification ? const Color(0xFFD97706) : const Color(0xFF16A34A),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              needsVerification
                  ? 'Verification Required'
                  : 'Verify Extracted Details',
              style: const TextStyle(
                color: Color(0xFF0F172A),
                fontWeight: FontWeight.bold,
                fontSize: 17,
              ),
            ),
          ),
        ],
      ),
      content: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 460),
        child: SingleChildScrollView(
          child: Form(
            key: _formKey,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: needsVerification
                        ? const Color(0xFFFFFBEB)
                        : const Color(0xFFF0FDF4),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(
                      color: needsVerification
                          ? const Color(0xFFFCD34D)
                          : const Color(0xFFBBF7D0),
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        needsVerification
                            ? (hasName
                                ? 'Some details from the Certificate of Enrollment need your verification before saving.'
                                : 'The student\'s name could not be clearly identified from the Certificate of Enrollment. Rather than guessing or using the file name, please verify and enter the exact details from the document.')
                            : 'Details were read directly from the Certificate of Enrollment content. Please confirm they match the document accurately.',
                        style: TextStyle(
                          color: needsVerification
                              ? const Color(0xFF92400E)
                              : const Color(0xFF166534),
                          fontSize: 12.5,
                          height: 1.4,
                        ),
                      ),
                      if (widget.ocrResult.warnings.isNotEmpty) ...[
                        const SizedBox(height: 8),
                        ...widget.ocrResult.warnings.map(
                          (w) => Padding(
                            padding: const EdgeInsets.only(top: 3),
                            child: Text(
                              '• $w',
                              style: TextStyle(
                                color: needsVerification
                                    ? const Color(0xFF92400E)
                                    : const Color(0xFF166534),
                                fontSize: 11.5,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(height: 16),
                const Text(
                  'Student Full Name (as printed on certificate) *',
                  style: TextStyle(
                    color: Color(0xFF334155),
                    fontWeight: FontWeight.w600,
                    fontSize: 12.5,
                  ),
                ),
                const SizedBox(height: 6),
                TextFormField(
                  controller: _nameController,
                  style: const TextStyle(color: Color(0xFF0F172A), fontSize: 14),
                  decoration: _fieldDecoration(
                    'Enter exact student name from certificate',
                    Icons.person_outline,
                  ),
                  validator: (val) {
                    final trimmed = (val ?? '').trim();
                    if (trimmed.isEmpty) {
                      return 'Please enter the student\'s name from the certificate.';
                    }
                    if (trimmed.split(RegExp(r'\s+')).length < 2) {
                      return 'Please enter the student\'s full name (first and last name).';
                    }
                    return null;
                  },
                ),
                const SizedBox(height: 12),
                const Text(
                  'Grade Level *',
                  style: TextStyle(
                    color: Color(0xFF334155),
                    fontWeight: FontWeight.w600,
                    fontSize: 12.5,
                  ),
                ),
                const SizedBox(height: 6),
                DropdownButtonFormField<String>(
                  initialValue: selectedGrade,
                  items: _gradeOptions
                      .map((g) => DropdownMenuItem(value: g, child: Text(g)))
                      .toList(),
                  decoration: _fieldDecoration('Select Grade Level', Icons.school_outlined),
                  onChanged: (val) {
                    setState(() {
                      _gradeController.text = val ?? '';
                    });
                  },
                  validator: (val) =>
                      (val == null || val.trim().isEmpty)
                          ? 'Please select the student\'s grade level.'
                          : null,
                ),
                const SizedBox(height: 12),
                const Text(
                  'Section *',
                  style: TextStyle(
                    color: Color(0xFF334155),
                    fontWeight: FontWeight.w600,
                    fontSize: 12.5,
                  ),
                ),
                const SizedBox(height: 6),
                TextFormField(
                  controller: _sectionController,
                  style: const TextStyle(color: Color(0xFF0F172A), fontSize: 14),
                  decoration: _fieldDecoration(
                    'e.g. Grade 11 STEM-A or Mahogany',
                    Icons.class_outlined,
                  ),
                  validator: (val) =>
                      (val == null || val.trim().isEmpty)
                          ? 'Please verify the student\'s section.'
                          : null,
                ),
                const SizedBox(height: 12),
                const Text(
                  'Academic Year *',
                  style: TextStyle(
                    color: Color(0xFF334155),
                    fontWeight: FontWeight.w600,
                    fontSize: 12.5,
                  ),
                ),
                const SizedBox(height: 6),
                TextFormField(
                  controller: _ayController,
                  style: const TextStyle(color: Color(0xFF0F172A), fontSize: 14),
                  decoration: _fieldDecoration(
                    'e.g. 2026-2027',
                    Icons.calendar_today_outlined,
                  ),
                  validator: (val) {
                    final trimmed = (val ?? '').trim();
                    if (trimmed.isEmpty) {
                      return 'Please enter the academic year from the certificate.';
                    }
                    return null;
                  },
                ),
                if (widget.ocrResult.rawText.trim().isNotEmpty) ...[
                  const SizedBox(height: 12),
                  InkWell(
                    onTap: () => setState(() => _showRawText = !_showRawText),
                    child: Row(
                      children: [
                        Icon(
                          _showRawText ? Icons.expand_less : Icons.expand_more,
                          size: 18,
                          color: const Color(0xFF2563EB),
                        ),
                        const SizedBox(width: 4),
                        const Text(
                          'View text read from document',
                          style: TextStyle(
                            color: Color(0xFF2563EB),
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (_showRawText)
                    Container(
                      margin: const EdgeInsets.only(top: 6),
                      padding: const EdgeInsets.all(10),
                      constraints: const BoxConstraints(maxHeight: 140),
                      decoration: BoxDecoration(
                        color: const Color(0xFFF8FAFC),
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: const Color(0xFFE2E8F0)),
                      ),
                      child: SingleChildScrollView(
                        child: Text(
                          widget.ocrResult.rawText,
                          style: const TextStyle(
                            fontSize: 11,
                            color: Color(0xFF475569),
                            fontFamily: 'monospace',
                          ),
                        ),
                      ),
                    ),
                ],
                const SizedBox(height: 12),
                CheckboxListTile(
                  value: _confirmed,
                  onChanged: (val) => setState(() => _confirmed = val ?? false),
                  contentPadding: EdgeInsets.zero,
                  controlAffinity: ListTileControlAffinity.leading,
                  activeColor: const Color(0xFF2563EB),
                  title: const Text(
                    'I confirm these student details exactly match the uploaded Certificate of Enrollment.',
                    style: TextStyle(color: Color(0xFF334155), fontSize: 12),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(null),
          child: const Text('Cancel'),
        ),
        ElevatedButton(
          onPressed: !_confirmed
              ? null
              : () {
                  if (!_formKey.currentState!.validate()) return;
                  Navigator.of(context).pop(
                    VerifiedChildDetails(
                      studentName: _nameController.text.trim(),
                      gradeLevel: _gradeController.text.trim(),
                      sectionName: _sectionController.text.trim(),
                      academicYear: _ayController.text.trim(),
                      manuallyVerified: needsVerification,
                    ),
                  );
                },
          style: ElevatedButton.styleFrom(
            backgroundColor: const Color(0xFF2563EB),
            foregroundColor: Colors.white,
          ),
          child: const Text('Confirm & Link Student'),
        ),
      ],
    );
  }

  InputDecoration _fieldDecoration(String hint, IconData icon) {
    return InputDecoration(
      hintText: hint,
      hintStyle: const TextStyle(color: Color(0xFF94A3B8), fontSize: 13),
      prefixIcon: Icon(icon, color: const Color(0xFF64748B), size: 18),
      filled: true,
      fillColor: const Color(0xFFF8FAFC),
      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(8),
        borderSide: const BorderSide(color: Color(0xFFE2E8F0)),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(8),
        borderSide: const BorderSide(color: Color(0xFFE2E8F0)),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(8),
        borderSide: const BorderSide(color: Color(0xFF2563EB), width: 1.5),
      ),
    );
  }
}

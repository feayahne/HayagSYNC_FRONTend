import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import '../../models/user_model.dart';
import 'package:file_picker/file_picker.dart';
import '../../services/database_service.dart';
import '../../services/ai_service.dart';
import '../../services/certificate_ocr_service.dart';
import '../../widgets/certificate_verification_dialog.dart';
import '../parent/parent_dashboard.dart';
import 'terms_screen.dart';

class RegisterScreen extends StatefulWidget {
  const RegisterScreen({super.key});

  @override
  State<RegisterScreen> createState() => _RegisterScreenState();
}

class _RegisterScreenState extends State<RegisterScreen> {
  final _formKey = GlobalKey<FormState>();
  final _parentNameController = TextEditingController();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();

  final List<Map<String, String>> _verifiedChildren = [];
  bool _isLoading = false;
  String _loadingLabel = 'Please wait...';
  String? _errorMessage;
  bool _agreeToTerms = false;

  final _db = DatabaseService();
  final _ai = AIService();
  final _termsScrollController = ScrollController();

  @override
  void dispose() {
    _parentNameController.dispose();
    _emailController.dispose();
    _passwordController.dispose();
    _termsScrollController.dispose();
    super.dispose();
  }

  Future<void> _pickCertificateFromDevice() async {
    try {
 login
      final result = await FilePicker.platform.pickFiles(
        type: FileType.custom,
        allowedExtensions: ['pdf', 'png', 'jpg', 'jpeg', 'webp', 'bmp', 'txt'],
        withData: true,
      );
      if (result == null || result.files.isEmpty) return;

      final file = result.files.first;
      Uint8List? bytes = file.bytes;
      if (bytes == null && !kIsWeb && file.path != null) {
        bytes = await File(file.path!).readAsBytes();
      }
      if (bytes == null || bytes.isEmpty) {
        throw Exception('Could not read the uploaded Certificate of Enrollment file.');
      }

      final result = await FilePicker.platform.pickFiles(type: FileType.any, withData: true);
      if (result != null && result.files.isNotEmpty) {
        final file = result.files.first;
        final name = file.name;
        
        setState(() {
          _isLoading = true;
          _errorMessage = null;
        });
main

      setState(() {
        _isLoading = true;
        _loadingLabel = 'Reading Certificate of Enrollment...';
        _errorMessage = null;
      });

      // Extract text directly from the document contents (NEVER from the filename)
      final extraction = await CertificateOcrService.extractText(
        bytes: bytes,
        extension: file.extension,
      );

      final ocrResult = await _ai.scanEnrollmentCertificate(
        documentText: extraction.text,
        ocrConfidence: extraction.confidence,
        extractionSource: extraction.source,
        extractionError: extraction.error,
      );

      setState(() {
        _isLoading = false;
      });

      // Explicitly rejected if document states NOT ENROLLED
      if (!ocrResult.success && !ocrResult.needsVerification) {
        throw Exception(
          ocrResult.errorMessage ?? 'Failed to verify Certificate of Enrollment.',
        );
      }

      if (!mounted) return;

      // Always verify extracted details; requires explicit confirmation/entry if unclear
      final verified = await showCertificateVerificationDialog(
        context,
        ocrResult: ocrResult,
      );

      if (verified == null || !mounted) return;

      // Prevent duplicate entry within this registration session
      final alreadyAdded = _verifiedChildren.any(
        (c) => (c['studentName'] ?? '').trim().toLowerCase() == verified.studentName.toLowerCase(),
      );
      if (alreadyAdded) {
        setState(() {
          _errorMessage = '${verified.studentName} is already added to your registration list.';
        });
        return;
      }

      setState(() {
        _verifiedChildren.add({
          'studentName': verified.studentName,
          'sectionName': verified.sectionName,
          'gradeLevel': verified.gradeLevel,
          'academicYear': verified.academicYear,
          'certificateFilename': file.name,
        });
        _errorMessage = null;
      });

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Verified child: ${verified.studentName} (${verified.gradeLevel} - ${verified.sectionName})',
          ),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isLoading = false;
        _errorMessage = DatabaseService.formatError(e);
      });
    }
  }

  Future<void> _handleRegister() async {
    if (!_formKey.currentState!.validate()) return;

    setState(() {
      _isLoading = true;
      _loadingLabel = 'Creating Parent Account...';
      _errorMessage = null;
    });

    try {
      UserModel newParent;
      if (_verifiedChildren.isEmpty) {
        newParent = await _db.registerParent(
          name: _parentNameController.text.trim(),
          email: _emailController.text.trim(),
          password: _passwordController.text,
          studentName: '',
          sectionName: '',
          gradeLevel: '',
          academicYear: '',
          certificateFilename: '',
        );
      } else {
        final first = _verifiedChildren.first;
        newParent = await _db.registerParent(
          name: _parentNameController.text.trim(),
          email: _emailController.text.trim(),
          password: _passwordController.text,
          studentName: first['studentName']!,
          sectionName: first['sectionName']!,
          gradeLevel: first['gradeLevel']!,
          academicYear: first['academicYear']!,
          certificateFilename: first['certificateFilename']!,
        );

        // Add additional children
        for (int i = 1; i < _verifiedChildren.length; i++) {
          final child = _verifiedChildren[i];
          await _db.addChild(
            certificateFilename: child['certificateFilename']!,
            studentName: child['studentName']!,
            sectionName: child['sectionName']!,
            gradeLevel: child['gradeLevel']!,
            academicYear: child['academicYear']!,
          );
        }
      }

      await TermsStorage.accept(newParent.id);

      if (!mounted) return;
      _showVerificationSuccessDialog(newParent);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _errorMessage = DatabaseService.formatError(e);
      });
    } finally {
      if (mounted) {
        setState(() {
          _isLoading = false;
        });
      }
    }
  }

  void _showVerificationSuccessDialog(UserModel user) {
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (BuildContext context) {
        return AlertDialog(
          backgroundColor: const Color(0xFF1E293B),
          title: const Row(
            children: [
              Icon(Icons.verified, color: Colors.green),
              SizedBox(width: 10),
              Text(
                'Enrollment Verified!',
                style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
              ),
            ],
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                user.studentName != null && user.studentName!.trim().isNotEmpty
                    ? 'Your parent account has been created and your student enrollment details have been verified:'
                    : 'Your parent account has been created. You can link your child\'s Certificate of Enrollment anytime from your dashboard settings.',
                style: const TextStyle(color: Colors.white70, fontSize: 13),
              ),
              if (user.students != null && user.students!.isNotEmpty) ...[
                const SizedBox(height: 16),
                ...user.students!.map(
                  (s) => Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _buildExtractedField('Student Name', s.name),
                        _buildExtractedField('Grade / Section', '${s.grade} - ${s.section}'),
                        _buildExtractedField('Academic Year', s.academicYear),
                        _buildExtractedField('Status', 'ENROLLED', isStatus: true),
                      ],
                    ),
                  ),
                ),
              ],
            ],
          ),
          actions: [
            ElevatedButton(
              onPressed: () {
                Navigator.of(context).pop(); // Dismiss Dialog
                Navigator.of(this.context).pushReplacement(
                  MaterialPageRoute(builder: (_) => const ParentDashboard()),
                );
              },
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF6366F1),
                foregroundColor: Colors.white,
              ),
              child: const Text('Go to Parent Dashboard'),
            ),
          ],
        );
      },
    );
  }

  Widget _buildExtractedField(String label, String value, {bool isStatus = false}) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8.0),
      child: RichText(
        text: TextSpan(
          style: const TextStyle(fontSize: 13, color: Colors.white),
          children: [
            TextSpan(text: '$label: ', style: const TextStyle(fontWeight: FontWeight.bold, color: Colors.grey)),
            TextSpan(
              text: value,
              style: TextStyle(
                fontWeight: FontWeight.bold,
                color: isStatus ? Colors.green : Colors.white,
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _showTermsDialog() {
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (context) {
        return Dialog(
          backgroundColor: const Color(0xFF0F172A),
          insetPadding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 24.0),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          child: Container(
            width: double.infinity,
            height: double.infinity,
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Text(
                      'Comprehensive Terms & Conditions',
                      style: TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.bold),
                    ),
                    IconButton(
                      icon: const Icon(Icons.close, color: Colors.white70),
                      onPressed: () => Navigator.of(context).pop(),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Expanded(
                  child: ComprehensiveTermsWidget(
                    showDecline: false,
                    onAccept: () {
                      setState(() {
                        _agreeToTerms = true;
                      });
                      Navigator.of(context).pop();
                    },
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          onPressed: () => Navigator.of(context).pop(),
        ),
        title: const Text('Parent Registration', style: TextStyle(fontWeight: FontWeight.bold)),
      ),
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(horizontal: 24.0, vertical: 20.0),
          child: Container(
            constraints: const BoxConstraints(maxWidth: 500),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Text(
                  'Parent Account Setup',
                  style: TextStyle(color: Color(0xFF0F172A), fontSize: 22, fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 8),
                const Text(
                  'Upload the student\'s enrollment form to register. The system will scan and verify the student details automatically using AI OCR.',
                  style: TextStyle(color: Color(0xFF64748B), fontSize: 13),
                ),
                const SizedBox(height: 24),

                if (_errorMessage != null)
                  Container(
                    margin: const EdgeInsets.only(bottom: 16),
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: const Color(0xFFFEF2F2),
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: const Color(0xFFFCA5A5)),
                    ),
                    child: Text(
                      _errorMessage!,
                      style: const TextStyle(color: Color(0xFFB91C1C), fontSize: 13),
                    ),
                  ),

                Card(
                  elevation: 2,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16),
                    side: const BorderSide(color: Color(0xFFE2E8F0)),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.all(24.0),
                    child: Form(
                      key: _formKey,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          // Full name
                          const Text(
                            'Parent / Guardian Full Name',
                            style: TextStyle(
                              color: Color(0xFF475569),
                              fontWeight: FontWeight.w500,
                              fontSize: 13,
                            ),
                          ),
                          const SizedBox(height: 6),
                          TextFormField(
                            controller: _parentNameController,
                            style: const TextStyle(color: Color(0xFF0F172A), fontSize: 14),
                            decoration: _inputDecoration('e.g. Juan Dela Cruz', Icons.person_outline),
                            validator: (val) => val == null || val.isEmpty ? 'Please enter your full name' : null,
                          ),
                          const SizedBox(height: 16),

                          // Email
                          const Text(
                            'Email Address',
                            style: TextStyle(
                              color: Color(0xFF475569),
                              fontWeight: FontWeight.w500,
                              fontSize: 13,
                            ),
                          ),
                          const SizedBox(height: 6),
                          TextFormField(
                            controller: _emailController,
                            style: const TextStyle(color: Color(0xFF0F172A), fontSize: 14),
                            decoration: _inputDecoration('you@example.com', Icons.email_outlined),
                            validator: (val) => val == null || val.isEmpty ? 'Please enter email' : null,
                          ),
                          const SizedBox(height: 16),

                          // Password
                          const Text(
                            'Password',
                            style: TextStyle(
                              color: Color(0xFF475569),
                              fontWeight: FontWeight.w500,
                              fontSize: 13,
                            ),
                          ),
                          const SizedBox(height: 6),
                          TextFormField(
                            controller: _passwordController,
                            obscureText: true,
                            style: const TextStyle(color: Color(0xFF0F172A), fontSize: 14),
                            decoration: _inputDecoration('••••••••', Icons.lock_outline),
                            validator: (val) => val == null || val.length < 6 ? 'Password must be at least 6 characters' : null,
                          ),
                          const SizedBox(height: 24),

                          // Verified Children List
                          if (_verifiedChildren.isNotEmpty) ...[
                            const Text(
                              'Verified Children',
                              style: TextStyle(color: Color(0xFF0F172A), fontSize: 14, fontWeight: FontWeight.bold),
                            ),
                            const SizedBox(height: 8),
                            ..._verifiedChildren.map((child) => Container(
                              margin: const EdgeInsets.only(bottom: 8),
                              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                              decoration: BoxDecoration(
                                color: const Color(0xFFF0FDF4),
                                border: Border.all(color: const Color(0xFFBBF7D0)),
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: Row(
                                children: [
                                  const Icon(Icons.check_circle, color: Color(0xFF16A34A), size: 20),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Text(child['studentName']!, style: const TextStyle(fontWeight: FontWeight.bold, color: Color(0xFF0F172A), fontSize: 13)),
                                        Text('${child['gradeLevel']} - ${child['sectionName']}', style: const TextStyle(color: Color(0xFF475569), fontSize: 11)),
                                      ],
                                    ),
                                  ),
                                  IconButton(
                                    icon: const Icon(Icons.delete_outline, color: Color(0xFFEF4444), size: 20),
                                    onPressed: () {
                                      setState(() {
                                        _verifiedChildren.remove(child);
                                      });
                                    },
                                  ),
                                ],
                              ),
                            )).toList(),
                            const SizedBox(height: 12),
                          ],

                          // Certificate Upload Header
                          const Text(
                            'Enrollment Verification (Optional)',
                            style: TextStyle(color: Color(0xFF0F172A), fontSize: 14, fontWeight: FontWeight.bold),
                          ),
                          const SizedBox(height: 6),
                          const Text(
                            'Upload a student\'s enrollment form to link them to your account. You can register multiple children or do this later from your settings.',
                            style: TextStyle(color: Color(0xFF64748B), fontSize: 12),
                          ),
                          const SizedBox(height: 12),

                          ElevatedButton.icon(
                            onPressed: _isLoading ? null : _pickCertificateFromDevice,
                            style: ElevatedButton.styleFrom(
                              backgroundColor: Colors.white,
                              foregroundColor: const Color(0xFF475569),
                              elevation: 0,
                              side: const BorderSide(color: Color(0xFFE2E8F0)),
                              padding: const EdgeInsets.symmetric(vertical: 12),
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                            ),
                            icon: const Icon(Icons.upload_file_outlined, color: Color(0xFF16A34A)),
                            label: const Text('Scan Student Enrollment Form', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
                          ),

                          const SizedBox(height: 24),

                          // Clickable T&C Card inside register form
                          Container(
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(
                              color: const Color(0xFFF8FAFC),
                              borderRadius: BorderRadius.circular(8),
                              border: Border.all(color: const Color(0xFFE2E8F0)),
                            ),
                            child: Column(
                              children: [
                                Row(
                                  children: [
                                    Checkbox(
                                      value: _agreeToTerms,
                                      activeColor: const Color(0xFF2563EB),
                                      onChanged: null, // Disabled: must click the terms link to accept
                                    ),
                                    Expanded(
                                      child: InkWell(
                                        onTap: _showTermsDialog,
                                        child: RichText(
                                          text: const TextSpan(
                                            style: TextStyle(color: Color(0xFF475569), fontSize: 12),
                                            children: [
                                              TextSpan(text: 'I have read and agree to the '),
                                              TextSpan(
                                                text: 'Comprehensive Terms & Conditions.',
                                                style: TextStyle(
                                                  color: Color(0xFF2563EB),
                                                  fontWeight: FontWeight.bold,
                                                  decoration: TextDecoration.underline,
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),

                          const SizedBox(height: 24),

                          ElevatedButton(
                            onPressed: (_isLoading || !_agreeToTerms) ? null : _handleRegister,
                            style: ElevatedButton.styleFrom(
                              backgroundColor: const Color(0xFF2563EB),
                              foregroundColor: Colors.white,
                              elevation: 0,
                              padding: const EdgeInsets.symmetric(vertical: 14),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(8),
                              ),
                            ),
                            child: _isLoading
                                ? Row(
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    children: [
                                      const SizedBox(
                                        height: 20,
                                        width: 20,
                                        child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2),
                                      ),
                                      const SizedBox(width: 12),
                                      Text(_loadingLabel),
                                    ],
                                  )
                                : const Text(
                                    'Register & Verify Account',
                                    style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
                                  ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  InputDecoration _inputDecoration(String hint, IconData icon) {
    return InputDecoration(
      hintText: hint,
      hintStyle: const TextStyle(color: Color(0xFF94A3B8)),
      prefixIcon: Icon(icon, color: const Color(0xFF64748B), size: 20),
      filled: true,
      fillColor: const Color(0xFFF8FAFC),
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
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

// ignore_for_file: deprecated_member_use

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'dart:io';

import 'package:image_picker/image_picker.dart';

import '../services/api_client.dart';
import '../services/barter_store.dart';
import '../services/media_utils.dart';
import '../theme/app_theme.dart';

class RegistrationScreen extends StatefulWidget {
  const RegistrationScreen({super.key});

  @override
  State<RegistrationScreen> createState() => _RegistrationScreenState();
}

class _RegistrationScreenState extends State<RegistrationScreen> {
  final _nameController = TextEditingController();
  final _phoneController = TextEditingController();
  final _passwordController = TextEditingController();
  final _addressController = TextEditingController();

  bool _obscurePassword = true;
  File? _selectedPhoto;
  bool _isSubmitting = false;
  String? _submitError;

  bool get _isNameValid => _nameController.text.trim().length >= 3;

  bool get _isPhoneValid =>
      RegExp(r'^\d{11}$').hasMatch(_phoneController.text.trim());

  bool get _isPasswordValid {
    final pwd = _passwordController.text;
    return pwd.length >= 8 && RegExp(r'\d').hasMatch(pwd);
  }

  bool get _isAddressValid => _addressController.text.trim().length >= 5;

  bool get _isPhotoValid => _selectedPhoto != null;

  bool get _isFormValid =>
      _isNameValid &&
      _isPhoneValid &&
      _isPasswordValid &&
      _isAddressValid &&
      _isPhotoValid;

  @override
  void dispose() {
    _nameController.dispose();
    _phoneController.dispose();
    _passwordController.dispose();
    _addressController.dispose();
    super.dispose();
  }

  Future<void> _pickPhoto() async {
  final picked = await ImagePicker().pickImage(source: ImageSource.gallery);
  if (picked == null) return;
  debugPrint('PICKED -> path=${picked.path} | mime=${picked.mimeType}');
  try {
    final compressed = await compressImage(picked);
    if (!mounted) return;
    setState(() {
      _selectedPhoto = compressed;
      _submitError = null;
    });
  } on Object catch (error) {
    if (!mounted) return;
    setState(() => _submitError = 'Could not process image: $error');
  }
}

  Future<void> _submitRegistration() async {
    if (!_isFormValid) return;

    setState(() {
      _isSubmitting = true;
      _submitError = null;
    });
    try {
      final result = await BarterStore.instance.register(
        fullName: _nameController.text.trim(),
        phoneNumber: _phoneController.text.trim(),
        password: _passwordController.text,
        address: _addressController.text.trim(),
        displayPicture: _selectedPhoto!,
      );
      if (!mounted) return;
      await showDialog<void>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Account Pending Verification'),
          content: Text(
            'Thank you, ${_nameController.text.trim()}.\n\n'
            'Your profile status is ${result['profile_status'] ?? 'Pending'}. '
            'A Data Entry Operator or Admin will verify your details shortly.',
          ),
          actions: [
            TextButton(
              onPressed: () {
                Navigator.of(context).pop();
                Navigator.of(context).pop();
              },
              child: const Text('OK'),
            ),
          ],
        ),
      );
    } on ApiException catch (error) {
      if (!mounted) return;
      setState(() => _submitError = error.message);
    } on Object catch (error) {
      if (!mounted) return;
      setState(() => _submitError = 'Registration failed. Retry: $error');
    } finally {
      if (mounted) setState(() => _isSubmitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('GeoSwap Registration')),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text(
              'Create Verified Member Account',
              style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 6),
            const Text(
              'All fields and a clear face photo (JPG/PNG) are required before approval.',
              style: TextStyle(color: Colors.black54),
            ),
            const SizedBox(height: 20),

            // 1. Full Name (as on ID card)
            TextField(
              controller: _nameController,
              onChanged: (_) => setState(() {}),
              decoration: InputDecoration(
                labelText: 'Full Name (as on ID Card)',
                hintText: 'e.g., Arifa',
                prefixIcon: const Icon(Icons.person_outline),
                border: const OutlineInputBorder(),
                errorText: _nameController.text.isNotEmpty && !_isNameValid
                    ? 'Enter at least 3 characters'
                    : null,
              ),
            ),
            const SizedBox(height: 16),

            // 2. WhatsApp Phone Number (11 digits)
            TextField(
              controller: _phoneController,
              keyboardType: TextInputType.number,
              inputFormatters: [
                FilteringTextInputFormatter.digitsOnly,
                LengthLimitingTextInputFormatter(11),
              ],
              onChanged: (_) => setState(() {}),
              decoration: InputDecoration(
                labelText: 'WhatsApp Phone Number (11 digits)',
                hintText: '03001234567',
                prefixIcon: const Icon(Icons.phone_android),
                border: const OutlineInputBorder(),
                errorText: _phoneController.text.isNotEmpty && !_isPhoneValid
                    ? 'Phone number must be exactly 11 digits'
                    : null,
              ),
            ),
            const SizedBox(height: 16),

            // 3. Password (8+ chars + at least 1 digit)
            TextField(
              controller: _passwordController,
              obscureText: _obscurePassword,
              onChanged: (_) => setState(() {}),
              decoration: InputDecoration(
                labelText: 'Password',
                hintText: 'Min 8 characters with at least 1 number',
                prefixIcon: const Icon(Icons.lock_outline),
                suffixIcon: IconButton(
                  icon: Icon(
                    _obscurePassword ? Icons.visibility : Icons.visibility_off,
                  ),
                  onPressed: () {
                    setState(() {
                      _obscurePassword = !_obscurePassword;
                    });
                  },
                ),
                border: const OutlineInputBorder(),
                errorText:
                    _passwordController.text.isNotEmpty && !_isPasswordValid
                    ? 'Must be 8+ characters and include a number'
                    : null,
              ),
            ),
            const SizedBox(height: 16),

            // 4. Residential Address
            TextField(
              controller: _addressController,
              maxLines: 2,
              onChanged: (_) => setState(() {}),
              decoration: InputDecoration(
                labelText: 'Residential Address',
                hintText: 'Enter your local residence address',
                prefixIcon: const Icon(Icons.home_outlined),
                border: const OutlineInputBorder(),
                errorText:
                    _addressController.text.isNotEmpty && !_isAddressValid
                    ? 'Enter a valid local address'
                    : null,
              ),
            ),
            const SizedBox(height: 16),

            // 5. Display Picture Picker (JPG/PNG)
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                border: Border.all(
                  color: _isPhotoValid ? AppTheme.actionGreen : Colors.grey,
                ),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Display Picture (JPG/PNG)',
                    style: TextStyle(fontWeight: FontWeight.w600),
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      CircleAvatar(
                        radius: 26,
                        backgroundColor: Colors.blue.shade50,
                        child: Icon(
                          _isPhotoValid ? Icons.check_circle : Icons.camera_alt,
                          color: _isPhotoValid
                              ? AppTheme.actionGreen
                              : AppTheme.geoBlue,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          _selectedPhoto?.path
                                  .split(Platform.pathSeparator)
                                  .last ??
                              'No photo selected yet',
                          style: TextStyle(
                            color: _isPhotoValid
                                ? Colors.black87
                                : Colors.black54,
                          ),
                        ),
                      ),
                      OutlinedButton.icon(
                        onPressed: _isSubmitting ? null : _pickPhoto,
                        icon: const Icon(Icons.upload_file),
                        label: const Text('Select JPG'),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 24),

            if (_submitError != null) ...[
              Text(_submitError!, style: const TextStyle(color: Colors.red)),
              const SizedBox(height: 12),
            ],

            // 6. Register Button (Disabled until all inputs pass validation)
            FilledButton(
              onPressed: _isFormValid && !_isSubmitting
                  ? _submitRegistration
                  : null,
              style: FilledButton.styleFrom(
                backgroundColor: AppTheme.actionGreen,
                padding: const EdgeInsets.symmetric(vertical: 14),
              ),
              child: _isSubmitting
                  ? const SizedBox(
                      height: 20,
                      width: 20,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Text(
                      'Register',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

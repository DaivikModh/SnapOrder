import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../core/localization/app_localizations.dart';
import '../../core/theme/app_theme.dart';
import '../../providers/auth_provider.dart';
import '../../widgets/profile_avatar_picker.dart';
import '../owner/owner_home_screen.dart';

class RegisterOwnerScreen extends StatefulWidget {
  const RegisterOwnerScreen({super.key});

  @override
  State<RegisterOwnerScreen> createState() => _RegisterOwnerScreenState();
}

class _RegisterOwnerScreenState extends State<RegisterOwnerScreen> {
  final _nameController = TextEditingController();
  final _phoneController = TextEditingController();
  final _passwordController = TextEditingController();
  final _restaurantNameController = TextEditingController();
  final _restaurantPhoneController = TextEditingController();
  final _restaurantAddressController = TextEditingController();
  final _upiIdController = TextEditingController();
  String _upiAccountType = 'merchant';
  bool _autoUpiVerification = false;
  final _formKey = GlobalKey<FormState>();
  Uint8List? _avatarBytes;

  @override
  void dispose() {
    _nameController.dispose();
    _phoneController.dispose();
    _passwordController.dispose();
    _restaurantNameController.dispose();
    _restaurantPhoneController.dispose();
    _restaurantAddressController.dispose();
    _upiIdController.dispose();
    super.dispose();
  }

  void _handleRegister() async {
    if (!_formKey.currentState!.validate()) return;
    final auth = Provider.of<AuthProvider>(context, listen: false);

    try {
      String? avatarUrl;
      if (_avatarBytes != null) {
        avatarUrl = await auth.uploadAvatar(_avatarBytes!, 'owner_avatar.png');
      }

      await auth.registerOwner(
        name: _nameController.text.trim(),
        phone: _phoneController.text.trim(),
        password: _passwordController.text,
        restaurantName: _restaurantNameController.text.trim(),
        restaurantPhone: _restaurantPhoneController.text.trim(),
        restaurantAddress: _restaurantAddressController.text.trim(),
        upiId: _upiIdController.text.trim().isNotEmpty ? _upiIdController.text.trim() : null,
        upiAccountType: _upiIdController.text.trim().isNotEmpty ? _upiAccountType : null,
        autoUpiVerificationEnabled: _autoUpiVerification,
        avatarUrl: avatarUrl,
      );
      if (!mounted) return;
      Navigator.of(context).pushAndRemoveUntil(
        MaterialPageRoute(builder: (_) => const OwnerHomeScreen()),
        (route) => false,
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(e.toString().replaceAll('Exception: ', '')),
          backgroundColor: Colors.red.shade700,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final auth = Provider.of<AuthProvider>(context);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Restaurant Owner Onboarding'),
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(horizontal: 24.0, vertical: 16.0),
          child: Form(
            key: _formKey,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: Colors.blue.shade50,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: Colors.blue.shade200),
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(Icons.info_outline, color: Colors.blue.shade800, size: 22),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          'Your restaurant will be reviewed by the platform administrator before publishing menus to customers.',
                          style: TextStyle(
                            fontSize: 13,
                            color: Colors.blue.shade900,
                            height: 1.3,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 20),
                const Text(
                  'Owner Details',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: AppTheme.textDark),
                ),
                const SizedBox(height: 12),
                ProfileAvatarPicker(
                  imageBytes: _avatarBytes,
                  onImageSelected: (bytes) => setState(() => _avatarBytes = bytes),
                  onClear: () => setState(() => _avatarBytes = null),
                ),
                const SizedBox(height: 16),
                TextFormField(
                  controller: _nameController,
                  decoration: InputDecoration(
                    labelText: 'Owner Full Name',
                    prefixIcon: const Icon(Icons.person_outline),
                  ),
                  validator: (v) =>
                      (v == null || v.trim().isEmpty) ? 'Please enter owner name' : null,
                ),
                const SizedBox(height: 14),
                TextFormField(
                  controller: _phoneController,
                  keyboardType: TextInputType.phone,
                  decoration: InputDecoration(
                    labelText: 'Owner Login Phone',
                    prefixIcon: const Icon(Icons.phone_android_outlined),
                  ),
                  validator: (v) =>
                      (v == null || v.trim().isEmpty) ? 'Please enter phone number' : null,
                ),
                const SizedBox(height: 14),
                TextFormField(
                  controller: _passwordController,
                  obscureText: true,
                  decoration: InputDecoration(
                    labelText: l10n.translate('password'),
                    prefixIcon: const Icon(Icons.lock_outline),
                  ),
                  validator: (v) =>
                      (v == null || v.length < 6) ? 'Password must be at least 6 characters' : null,
                ),
                const SizedBox(height: 24),
                const Text(
                  'Restaurant Profile',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: AppTheme.textDark),
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _restaurantNameController,
                  decoration: const InputDecoration(
                    labelText: 'Restaurant / Kitchen Name',
                    prefixIcon: Icon(Icons.storefront_outlined),
                  ),
                  validator: (v) =>
                      (v == null || v.trim().isEmpty) ? 'Please enter restaurant name' : null,
                ),
                const SizedBox(height: 14),
                TextFormField(
                  controller: _restaurantPhoneController,
                  keyboardType: TextInputType.phone,
                  decoration: const InputDecoration(
                    labelText: 'Order Contact & Cancellation Phone',
                    prefixIcon: Icon(Icons.call_outlined),
                  ),
                  validator: (v) =>
                      (v == null || v.trim().isEmpty) ? 'Please enter contact phone' : null,
                ),
                const SizedBox(height: 14),
                TextFormField(
                  controller: _restaurantAddressController,
                  maxLines: 2,
                  decoration: const InputDecoration(
                    labelText: 'Kitchen Address',
                    prefixIcon: Icon(Icons.location_on_outlined),
                    alignLabelWithHint: true,
                  ),
                ),
                const SizedBox(height: 24),
                const Text(
                  'Online UPI Details (Optional)',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: AppTheme.textDark),
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _upiIdController,
                  decoration: const InputDecoration(
                    labelText: 'UPI ID (e.g., business@okaxis)',
                    prefixIcon: Icon(Icons.qr_code_2_rounded),
                  ),
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: RadioListTile<String>(
                        title: const Text('Merchant', style: TextStyle(fontSize: 14)),
                        value: 'merchant',
                        groupValue: _upiAccountType,
                        onChanged: (v) => setState(() => _upiAccountType = v!),
                      ),
                    ),
                    Expanded(
                      child: RadioListTile<String>(
                        title: const Text('Personal', style: TextStyle(fontSize: 14)),
                        value: 'personal',
                        groupValue: _upiAccountType,
                        onChanged: (v) => setState(() => _upiAccountType = v!),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Container(
                  decoration: BoxDecoration(
                    color: Colors.grey.shade50,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: Colors.grey.shade300),
                  ),
                  child: SwitchListTile(
                    contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
                    activeColor: AppTheme.primaryOrange,
                    title: const Text(
                      'UPI notification phone and restaurant phone are the same',
                      style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
                    ),
                    subtitle: Text(
                      _autoUpiVerification
                          ? 'Auto-verification enabled: incoming payment notifications will automatically verify pending customer UPI orders.'
                          : 'Default: OFF (Manual approval). You will manually confirm customer UPI payments.',
                      style: TextStyle(fontSize: 12, color: Colors.grey.shade600),
                    ),
                    value: _autoUpiVerification,
                    onChanged: (val) => setState(() => _autoUpiVerification = val),
                  ),
                ),
                const SizedBox(height: 24),
                ElevatedButton(
                  onPressed: auth.isLoading ? null : _handleRegister,
                  child: auth.isLoading
                      ? const SizedBox(
                          height: 20,
                          width: 20,
                          child: CircularProgressIndicator(
                            color: Colors.white,
                            strokeWidth: 2.5,
                          ),
                        )
                      : const Text('Submit for Review'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';
import '../../core/services/api_service.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/initials_avatar.dart';
import '../../providers/auth_provider.dart';
import '../../providers/owner_provider.dart';

class EditProfileScreen extends StatefulWidget {
  const EditProfileScreen({super.key});

  @override
  State<EditProfileScreen> createState() => _EditProfileScreenState();
}

class _EditProfileScreenState extends State<EditProfileScreen> {
  final _formKey = GlobalKey<FormState>();
  final _nameController = TextEditingController();
  final _emailController = TextEditingController();
  final _upiIdController = TextEditingController();
  final _restaurantNameController = TextEditingController();
  final _contactPhoneController = TextEditingController();
  final _addressController = TextEditingController();

  String? _selectedLanguage;
  bool _isSaving = false;

  // User avatar state (preview before saving)
  String? _savedAvatarUrl;
  Uint8List? _pendingAvatarBytes;
  String? _pendingAvatarFilename;
  bool _removeAvatarRequested = false;

  // Restaurant photo state for owners (preview before saving)
  String? _savedRestaurantPhotoUrl;
  Uint8List? _pendingRestaurantPhotoBytes;
  String? _pendingRestaurantPhotoFilename;
  bool _removeRestaurantPhotoRequested = false;

  final ImagePicker _picker = ImagePicker();

  @override
  void initState() {
    super.initState();
    final auth = Provider.of<AuthProvider>(context, listen: false);
    final owner = Provider.of<OwnerProvider>(context, listen: false);

    _nameController.text = auth.user?['name'] ?? '';
    _emailController.text = auth.user?['email'] ?? '';
    _selectedLanguage = auth.user?['preferred_language'] ?? auth.locale.languageCode;
    _savedAvatarUrl = auth.user?['avatar_url'];

    if (auth.role == 'owner') {
      final rest = owner.restaurant ?? auth.restaurant ?? {};
      _restaurantNameController.text = rest['name'] ?? '';
      _upiIdController.text = rest['upi_id'] ?? '';
      _contactPhoneController.text = rest['contact_phone'] ?? '';
      _addressController.text = rest['address'] ?? '';
      _savedRestaurantPhotoUrl = rest['photo_url'];
    }
  }

  @override
  void dispose() {
    _nameController.dispose();
    _emailController.dispose();
    _upiIdController.dispose();
    _restaurantNameController.dispose();
    _contactPhoneController.dispose();
    _addressController.dispose();
    super.dispose();
  }

  Future<void> _pickAvatar() async {
    if (_isSaving) return;
    try {
      final XFile? image = await _picker.pickImage(
        source: ImageSource.gallery,
        maxWidth: 800,
        maxHeight: 800,
        imageQuality: 85,
      );
      if (image == null) return;

      final bytes = await image.readAsBytes();
      final err = ApiService.validateImageBytes(bytes);
      if (err != null) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text(err), backgroundColor: Colors.red),
          );
        }
        return;
      }

      if (mounted) {
        setState(() {
          _pendingAvatarBytes = bytes;
          _pendingAvatarFilename = image.name;
          _removeAvatarRequested = false;
        });
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not select photo: ${e.toString().replaceAll("Exception: ", "")}'), backgroundColor: Colors.red),
        );
      }
    }
  }

  void _clearAvatarSelection() {
    setState(() {
      _pendingAvatarBytes = null;
      _pendingAvatarFilename = null;
      _removeAvatarRequested = _savedAvatarUrl != null && _savedAvatarUrl!.isNotEmpty;
    });
  }

  Future<void> _pickRestaurantPhoto() async {
    if (_isSaving) return;
    try {
      final XFile? image = await _picker.pickImage(
        source: ImageSource.gallery,
        maxWidth: 1200,
        maxHeight: 1200,
        imageQuality: 85,
      );
      if (image == null) return;

      final bytes = await image.readAsBytes();
      final err = ApiService.validateImageBytes(bytes);
      if (err != null) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text(err), backgroundColor: Colors.red),
          );
        }
        return;
      }

      if (mounted) {
        setState(() {
          _pendingRestaurantPhotoBytes = bytes;
          _pendingRestaurantPhotoFilename = image.name;
          _removeRestaurantPhotoRequested = false;
        });
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not select photo: ${e.toString().replaceAll("Exception: ", "")}'), backgroundColor: Colors.red),
        );
      }
    }
  }

  void _clearRestaurantPhotoSelection() {
    setState(() {
      _pendingRestaurantPhotoBytes = null;
      _pendingRestaurantPhotoFilename = null;
      _removeRestaurantPhotoRequested =
          _savedRestaurantPhotoUrl != null && _savedRestaurantPhotoUrl!.isNotEmpty;
    });
  }

  Future<void> _startEmailVerification() async {
    final email = _emailController.text.trim().toLowerCase();
    if (!RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]{2,}$').hasMatch(email)) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please enter a valid email address first'), backgroundColor: Colors.red),
      );
      return;
    }

    final auth = Provider.of<AuthProvider>(context, listen: false);
    try {
      await auth.sendEmailVerificationOtp(email);
      if (!mounted) return;
      final otpCtrl = TextEditingController();
      await showDialog(
        context: context,
        barrierDismissible: false,
        builder: (ctx) => AlertDialog(
          title: const Text('Verify Email Address'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Enter the 6-digit verification code sent to $email:'),
              const SizedBox(height: 12),
              TextField(
                controller: otpCtrl,
                keyboardType: TextInputType.number,
                maxLength: 6,
                decoration: const InputDecoration(
                  labelText: '6-Digit Code',
                  border: OutlineInputBorder(),
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Cancel'),
            ),
            ElevatedButton(
              onPressed: () async {
                final code = otpCtrl.text.trim();
                if (!RegExp(r'^\d{6}$').hasMatch(code)) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('Please enter a valid 6-digit code')),
                  );
                  return;
                }
                try {
                  await auth.verifyEmailOtp(code);
                  if (ctx.mounted) Navigator.pop(ctx);
                  if (mounted) {
                    setState(() {
                      _emailController.text = auth.user?['email'] ?? email;
                    });
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                        content: Text('Email verified and saved!'),
                        backgroundColor: Colors.green,
                      ),
                    );
                  }
                } catch (e) {
                  if (mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text(e.toString().replaceAll('Exception: ', '')),
                        backgroundColor: Colors.red,
                      ),
                    );
                  }
                }
              },
              child: const Text('Verify'),
            ),
          ],
        ),
      );
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(e.toString().replaceAll('Exception: ', '')),
            backgroundColor: Colors.red,
          ),
        );
      }
    }
  }

  Future<void> _saveProfile() async {
    if (_isSaving) return;
    if (!_formKey.currentState!.validate()) return;

    setState(() => _isSaving = true);
    final auth = Provider.of<AuthProvider>(context, listen: false);
    final owner = Provider.of<OwnerProvider>(context, listen: false);

    try {
      // 1. Handle authenticated profile avatar upload or removal
      if (_pendingAvatarBytes != null) {
        final uploadedUrl = await auth.uploadProfileAvatar(
          _pendingAvatarBytes!,
          _pendingAvatarFilename ?? 'avatar.jpg',
        );
        _savedAvatarUrl = uploadedUrl;
        _pendingAvatarBytes = null;
        _pendingAvatarFilename = null;
      } else if (_removeAvatarRequested) {
        await auth.deleteProfileAvatar();
        _savedAvatarUrl = null;
        _removeAvatarRequested = false;
      }

      // 2. Update user profile details (name, language)
      await auth.updateUserProfile(
        name: _nameController.text.trim(),
        preferredLanguage: _selectedLanguage,
      );

      // 3. If owner, update restaurant profile, UPI ID, and restaurant photo
      if (auth.role == 'owner') {
        final upiVal = _upiIdController.text.trim();
        await owner.updateRestaurantProfile(
          name: _restaurantNameController.text.trim(),
          address: _addressController.text.trim(),
          contactPhone: _contactPhoneController.text.trim(),
          upiId: upiVal.isNotEmpty ? upiVal : null,
        );

        if (_pendingRestaurantPhotoBytes != null) {
          final uploadedRestUrl = await owner.uploadRestaurantPhoto(
            _pendingRestaurantPhotoBytes!,
            _pendingRestaurantPhotoFilename ?? 'restaurant_photo.jpg',
          );
          _savedRestaurantPhotoUrl = uploadedRestUrl;
          _pendingRestaurantPhotoBytes = null;
          _pendingRestaurantPhotoFilename = null;
        } else if (_removeRestaurantPhotoRequested) {
          await owner.deleteRestaurantPhoto();
          _savedRestaurantPhotoUrl = null;
          _removeRestaurantPhotoRequested = false;
        }

        auth.updateRestaurantLocally(owner.restaurant);
      }

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Profile updated successfully!'),
            backgroundColor: Colors.green,
          ),
        );
        Navigator.pop(context, true);
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(e.toString().replaceAll('Exception: ', '')),
            backgroundColor: Colors.red,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  Widget _buildUserAvatarPreview(String displayName) {
    if (_pendingAvatarBytes != null) {
      return CircleAvatar(
        radius: 45,
        backgroundImage: MemoryImage(_pendingAvatarBytes!),
      );
    }
    return InitialsAvatar(
      name: displayName,
      imageUrl: _removeAvatarRequested ? null : _savedAvatarUrl,
      radius: 45,
    );
  }

  Widget _buildRestaurantPhotoPreview(String restName) {
    if (_pendingRestaurantPhotoBytes != null) {
      return CircleAvatar(
        radius: 30,
        backgroundImage: MemoryImage(_pendingRestaurantPhotoBytes!),
      );
    }
    return InitialsAvatar(
      name: restName,
      imageUrl: _removeRestaurantPhotoRequested ? null : _savedRestaurantPhotoUrl,
      radius: 30,
    );
  }

  @override
  Widget build(BuildContext context) {
    final auth = Provider.of<AuthProvider>(context);
    final isOwner = auth.role == 'owner';
    final displayName = _nameController.text.isNotEmpty ? _nameController.text : (auth.user?['name'] ?? '');
    final hasAnyUserAvatar = _pendingAvatarBytes != null ||
        (!_removeAvatarRequested && _savedAvatarUrl != null && _savedAvatarUrl!.isNotEmpty);
    final hasAnyRestPhoto = _pendingRestaurantPhotoBytes != null ||
        (!_removeRestaurantPhotoRequested && _savedRestaurantPhotoUrl != null && _savedRestaurantPhotoUrl!.isNotEmpty);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Edit Profile'),
      ),
      body: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            // Personal User Avatar section
            Center(
              child: Stack(
                children: [
                  _buildUserAvatarPreview(displayName),
                  Positioned(
                    bottom: 0,
                    right: 0,
                    child: CircleAvatar(
                      radius: 16,
                      backgroundColor: AppTheme.primaryOrange,
                      child: IconButton(
                        padding: EdgeInsets.zero,
                        icon: const Icon(Icons.camera_alt, size: 18, color: Colors.white),
                        tooltip: 'Change Profile Photo',
                        onPressed: _isSaving ? null : _pickAvatar,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 8),
            Center(
              child: Column(
                children: [
                  Text(
                    'Role: ${(auth.role ?? 'User').toUpperCase()}',
                    style: TextStyle(color: Colors.grey.shade600, fontSize: 13, fontWeight: FontWeight.w600),
                  ),
                  if (_pendingAvatarBytes != null)
                    Text(
                      'New photo preview (tap Save Changes to apply)',
                      style: TextStyle(color: AppTheme.primaryOrange, fontSize: 12, fontWeight: FontWeight.w500),
                    ),
                  if (hasAnyUserAvatar)
                    TextButton.icon(
                      onPressed: _isSaving ? null : _clearAvatarSelection,
                      icon: const Icon(Icons.delete_outline, size: 16, color: Colors.red),
                      label: const Text('Remove Profile Photo', style: TextStyle(color: Colors.red, fontSize: 12)),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 16),

            // Name field
            TextFormField(
              controller: _nameController,
              decoration: const InputDecoration(
                labelText: 'Full Name',
                prefixIcon: Icon(Icons.person),
                border: OutlineInputBorder(),
              ),
              validator: (v) => v == null || v.trim().isEmpty ? 'Name is required' : null,
            ),
            const SizedBox(height: 16),

            // Email Address + Verification Status
            TextFormField(
              controller: _emailController,
              keyboardType: TextInputType.emailAddress,
              autofillHints: const [AutofillHints.email],
              decoration: InputDecoration(
                labelText: 'Email Address',
                prefixIcon: const Icon(Icons.email_outlined),
                border: const OutlineInputBorder(),
                helperText: auth.isEmailVerified &&
                        _emailController.text.trim().toLowerCase() ==
                            (auth.user?['email'] ?? '').toString().trim().toLowerCase()
                    ? 'Verified email (eligible for password recovery)'
                    : 'Verify your email to enable Forgot Password recovery',
                suffixIcon: TextButton(
                  onPressed: _isSaving ? null : _startEmailVerification,
                  child: Text(
                    auth.isEmailVerified &&
                            _emailController.text.trim().toLowerCase() ==
                                (auth.user?['email'] ?? '').toString().trim().toLowerCase()
                        ? 'Verified ✓'
                        : 'Verify Email',
                    style: TextStyle(
                      fontWeight: FontWeight.bold,
                      color: auth.isEmailVerified &&
                              _emailController.text.trim().toLowerCase() ==
                                  (auth.user?['email'] ?? '').toString().trim().toLowerCase()
                          ? Colors.green.shade700
                          : AppTheme.primaryOrange,
                    ),
                  ),
                ),
              ),
              validator: (v) {
                final trimmed = v?.trim() ?? '';
                if (trimmed.isNotEmpty &&
                    !RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]{2,}$').hasMatch(trimmed)) {
                  return 'Please enter a valid email address';
                }
                return null;
              },
            ),
            const SizedBox(height: 16),

            // Phone (read only)
            TextFormField(
              initialValue: auth.user?['phone'] ?? '',
              readOnly: true,
              decoration: InputDecoration(
                labelText: 'Phone Number (Account ID)',
                prefixIcon: const Icon(Icons.phone),
                filled: true,
                fillColor: Colors.grey.shade100,
                border: const OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 16),

            // Preferred Language
            DropdownButtonFormField<String>(
              value: _selectedLanguage,
              decoration: const InputDecoration(
                labelText: 'Preferred Language',
                prefixIcon: Icon(Icons.language),
                border: OutlineInputBorder(),
              ),
              items: const [
                DropdownMenuItem(value: 'en', child: Text('English')),
                DropdownMenuItem(value: 'hi', child: Text('हिन्दी (Hindi)')),
                DropdownMenuItem(value: 'gu', child: Text('ગુજરાતી (Gujarati)')),
              ],
              onChanged: (val) => setState(() => _selectedLanguage = val),
            ),

            if (isOwner) ...[
              const SizedBox(height: 28),
              const Divider(),
              const SizedBox(height: 8),
              const Text(
                'Restaurant Details',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: AppTheme.primaryOrange),
              ),
              const SizedBox(height: 16),

              // Restaurant Photo (distinct from Owner's personal avatar)
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Row(
                    children: [
                      _buildRestaurantPhotoPreview(
                        _restaurantNameController.text.isNotEmpty
                            ? _restaurantNameController.text
                            : 'Restaurant',
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text('Restaurant Banner/Photo', style: TextStyle(fontWeight: FontWeight.bold)),
                            Text(
                              _pendingRestaurantPhotoBytes != null
                                  ? 'New photo preview (save to apply)'
                                  : (_removeRestaurantPhotoRequested
                                      ? 'Will reset to initials fallback'
                                      : (_savedRestaurantPhotoUrl != null && _savedRestaurantPhotoUrl!.isNotEmpty
                                          ? 'Custom photo set'
                                          : 'Using initials fallback')),
                              style: TextStyle(fontSize: 12, color: Colors.grey.shade600),
                            ),
                          ],
                        ),
                      ),
                      IconButton(
                        icon: const Icon(Icons.photo_camera, color: AppTheme.primaryOrange),
                        tooltip: 'Choose Restaurant Photo',
                        onPressed: _isSaving ? null : _pickRestaurantPhoto,
                      ),
                      if (hasAnyRestPhoto)
                        IconButton(
                          icon: const Icon(Icons.delete, color: Colors.red),
                          tooltip: 'Remove Restaurant Photo',
                          onPressed: _isSaving ? null : _clearRestaurantPhotoSelection,
                        ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 16),

              TextFormField(
                controller: _restaurantNameController,
                decoration: const InputDecoration(
                  labelText: 'Restaurant Name',
                  prefixIcon: Icon(Icons.store),
                  border: OutlineInputBorder(),
                ),
                validator: (v) => v == null || v.trim().isEmpty ? 'Restaurant name is required' : null,
              ),
              const SizedBox(height: 16),

              // Owner UPI ID with VPA format validation
              TextFormField(
                controller: _upiIdController,
                decoration: const InputDecoration(
                  labelText: 'Restaurant UPI ID (VPA)',
                  prefixIcon: Icon(Icons.qr_code),
                  hintText: 'e.g. mobile@upi or name@okaxis',
                  border: OutlineInputBorder(),
                  helperText: 'Used for direct customer UPI payments. Enter valid VPA.',
                ),
                validator: (v) {
                  if (v != null && v.trim().isNotEmpty) {
                    final vpaRegex = RegExp(r'^[\w.\-]+@[\w.\-]+$');
                    if (!vpaRegex.hasMatch(v.trim())) {
                      return 'Invalid UPI ID format (e.g. username@bank)';
                    }
                  }
                  return null;
                },
              ),
              const SizedBox(height: 16),

              TextFormField(
                controller: _contactPhoneController,
                decoration: const InputDecoration(
                  labelText: 'Contact Phone for Orders',
                  prefixIcon: Icon(Icons.phone_in_talk),
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 16),

              TextFormField(
                controller: _addressController,
                maxLines: 2,
                decoration: const InputDecoration(
                  labelText: 'Kitchen Address',
                  prefixIcon: Icon(Icons.location_on),
                  border: OutlineInputBorder(),
                ),
              ),
            ],

            const SizedBox(height: 30),
            ElevatedButton(
              onPressed: _isSaving ? null : _saveProfile,
              style: ElevatedButton.styleFrom(
                backgroundColor: AppTheme.primaryOrange,
                padding: const EdgeInsets.symmetric(vertical: 14),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
              ),
              child: _isSaving
                  ? const SizedBox(height: 20, width: 20, child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2))
                  : const Text('Save Changes', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: Colors.white)),
            ),
          ],
        ),
      ),
    );
  }
}

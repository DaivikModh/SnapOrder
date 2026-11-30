import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';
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
  final _upiIdController = TextEditingController();
  final _restaurantNameController = TextEditingController();
  final _contactPhoneController = TextEditingController();
  final _addressController = TextEditingController();

  String? _selectedLanguage;
  bool _isSaving = false;
  String? _avatarUrl;
  String? _restaurantPhotoUrl;
  final ImagePicker _picker = ImagePicker();

  @override
  void initState() {
    super.initState();
    final auth = Provider.of<AuthProvider>(context, listen: false);
    final owner = Provider.of<OwnerProvider>(context, listen: false);

    _nameController.text = auth.user?['name'] ?? '';
    _selectedLanguage = auth.user?['preferred_language'] ?? auth.locale.languageCode;
    _avatarUrl = auth.user?['avatar_url'];

    if (auth.role == 'owner') {
      final rest = owner.restaurant ?? auth.restaurant ?? {};
      _restaurantNameController.text = rest['name'] ?? '';
      _upiIdController.text = rest['upi_id'] ?? '';
      _contactPhoneController.text = rest['contact_phone'] ?? '';
      _addressController.text = rest['address'] ?? '';
      _restaurantPhotoUrl = rest['photo_url'];
    }
  }

  @override
  void dispose() {
    _nameController.dispose();
    _upiIdController.dispose();
    _restaurantNameController.dispose();
    _contactPhoneController.dispose();
    _addressController.dispose();
    super.dispose();
  }

  Future<void> _pickAvatar() async {
    try {
      final XFile? image = await _picker.pickImage(source: ImageSource.gallery, maxWidth: 800, maxHeight: 800);
      if (image == null) return;

      final bytes = await image.readAsBytes();
      if (!mounted) return;
      final auth = Provider.of<AuthProvider>(context, listen: false);
      final uploadedUrl = await auth.uploadAvatar(bytes, image.name);
      if (uploadedUrl != null) {
        setState(() {
          _avatarUrl = uploadedUrl;
        });
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Profile photo uploaded successfully')),
          );
        }
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Photo upload failed: $e'), backgroundColor: Colors.red),
        );
      }
    }
  }

  Future<void> _pickRestaurantPhoto() async {
    try {
      final XFile? image = await _picker.pickImage(source: ImageSource.gallery, maxWidth: 1200, maxHeight: 800);
      if (image == null) return;

      final bytes = await image.readAsBytes();
      if (!mounted) return;
      final owner = Provider.of<OwnerProvider>(context, listen: false);
      final uploadedUrl = await owner.uploadRestaurantPhoto(bytes, image.name);
      if (uploadedUrl != null) {
        setState(() {
          _restaurantPhotoUrl = uploadedUrl;
        });
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Restaurant photo updated successfully')),
          );
        }
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Photo upload failed: $e'), backgroundColor: Colors.red),
        );
      }
    }
  }

  Future<void> _deleteRestaurantPhoto() async {
    try {
      final owner = Provider.of<OwnerProvider>(context, listen: false);
      await owner.deleteRestaurantPhoto();
      setState(() {
        _restaurantPhotoUrl = null;
      });
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Restaurant photo removed')),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Failed: $e'), backgroundColor: Colors.red),
        );
      }
    }
  }

  Future<void> _saveProfile() async {
    if (!_formKey.currentState!.validate()) return;

    setState(() => _isSaving = true);
    final auth = Provider.of<AuthProvider>(context, listen: false);
    final owner = Provider.of<OwnerProvider>(context, listen: false);

    try {
      // 1. Update user profile
      await auth.updateUserProfile(
        name: _nameController.text.trim(),
        preferredLanguage: _selectedLanguage,
        avatarUrl: _avatarUrl,
      );

      // 2. If owner, update restaurant profile & UPI ID
      if (auth.role == 'owner') {
        final upiVal = _upiIdController.text.trim();
        await owner.updateRestaurantProfile(
          name: _restaurantNameController.text.trim(),
          address: _addressController.text.trim(),
          contactPhone: _contactPhoneController.text.trim(),
          upiId: upiVal.isNotEmpty ? upiVal : null,
        );
      }

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Profile updated successfully!'),
            backgroundColor: Colors.green,
          ),
        );
        Navigator.pop(context);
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

  @override
  Widget build(BuildContext context) {
    final auth = Provider.of<AuthProvider>(context);
    final isOwner = auth.role == 'owner';

    return Scaffold(
      appBar: AppBar(
        title: const Text('Edit Profile'),
      ),
      body: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            // User Avatar section
            Center(
              child: Stack(
                children: [
                  InitialsAvatar(
                    name: _nameController.text.isNotEmpty ? _nameController.text : auth.user?['name'],
                    imageUrl: _avatarUrl,
                    radius: 45,
                  ),
                  Positioned(
                    bottom: 0,
                    right: 0,
                    child: CircleAvatar(
                      radius: 16,
                      backgroundColor: AppTheme.primaryOrange,
                      child: IconButton(
                        padding: EdgeInsets.zero,
                        icon: const Icon(Icons.camera_alt, size: 18, color: Colors.white),
                        onPressed: _pickAvatar,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 8),
            Center(
              child: Text(
                'Role: ${(auth.role ?? 'User').toUpperCase()}',
                style: TextStyle(color: Colors.grey.shade600, fontSize: 13, fontWeight: FontWeight.w600),
              ),
            ),
            const SizedBox(height: 20),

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

              // Restaurant Photo
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Row(
                    children: [
                      InitialsAvatar(
                        name: _restaurantNameController.text.isNotEmpty
                            ? _restaurantNameController.text
                            : 'Restaurant',
                        imageUrl: _restaurantPhotoUrl,
                        radius: 30,
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text('Restaurant Banner/Photo', style: TextStyle(fontWeight: FontWeight.bold)),
                            Text(
                              _restaurantPhotoUrl != null ? 'Custom photo set' : 'Using initials fallback',
                              style: TextStyle(fontSize: 12, color: Colors.grey.shade600),
                            ),
                          ],
                        ),
                      ),
                      IconButton(
                        icon: const Icon(Icons.photo_camera, color: AppTheme.primaryOrange),
                        tooltip: 'Upload Restaurant Photo',
                        onPressed: _pickRestaurantPhoto,
                      ),
                      if (_restaurantPhotoUrl != null)
                        IconButton(
                          icon: const Icon(Icons.delete, color: Colors.red),
                          tooltip: 'Remove Photo',
                          onPressed: _deleteRestaurantPhoto,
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

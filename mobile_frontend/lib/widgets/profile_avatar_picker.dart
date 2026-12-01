import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import '../core/localization/app_localizations.dart';
import '../core/services/api_service.dart';
import '../core/theme/app_theme.dart';

class ProfileAvatarPicker extends StatelessWidget {
  final Uint8List? imageBytes;
  final String? avatarUrl;
  final ValueChanged<Uint8List?> onImageSelected;
  final VoidCallback onClear;
  final String? helperText;
  final IconData placeholderIcon;
  final void Function(Uint8List bytes, String filename)? onFilePicked;

  const ProfileAvatarPicker({
    super.key,
    this.imageBytes,
    this.avatarUrl,
    required this.onImageSelected,
    required this.onClear,
    this.helperText,
    this.placeholderIcon = Icons.person,
    this.onFilePicked,
  });

  // Generates a simple 1x1 colored PNG for testing or preset selection
  static Uint8List createPresetAvatarBytes(Color color) {
    return Uint8List.fromList([
      0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A, 0x00, 0x00, 0x00, 0x0D,
      0x49, 0x48, 0x44, 0x52, 0x00, 0x00, 0x00, 0x01, 0x00, 0x00, 0x00, 0x01,
      0x08, 0x06, 0x00, 0x00, 0x00, 0x1F, 0x15, 0xC4, 0x89, 0x00, 0x00, 0x00,
      0x0D, 0x49, 0x44, 0x41, 0x54, 0x78, 0x9C, 0x63, 0xF8, 0xCF, 0xC0, 0x00,
      0x00, 0x03, 0x01, 0x01, 0x00, 0x18, 0xDD, 0x8D, 0xB0, 0x00, 0x00, 0x00,
      0x00, 0x49, 0x45, 0x4E, 0x44, 0xAE, 0x42, 0x60, 0x82,
    ]);
  }

  Future<void> _pickFromGallery(BuildContext context, BuildContext sheetCtx) async {
    Navigator.pop(sheetCtx);
    try {
      final picker = ImagePicker();
      final XFile? file = await picker.pickImage(
        source: ImageSource.gallery,
        maxWidth: 1200,
        maxHeight: 1200,
        imageQuality: 85,
      );
      if (file == null) return;

      final bytes = await file.readAsBytes();
      final validationErr = ApiService.validateImageBytes(bytes);
      if (validationErr != null) {
        if (context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text(validationErr), backgroundColor: Colors.red.shade700),
          );
        }
        return;
      }

      onImageSelected(bytes);
      if (onFilePicked != null) {
        onFilePicked!(bytes, file.name);
      }
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Could not select photo: ${e.toString().replaceAll("Exception: ", "")}'),
            backgroundColor: Colors.red.shade700,
          ),
        );
      }
    }
  }

  void _showAvatarOptions(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    showModalBottomSheet(
      context: context,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
      ),
      builder: (ctx) {
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 20, horizontal: 16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  l10n.translate('choose_photo'),
                  style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
                ),
                const SizedBox(height: 12),
                ListTile(
                  leading: const CircleAvatar(
                    backgroundColor: Color(0xFFFFEFE8),
                    child: Icon(Icons.photo_library, color: AppTheme.primaryOrange),
                  ),
                  title: Text(l10n.translate('choose_from_gallery')),
                  subtitle: const Text('JPEG, PNG, or WebP (max 5 MB)'),
                  onTap: () => _pickFromGallery(context, ctx),
                ),
                const Divider(),
                const SizedBox(height: 6),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceAround,
                  children: [
                    _buildAvatarPreset(ctx, Colors.orange, 'Chef', Icons.restaurant),
                    _buildAvatarPreset(ctx, Colors.blue, 'User', Icons.person),
                    _buildAvatarPreset(ctx, Colors.green, 'Nature', Icons.eco),
                    _buildAvatarPreset(ctx, Colors.purple, 'Star', Icons.star),
                  ],
                ),
                const SizedBox(height: 12),
                if (imageBytes != null || avatarUrl != null) ...[
                  const Divider(),
                  ListTile(
                    leading: const Icon(Icons.delete_outline, color: Colors.red),
                    title: Text(
                      l10n.translate('remove_photo'),
                      style: const TextStyle(color: Colors.red),
                    ),
                    onTap: () {
                      Navigator.pop(ctx);
                      onClear();
                    },
                  ),
                ],
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildAvatarPreset(BuildContext context, Color color, String label, IconData icon) {
    return InkWell(
      onTap: () {
        Navigator.pop(context);
        final bytes = createPresetAvatarBytes(color);
        onImageSelected(bytes);
        if (onFilePicked != null) {
          onFilePicked!(bytes, '${label.toLowerCase()}_preset.png');
        }
      },
      borderRadius: BorderRadius.circular(30),
      child: Column(
        children: [
          CircleAvatar(
            radius: 24,
            backgroundColor: color.withValues(alpha: 0.2),
            child: Icon(icon, color: color, size: 24),
          ),
          const SizedBox(height: 4),
          Text(label, style: const TextStyle(fontSize: 12)),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final hasImage = imageBytes != null;

    return Center(
      child: Column(
        children: [
          Stack(
            children: [
              CircleAvatar(
                radius: 44,
                backgroundColor: Colors.grey.shade200,
                backgroundImage: hasImage ? MemoryImage(imageBytes!) : null,
                child: !hasImage
                    ? Icon(placeholderIcon, size: 48, color: Colors.grey.shade400)
                    : null,
              ),
              PositionTile(
                onTap: () => _showAvatarOptions(context),
                icon: hasImage ? Icons.edit : Icons.add_a_photo,
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            helperText ?? l10n.translate('profile_photo_optional'),
            style: TextStyle(fontSize: 13, color: Colors.grey.shade600, fontWeight: FontWeight.w500),
          ),
          if (hasImage) ...[
            const SizedBox(height: 4),
            TextButton(
              onPressed: onClear,
              child: Text(
                l10n.translate('remove_photo'),
                style: const TextStyle(color: Colors.red, fontSize: 12),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class PositionTile extends StatelessWidget {
  final VoidCallback onTap;
  final IconData icon;

  const PositionTile({super.key, required this.onTap, required this.icon});

  @override
  Widget build(BuildContext context) {
    return Positioned(
      bottom: 0,
      right: 0,
      child: InkWell(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.all(6),
          decoration: const BoxDecoration(
            color: AppTheme.primaryOrange,
            shape: BoxShape.circle,
          ),
          child: Icon(icon, size: 18, color: Colors.white),
        ),
      ),
    );
  }
}

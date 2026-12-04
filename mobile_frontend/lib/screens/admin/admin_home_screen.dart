import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';
import '../../core/localization/app_localizations.dart';
import '../../core/services/api_service.dart';
import '../../core/theme/app_theme.dart';
import '../../providers/admin_provider.dart';
import '../../providers/auth_provider.dart';
import '../../widgets/loading_dialog.dart';
import '../../widgets/missing_email_banner.dart';
import '../../core/widgets/initials_avatar.dart';
import '../auth/login_screen.dart';
import '../profile/edit_profile_screen.dart';

class AdminHomeScreen extends StatefulWidget {
  const AdminHomeScreen({super.key});

  @override
  State<AdminHomeScreen> createState() => _AdminHomeScreenState();
}

class _AdminHomeScreenState extends State<AdminHomeScreen> {
  int _currentIndex = 0;
  String _filter = 'all'; // 'all', 'pending', 'approved'

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      Provider.of<AdminProvider>(context, listen: false).loadInitialData();
    });
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final auth = Provider.of<AuthProvider>(context);
    final admin = Provider.of<AdminProvider>(context);

    final pages = [
      _buildDirectoryTab(context, l10n, auth, admin),
      _buildProfileTab(context, l10n, auth),
    ];

    return Scaffold(
      body: pages[_currentIndex],
      bottomNavigationBar: NavigationBar(
        selectedIndex: _currentIndex,
        onDestinationSelected: (idx) => setState(() => _currentIndex = idx),
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.storefront),
            label: 'Directory',
          ),
          NavigationDestination(
            icon: Icon(Icons.person),
            label: 'Profile',
          ),
        ],
      ),
    );
  }

  Widget _buildDirectoryTab(BuildContext context, AppLocalizations l10n, AuthProvider auth, AdminProvider admin) {
    final stats = admin.stats ?? {};
    final restStats = stats['restaurants'] ?? {};
    final orderStats = stats['orders'] ?? {};

    return Scaffold(
      appBar: AppBar(
        title: const Text('Platform Administration'),
        actions: [
          PopupMenuButton<String>(
            tooltip: l10n.translate('switch_language'),
            icon: const Icon(Icons.language, color: AppTheme.primaryOrange),
            onSelected: (lang) => auth.setLanguage(lang),
            itemBuilder: (context) => const [
              PopupMenuItem(value: 'en', child: Text('English')),
              PopupMenuItem(value: 'hi', child: Text('हिन्दी')),
              PopupMenuItem(value: 'gu', child: Text('ગુજરાતી')),
            ],
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: admin.loadInitialData,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            const MissingEmailBanner(),
            // Stats Banner
            const Text(
              'Platform Overview',
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: AppTheme.textDark),
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: _buildMetricCard(
                    'Restaurants',
                    '${restStats['approved_restaurants'] ?? 0} active / ${restStats['total_restaurants'] ?? 0} total',
                    Icons.storefront,
                    Colors.blue.shade700,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: _buildMetricCard(
                    'Orders Volume',
                    '₹${(double.tryParse('${orderStats['total_delivered_volume']}') ?? 0).toStringAsFixed(0)}',
                    Icons.currency_rupee,
                    AppTheme.accentGreen,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 24),

            // Restaurant filter chips
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text(
                  'Restaurants Directory',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: AppTheme.textDark),
                ),
                Wrap(
                  spacing: 6,
                  children: [
                    ChoiceChip(
                      label: const Text('All', style: TextStyle(fontSize: 12)),
                      selected: _filter == 'all',
                      onSelected: (s) {
                        setState(() => _filter = 'all');
                        admin.loadRestaurants();
                      },
                    ),
                    ChoiceChip(
                      label: const Text('Pending', style: TextStyle(fontSize: 12)),
                      selected: _filter == 'pending',
                      onSelected: (s) {
                        setState(() => _filter = 'pending');
                        admin.loadRestaurants('pending');
                      },
                    ),
                  ],
                ),
              ],
            ),
            const SizedBox(height: 10),

            if (admin.isLoading)
              const Center(child: Padding(padding: EdgeInsets.all(24.0), child: CircularProgressIndicator()))
            else if (admin.restaurants.isEmpty)
              const Center(child: Padding(padding: EdgeInsets.all(24.0), child: Text('No restaurants match filter')))
            else
              ...admin.restaurants.map((rest) => _buildRestaurantCard(context, rest, admin)),
          ],
        ),
      ),
    );
  }

  Widget _buildProfileTab(BuildContext context, AppLocalizations l10n, AuthProvider auth) {
    final user = auth.user ?? {};
    return Scaffold(
      appBar: AppBar(
        title: const Text('Admin Profile'),
        actions: [
          PopupMenuButton<String>(
            tooltip: l10n.translate('switch_language'),
            icon: const Icon(Icons.language, color: AppTheme.primaryOrange),
            onSelected: (lang) => auth.setLanguage(lang),
            itemBuilder: (context) => const [
              PopupMenuItem(value: 'en', child: Text('English')),
              PopupMenuItem(value: 'hi', child: Text('हिन्दी')),
              PopupMenuItem(value: 'gu', child: Text('ગુજરાતી')),
            ],
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Row(
                children: [
                  InitialsAvatar(
                    name: user['name'] ?? 'Admin',
                    imageUrl: user['avatar_url'],
                    radius: 30,
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          user['name'] ?? 'Platform Administrator',
                          style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          user['phone'] ?? '',
                          style: TextStyle(fontSize: 14, color: Colors.grey.shade600),
                        ),
                        const SizedBox(height: 6),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                          decoration: BoxDecoration(
                            color: Colors.blue.shade50,
                            borderRadius: BorderRadius.circular(4),
                          ),
                          child: Text(
                            'ROLE: PLATFORM ADMIN',
                            style: TextStyle(
                              fontSize: 10,
                              fontWeight: FontWeight.bold,
                              color: Colors.blue.shade800,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.edit, color: AppTheme.primaryOrange),
                    tooltip: 'Edit Profile',
                    onPressed: () {
                      Navigator.push(
                        context,
                        MaterialPageRoute(builder: (_) => const EditProfileScreen()),
                      );
                    },
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),
          Card(
            child: Column(
              children: [
                ListTile(
                  leading: const Icon(Icons.language, color: AppTheme.primaryOrange),
                  title: Text(l10n.translate('switch_language')),
                  subtitle: Text(
                    auth.locale.languageCode == 'hi'
                        ? 'हिन्दी'
                        : auth.locale.languageCode == 'gu'
                            ? 'ગુજરાતી'
                            : 'English',
                  ),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () {
                    showModalBottomSheet(
                      context: context,
                      builder: (ctx) => SafeArea(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            ListTile(
                              title: const Text('English'),
                              trailing: auth.locale.languageCode == 'en' ? const Icon(Icons.check, color: AppTheme.primaryOrange) : null,
                              onTap: () {
                                auth.setLanguage('en');
                                Navigator.pop(ctx);
                              },
                            ),
                            ListTile(
                              title: const Text('हिन्दी'),
                              trailing: auth.locale.languageCode == 'hi' ? const Icon(Icons.check, color: AppTheme.primaryOrange) : null,
                              onTap: () {
                                auth.setLanguage('hi');
                                Navigator.pop(ctx);
                              },
                            ),
                            ListTile(
                              title: const Text('ગુજરાતી'),
                              trailing: auth.locale.languageCode == 'gu' ? const Icon(Icons.check, color: AppTheme.primaryOrange) : null,
                              onTap: () {
                                auth.setLanguage('gu');
                                Navigator.pop(ctx);
                              },
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
                const Divider(height: 1),
                ListTile(
                  leading: const Icon(Icons.logout, color: Colors.red),
                  title: Text(l10n.translate('logout'), style: const TextStyle(color: Colors.red)),
                  onTap: () async {
                    await auth.logout();
                    if (context.mounted) {
                      Navigator.of(context).pushAndRemoveUntil(
                        MaterialPageRoute(builder: (_) => const LoginScreen()),
                        (route) => false,
                      );
                    }
                  },
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildMetricCard(String title, String value, IconData icon, Color color) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icon, color: color, size: 24),
            const SizedBox(height: 8),
            Text(title, style: const TextStyle(fontSize: 12, color: Colors.grey)),
            const SizedBox(height: 4),
            Text(value, style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold, color: color)),
          ],
        ),
      ),
    );
  }

  Widget _buildRestaurantCard(BuildContext context, dynamic rest, AdminProvider admin) {
    final status = rest['approval_status'] ?? 'pending';
    final isPending = status == 'pending';
    final isApproved = status == 'approved';
    final hasUpi = rest['upi_id'] != null;
    final isUpiVerified = rest['upi_verification_status'] == 'verified';

    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                InitialsAvatar(
                  name: rest['name'] ?? 'Kitchen',
                  imageUrl: rest['photo_url'] ?? rest['logo_url'],
                  radius: 22,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    rest['name'] ?? '',
                    style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                  decoration: BoxDecoration(
                    color: isApproved ? Colors.green.shade50 : Colors.amber.shade50,
                    borderRadius: BorderRadius.circular(4),
                  ),
                  child: Text(
                    status.toString().toUpperCase(),
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.bold,
                      color: isApproved ? Colors.green.shade800 : Colors.amber.shade900,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              'Owner: ${rest['owner_name']} • ${rest['owner_phone']}',
              style: TextStyle(fontSize: 13, color: Colors.grey.shade700),
            ),
            if (rest['address'] != null)
              Text(
                'Address: ${rest['address']}',
                style: TextStyle(fontSize: 12, color: Colors.grey.shade600),
              ),
            if (hasUpi) ...[
              const SizedBox(height: 6),
              Row(
                children: [
                  const Icon(Icons.qr_code, size: 14, color: AppTheme.primaryOrange),
                  const SizedBox(width: 4),
                  Text(
                    'UPI: ${rest['upi_id']} (${rest['upi_account_type']})',
                    style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
                  ),
                  const SizedBox(width: 6),
                  Text(
                    isUpiVerified ? '✓ Verified' : '⚠ Unverified',
                    style: TextStyle(
                      fontSize: 11,
                      color: isUpiVerified ? Colors.green : Colors.orange.shade900,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ],
              ),
            ],
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                if (isPending)
                  ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(backgroundColor: AppTheme.accentGreen),
                    onPressed: () async {
                      LoadingDialog.show(context, message: 'Approving restaurant...');
                      try {
                        await admin.approveRestaurant(rest['id'], verifyUpi: true);
                      } finally {
                        if (context.mounted) LoadingDialog.hide(context);
                      }
                    },
                    icon: const Icon(Icons.check, size: 16),
                    label: const Text('Approve Restaurant', style: TextStyle(fontSize: 12)),
                  )
                else if (isApproved)
                  OutlinedButton(
                    style: OutlinedButton.styleFrom(foregroundColor: Colors.red),
                    onPressed: () async {
                      LoadingDialog.show(context, message: 'Updating status...');
                      try {
                        await admin.updateRestaurantStatus(rest['id'], 'suspended');
                      } finally {
                        if (context.mounted) LoadingDialog.hide(context);
                      }
                    },
                    child: const Text('Suspend', style: TextStyle(fontSize: 12)),
                  ),
                if (hasUpi && !isUpiVerified)
                  OutlinedButton(
                    onPressed: () async {
                      LoadingDialog.show(context, message: 'Verifying UPI...');
                      try {
                        await admin.verifyUpi(rest['id'], 'verified');
                      } finally {
                        if (context.mounted) LoadingDialog.hide(context);
                      }
                    },
                    child: const Text('Verify UPI', style: TextStyle(fontSize: 12)),
                  ),
                OutlinedButton.icon(
                  onPressed: () => _showEditRestaurantOwnerDialog(context, rest, admin),
                  icon: const Icon(Icons.edit, size: 15),
                  label: const Text('Edit', style: TextStyle(fontSize: 12)),
                ),
                OutlinedButton.icon(
                  onPressed: () => _showResetOwnerPasswordDialog(context, rest, admin),
                  icon: const Icon(Icons.lock_reset, size: 15, color: AppTheme.primaryOrange),
                  label: const Text('Reset Password', style: TextStyle(fontSize: 12)),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  void _showEditRestaurantOwnerDialog(BuildContext context, dynamic rest, AdminProvider admin) {
    final formKey = GlobalKey<FormState>();
    final restNameCtrl = TextEditingController(text: rest['name'] ?? '');
    final restPhoneCtrl = TextEditingController(text: rest['contact_phone'] ?? '');
    final restAddrCtrl = TextEditingController(text: rest['address'] ?? '');
    final upiCtrl = TextEditingController(text: rest['upi_id'] ?? '');
    final ownerNameCtrl = TextEditingController(text: rest['owner_name'] ?? '');
    final ownerPhoneCtrl = TextEditingController(text: rest['owner_phone'] ?? '');
    final ownerEmailCtrl = TextEditingController(text: rest['owner_email'] ?? '');
    String upiType = rest['upi_account_type'] ?? 'merchant';
    String approvalStatus = rest['approval_status'] ?? 'pending';

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: Text('Edit: ${rest['name'] ?? 'Restaurant'}'),
          content: SizedBox(
            width: double.maxFinite,
            child: SingleChildScrollView(
              child: Form(
                key: formKey,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('Restaurant Details', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        InitialsAvatar(
                          name: rest['name'] ?? 'Kitchen',
                          imageUrl: rest['photo_url'] ?? rest['logo_url'],
                          radius: 24,
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Wrap(
                            spacing: 6,
                            children: [
                              OutlinedButton.icon(
                                icon: const Icon(Icons.photo_camera, size: 16),
                                label: const Text('Change Photo', style: TextStyle(fontSize: 12)),
                                onPressed: () async {
                                  final picker = ImagePicker();
                                  final XFile? file = await picker.pickImage(
                                    source: ImageSource.gallery,
                                    maxWidth: 1200,
                                    maxHeight: 1200,
                                    imageQuality: 85,
                                  );
                                  if (file == null) return;
                                  final bytes = await file.readAsBytes();
                                  final err = ApiService.validateImageBytes(bytes);
                                  if (err != null) {
                                    if (context.mounted) {
                                      ScaffoldMessenger.of(context).showSnackBar(
                                        SnackBar(content: Text(err), backgroundColor: Colors.red),
                                      );
                                    }
                                    return;
                                  }
                                  await admin.uploadRestaurantPhoto(rest['id'], bytes, file.name);
                                  if (ctx.mounted) Navigator.pop(ctx);
                                  if (context.mounted) {
                                    ScaffoldMessenger.of(context).showSnackBar(
                                      const SnackBar(content: Text('Restaurant photo updated')),
                                    );
                                  }
                                },
                              ),
                              if (rest['photo_url'] != null)
                                TextButton(
                                  onPressed: () async {
                                    await admin.deleteRestaurantPhoto(rest['id']);
                                    if (ctx.mounted) Navigator.pop(ctx);
                                  },
                                  child: const Text('Remove', style: TextStyle(color: Colors.red, fontSize: 12)),
                                ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    TextFormField(
                      controller: restNameCtrl,
                      decoration: const InputDecoration(labelText: 'Restaurant Name'),
                      validator: (v) => v == null || v.trim().isEmpty ? 'Required' : null,
                    ),
                    const SizedBox(height: 8),
                    TextFormField(
                      controller: restPhoneCtrl,
                      decoration: const InputDecoration(labelText: 'Contact Phone'),
                      validator: (v) => v == null || v.trim().isEmpty ? 'Required' : null,
                    ),
                    const SizedBox(height: 8),
                    TextFormField(
                      controller: restAddrCtrl,
                      maxLines: 2,
                      decoration: const InputDecoration(labelText: 'Address'),
                    ),
                    const SizedBox(height: 8),
                    TextFormField(
                      controller: upiCtrl,
                      decoration: const InputDecoration(labelText: 'UPI ID (Optional)'),
                    ),
                    const SizedBox(height: 8),
                    DropdownButtonFormField<String>(
                      value: upiType,
                      decoration: const InputDecoration(labelText: 'UPI Account Type'),
                      items: const [
                        DropdownMenuItem(value: 'merchant', child: Text('Merchant')),
                        DropdownMenuItem(value: 'personal', child: Text('Personal')),
                      ],
                      onChanged: (v) {
                        if (v != null) setDialogState(() => upiType = v);
                      },
                    ),
                    const SizedBox(height: 8),
                    DropdownButtonFormField<String>(
                      value: approvalStatus,
                      decoration: const InputDecoration(labelText: 'Approval Status'),
                      items: const [
                        DropdownMenuItem(value: 'pending', child: Text('Pending')),
                        DropdownMenuItem(value: 'approved', child: Text('Approved')),
                        DropdownMenuItem(value: 'suspended', child: Text('Suspended')),
                        DropdownMenuItem(value: 'rejected', child: Text('Rejected')),
                      ],
                      onChanged: (v) {
                        if (v != null) setDialogState(() => approvalStatus = v);
                      },
                    ),
                    const Divider(height: 22),
                    const Text('Owner Account Details', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
                    const SizedBox(height: 8),
                    TextFormField(
                      controller: ownerNameCtrl,
                      decoration: const InputDecoration(labelText: 'Owner Name'),
                      validator: (v) => v == null || v.trim().isEmpty ? 'Required' : null,
                    ),
                    const SizedBox(height: 8),
                    TextFormField(
                      controller: ownerPhoneCtrl,
                      keyboardType: TextInputType.phone,
                      decoration: const InputDecoration(labelText: 'Owner Login Phone'),
                      validator: (v) => v == null || v.trim().isEmpty ? 'Required' : null,
                    ),
                    const SizedBox(height: 8),
                    TextFormField(
                      controller: ownerEmailCtrl,
                      keyboardType: TextInputType.emailAddress,
                      decoration: const InputDecoration(labelText: 'Owner Email'),
                      validator: (v) {
                        final t = v?.trim() ?? '';
                        if (t.isNotEmpty && !RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]{2,}$').hasMatch(t)) {
                          return 'Invalid email';
                        }
                        return null;
                      },
                    ),
                  ],
                ),
              ),
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
            ElevatedButton(
              onPressed: () async {
                if (!formKey.currentState!.validate()) return;
                final confirmed = await showDialog<bool>(
                  context: ctx,
                  builder: (c2) => AlertDialog(
                    title: const Text('Confirm Changes'),
                    content: const Text('Save these restaurant and owner account updates?'),
                    actions: [
                      TextButton(onPressed: () => Navigator.pop(c2, false), child: const Text('Back')),
                      ElevatedButton(onPressed: () => Navigator.pop(c2, true), child: const Text('Confirm')),
                    ],
                  ),
                );
                if (confirmed != true) return;
                if (ctx.mounted) Navigator.pop(ctx);
                try {
                  await admin.updateRestaurantAndOwner(rest['id'], {
                    'name': restNameCtrl.text.trim(),
                    'contact_phone': restPhoneCtrl.text.trim(),
                    'address': restAddrCtrl.text.trim(),
                    'upi_id': upiCtrl.text.trim().isNotEmpty ? upiCtrl.text.trim() : null,
                    'upi_account_type': upiType,
                    'approval_status': approvalStatus,
                    'owner_name': ownerNameCtrl.text.trim(),
                    'owner_phone': ownerPhoneCtrl.text.trim(),
                    if (ownerEmailCtrl.text.trim().isNotEmpty)
                      'owner_email': ownerEmailCtrl.text.trim().toLowerCase(),
                  });
                  if (context.mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                        content: Text('Restaurant & owner details updated'),
                        backgroundColor: Colors.green,
                      ),
                    );
                  }
                } catch (e) {
                  if (context.mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text(e.toString().replaceAll('Exception: ', '')),
                        backgroundColor: Colors.red,
                      ),
                    );
                  }
                }
              },
              child: const Text('Save Changes'),
            ),
          ],
        ),
      ),
    );
  }

  void _showResetOwnerPasswordDialog(BuildContext context, dynamic rest, AdminProvider admin) {
    final formKey = GlobalKey<FormState>();
    final passCtrl = TextEditingController();
    final confirmCtrl = TextEditingController();

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Reset Owner Password (${rest['owner_name'] ?? ''})'),
        content: Form(
          key: formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text(
                'Enter a new password for the restaurant owner. Their active sessions will be signed out.',
                style: TextStyle(fontSize: 12, color: Colors.black54),
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: passCtrl,
                obscureText: true,
                decoration: const InputDecoration(labelText: 'New Password'),
                validator: (v) => v == null || v.length < 6 ? 'Min 6 characters' : null,
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: confirmCtrl,
                obscureText: true,
                decoration: const InputDecoration(labelText: 'Confirm New Password'),
                validator: (v) => v != passCtrl.text ? 'Passwords do not match' : null,
              ),
            ],
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: AppTheme.primaryOrange),
            onPressed: () async {
              if (!formKey.currentState!.validate()) return;
              final confirmed = await showDialog<bool>(
                context: ctx,
                builder: (c2) => AlertDialog(
                  title: const Text('Confirm Password Reset'),
                  content: Text('Reset password for ${rest['owner_name'] ?? 'owner'} and revoke active sessions?'),
                  actions: [
                    TextButton(onPressed: () => Navigator.pop(c2, false), child: const Text('Back')),
                    ElevatedButton(onPressed: () => Navigator.pop(c2, true), child: const Text('Reset')),
                  ],
                ),
              );
              if (confirmed != true) return;
              if (ctx.mounted) Navigator.pop(ctx);
              try {
                await admin.resetOwnerPassword(rest['id'], passCtrl.text);
                if (context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text('Owner password reset successfully'),
                      backgroundColor: Colors.green,
                    ),
                  );
                }
              } catch (e) {
                if (context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text(e.toString().replaceAll('Exception: ', '')),
                      backgroundColor: Colors.red,
                    ),
                  );
                }
              }
            },
            child: const Text('Reset Password', style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );
  }
}

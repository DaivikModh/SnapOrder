import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../core/localization/app_localizations.dart';
import '../../core/theme/app_theme.dart';
import '../../providers/admin_provider.dart';
import '../../providers/auth_provider.dart';
import '../../widgets/loading_dialog.dart';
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
            Row(
              children: [
                if (isPending)
                  Expanded(
                    child: ElevatedButton.icon(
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
                    ),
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
                const SizedBox(width: 8),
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
              ],
            ),
          ],
        ),
      ),
    );
  }
}

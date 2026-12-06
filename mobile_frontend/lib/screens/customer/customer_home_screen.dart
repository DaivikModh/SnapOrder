import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../core/localization/app_localizations.dart';
import '../../core/services/external_launch_service.dart';
import '../../core/theme/app_theme.dart';
import '../../core/services/location_service.dart';
import '../../providers/auth_provider.dart';
import '../../providers/customer_provider.dart';
import '../../widgets/active_order_banner.dart';
import '../../widgets/missing_email_banner.dart';
import '../../core/widgets/initials_avatar.dart';
import '../auth/login_screen.dart';
import '../profile/edit_profile_screen.dart';
import 'cart_checkout_screen.dart';
import 'order_history_screen.dart';
import 'saved_addresses_screen.dart';
import '../../widgets/loading_dialog.dart';

class CustomerHomeScreen extends StatefulWidget {
  const CustomerHomeScreen({super.key});

  @override
  State<CustomerHomeScreen> createState() => _CustomerHomeScreenState();
}

class _CustomerHomeScreenState extends State<CustomerHomeScreen> {
  int _currentIndex = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      Provider.of<CustomerProvider>(context, listen: false).loadInitialData();
    });
  }

  void _showRestaurantPicker() {
    final cust = Provider.of<CustomerProvider>(context, listen: false);
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) {
        return Container(
          padding: const EdgeInsets.all(20),
          height: MediaQuery.of(ctx).size.height * 0.6,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Select Tiffin Service',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 12),
              Expanded(
                child: ListView.builder(
                  itemCount: cust.approvedRestaurants.length,
                  itemBuilder: (context, idx) {
                    final rest = cust.approvedRestaurants[idx];
                    return Card(
                      margin: const EdgeInsets.symmetric(vertical: 6),
                      child: ListTile(
                        leading: InitialsAvatar(
                          name: rest['name'] ?? 'Kitchen',
                          imageUrl: rest['photo_url'] ?? rest['logo_url'],
                          radius: 22,
                        ),
                        title: Text(rest['name'] ?? '', style: const TextStyle(fontWeight: FontWeight.bold)),
                        subtitle: Text(rest['address'] ?? ''),
                        trailing: ElevatedButton(
                          onPressed: () {
                            cust.linkRestaurant(rest['id']);
                            Navigator.pop(ctx);
                          },
                          child: const Text('Select'),
                        ),
                      ),
                    );
                  },
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final auth = Provider.of<AuthProvider>(context);
    final cust = Provider.of<CustomerProvider>(context);

    final pages = [
      _buildMenuTab(context, l10n, cust),
      const OrderHistoryScreen(),
      _buildProfileTab(context, l10n, auth, cust),
    ];

    return Scaffold(
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(l10n.translate('app_title')),
            if (cust.linkedRestaurant != null)
              Text(
                '📍 ${cust.linkedRestaurant?['name']}',
                style: TextStyle(fontSize: 12, color: Colors.grey.shade700, fontWeight: FontWeight.normal),
              ),
          ],
        ),
        actions: [
          // Language selector
          PopupMenuButton<String>(
            tooltip: l10n.translate('switch_language'),
            icon: const Icon(Icons.language, color: AppTheme.primaryOrange),
            onSelected: (lang) => auth.setLanguage(lang),
            itemBuilder: (context) => [
              const PopupMenuItem(value: 'en', child: Text('English')),
              const PopupMenuItem(value: 'hi', child: Text('हिन्दी')),
              const PopupMenuItem(value: 'gu', child: Text('ગુજરાતી')),
            ],
          ),
        ],
      ),
      body: Column(
        children: [
          const MissingEmailBanner(),
          Expanded(child: pages[_currentIndex]),
        ],
      ),
      bottomNavigationBar: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (cust.hasActiveOrder && cust.latestActiveOrder != null)
            ActiveOrderBanner(
              order: cust.latestActiveOrder!,
              totalActiveCount: cust.activeOrders.length,
              onTap: () {
                setState(() => _currentIndex = 1);
              },
            ),
          NavigationBar(
            selectedIndex: _currentIndex,
            onDestinationSelected: (idx) => setState(() => _currentIndex = idx),
            destinations: [
              NavigationDestination(
                icon: const Icon(Icons.restaurant_menu),
                label: l10n.translate('today_menu'),
              ),
              NavigationDestination(
                icon: const Icon(Icons.receipt_long_rounded),
                label: l10n.translate('my_orders'),
              ),
              const NavigationDestination(
                icon: Icon(Icons.person),
                label: 'Profile',
              ),
            ],
          ),
        ],
      ),
      floatingActionButton: _currentIndex == 0 && cust.cartCount > 0
          ? FloatingActionButton.extended(
              backgroundColor: AppTheme.primaryOrange,
              onPressed: () {
                Navigator.push(
                  context,
                  MaterialPageRoute(builder: (_) => const CartCheckoutScreen()),
                );
              },
              icon: const Icon(Icons.shopping_bag_outlined, color: Colors.white),
              label: Text(
                'Cart (${cust.cartCount}) • ₹${cust.cartSubtotal.toStringAsFixed(0)}',
                style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
              ),
            )
          : null,
    );
  }

  Widget _buildMenuTab(BuildContext context, AppLocalizations l10n, CustomerProvider cust) {
    if (cust.isLoading) {
      return const Center(child: CircularProgressIndicator());
    }

    if (cust.linkedRestaurant == null) {
      return RefreshIndicator(
        onRefresh: cust.loadInitialData,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Card(
              color: Colors.orange.shade50,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Icon(
                          cust.isLocationEnabled ? Icons.location_on : Icons.location_off,
                          color: cust.isLocationEnabled ? Colors.green.shade700 : AppTheme.primaryOrange,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            l10n.translate('choose_restaurant'),
                            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Text(
                      cust.isLocationEnabled
                          ? 'Showing nearby approved tiffin services.'
                          : l10n.translate('location_unavailable_note'),
                      style: TextStyle(fontSize: 13, color: Colors.grey.shade800),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 16),
            Text(
              l10n.translate('all_restaurants'),
              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 8),
            if (cust.approvedRestaurants.isEmpty)
              Padding(
                padding: const EdgeInsets.all(24.0),
                child: Center(
                  child: Text(
                    'No restaurants found. Please pull down to refresh.',
                    style: TextStyle(color: Colors.grey.shade600),
                  ),
                ),
              )
            else
              ...cust.approvedRestaurants.map((rest) {
                return Card(
                  margin: const EdgeInsets.only(bottom: 10),
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        InitialsAvatar(
                          name: rest['name'] ?? 'Kitchen',
                          imageUrl: rest['photo_url'] ?? rest['logo_url'],
                          radius: 22,
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                rest['name'] ?? '',
                                style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
                              ),
                              if (rest['address'] != null) ...[
                                const SizedBox(height: 3),
                                Text(
                                  rest['address'],
                                  style: TextStyle(fontSize: 12, color: Colors.grey.shade700),
                                ),
                              ],
                              if (rest['contact_phone'] != null) ...[
                                const SizedBox(height: 2),
                                Text(
                                  'Phone: ${rest['contact_phone']}',
                                  style: TextStyle(fontSize: 11, color: Colors.grey.shade600),
                                ),
                              ],
                            ],
                          ),
                        ),
                        const SizedBox(width: 8),
                        ElevatedButton(
                          style: ElevatedButton.styleFrom(
                            backgroundColor: AppTheme.primaryOrange,
                            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                          ),
                          onPressed: () async {
                            LoadingDialog.show(context, message: 'Connecting to restaurant...');
                            try {
                              await cust.linkRestaurant(rest['id']);
                            } finally {
                              if (context.mounted) LoadingDialog.hide(context);
                            }
                          },
                          child: const Text('Select', style: TextStyle(color: Colors.white)),
                        ),
                      ],
                    ),
                  ),
                );
              }),
          ],
        ),
      );
    }

    final menu = cust.todayMenu;
    if (menu == null) {
      return RefreshIndicator(
        onRefresh: cust.loadInitialData,
        child: SingleChildScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.all(24),
          child: Column(
            children: [
              _buildRestaurantHeader(cust.linkedRestaurant!),
              if (!cust.hasActiveOrder)
                _buildCallRestaurantCard(context, l10n, cust.linkedRestaurant!),
              const SizedBox(height: 32),
              Icon(Icons.schedule_outlined, size: 64, color: Colors.orange.shade300),
              const SizedBox(height: 16),
              Text(
                cust.menuMessage ?? l10n.translate('no_menu_published'),
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
              ),
              const SizedBox(height: 8),
              Text(
                cust.menuMessage != null && cust.menuMessage!.contains('approval')
                    ? 'Please switch to another approved tiffin service.'
                    : 'The kitchen is preparing fresh batches. Pull down to refresh.',
                textAlign: TextAlign.center,
                style: const TextStyle(color: Colors.grey),
              ),
              const SizedBox(height: 16),
              OutlinedButton.icon(
                onPressed: _showRestaurantPicker,
                icon: const Icon(Icons.swap_horiz),
                label: const Text('Change Tiffin Service'),
              ),
            ],
          ),
        ),
      );
    }

    final items = (menu['items'] as List<dynamic>? ?? []);
    final addons = (menu['addons'] as List<dynamic>? ?? []);

    return RefreshIndicator(
      onRefresh: cust.loadInitialData,
      child: ListView(
        padding: EdgeInsets.fromLTRB(16, 16, 16, cust.hasActiveOrder ? 90 : 16),
        children: [
          _buildRestaurantHeader(cust.linkedRestaurant!),
          if (!cust.hasActiveOrder)
            _buildCallRestaurantCard(context, l10n, cust.linkedRestaurant!),
          const SizedBox(height: 16),
          Text(
            l10n.translate('today_menu'),
            style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: AppTheme.textDark),
          ),
          const SizedBox(height: 10),

          // Thali items
          ...items.map((item) => _buildThaliCard(context, item, l10n, cust)),

          // Extra Add-ons catalogue
          if (addons.isNotEmpty) ...[
            const SizedBox(height: 20),
            Text(
              l10n.translate('add_ons'),
              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: AppTheme.textDark),
            ),
            const SizedBox(height: 10),
            ...addons.map((a) => _buildAddonItem(a, cust)),
          ],
          const SizedBox(height: 80),
        ],
      ),
    );
  }

  Widget _buildRestaurantHeader(Map<String, dynamic> rest) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.orange.shade50,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: Colors.orange.shade200),
      ),
      child: Row(
        children: [
          InitialsAvatar(
            name: rest['name'] ?? 'Kitchen',
            imageUrl: rest['photo_url'] ?? rest['logo_url'],
            radius: 24,
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  rest['name'] ?? '',
                  style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: AppTheme.textDark),
                ),
                Text(
                  rest['address'] ?? '',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 12, color: Colors.grey.shade700),
                ),
                const SizedBox(height: 2),
                Row(
                  children: [
                    const Icon(Icons.phone, size: 12, color: AppTheme.accentGreen),
                    const SizedBox(width: 4),
                    Text(
                      rest['contact_phone'] ?? '',
                      style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: AppTheme.accentGreen),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          OutlinedButton(
            style: OutlinedButton.styleFrom(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              minimumSize: const Size(60, 32),
            ),
            onPressed: _showRestaurantPicker,
            child: const Text('Change', style: TextStyle(fontSize: 12)),
          ),
        ],
      ),
    );
  }

  Widget _buildCallRestaurantCard(BuildContext context, AppLocalizations l10n, Map<String, dynamic> rest) {
    final phone = rest['contact_phone']?.toString().trim() ?? '';
    if (phone.isEmpty) return const SizedBox.shrink();

    return Container(
      margin: const EdgeInsets.symmetric(vertical: 8),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.blue.shade50,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.blue.shade200, width: 1),
      ),
      child: Row(
        children: [
          CircleAvatar(
            backgroundColor: Colors.blue.shade100,
            radius: 20,
            child: const Icon(Icons.phone_in_talk, color: Colors.blue, size: 20),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  l10n.translate('call_for_manual_order'),
                  style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: Colors.black87),
                ),
                const SizedBox(height: 2),
                Text(
                  '📞 $phone',
                  style: TextStyle(fontSize: 12, color: Colors.blue.shade900, fontWeight: FontWeight.w600),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          ElevatedButton.icon(
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.blue.shade700,
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              minimumSize: const Size(70, 34),
            ),
            onPressed: () async {
              final ok = await ExternalLaunchService.launchDialer(phone);
              if (!ok && context.mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(content: Text(l10n.translate('unable_to_open_dialer'))),
                );
              }
            },
            icon: const Icon(Icons.call, size: 14),
            label: Text(l10n.translate('call_restaurant'), style: const TextStyle(fontSize: 11)),
          ),
        ],
      ),
    );
  }

  Widget _buildThaliCard(BuildContext context, dynamic item, AppLocalizations l10n, CustomerProvider cust) {
    final components = (item['components'] as List<dynamic>? ?? []);
    final price = double.tryParse('${item['price']}') ?? 0;

    return Card(
      margin: const EdgeInsets.only(bottom: 16),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Expanded(
                  child: Text(
                    item['display_name'] ?? item['name_en_snapshot'] ?? 'Daily Thali',
                    style: const TextStyle(fontSize: 17, fontWeight: FontWeight.bold),
                  ),
                ),
                Text(
                  '₹${price.toStringAsFixed(0)}',
                  style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: AppTheme.primaryOrange),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Text(
              l10n.translate('included_components'),
              style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: AppTheme.textMuted),
            ),
            const SizedBox(height: 6),
            Wrap(
              spacing: 6,
              runSpacing: 4,
              children: components.map<Widget>((c) {
                return Chip(
                  backgroundColor: Colors.grey.shade100,
                  label: Text(
                    c['display_name'] ?? c['component_name_snapshot'] ?? '',
                    style: const TextStyle(fontSize: 12),
                  ),
                );
              }).toList(),
            ),
            const SizedBox(height: 14),
            Row(
              children: [
                Expanded(
                  child: ElevatedButton.icon(
                    onPressed: () {
                      cust.addThaliToCart(item);
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: Text(l10n.translate('thali_added')),
                          duration: const Duration(seconds: 1),
                        ),
                      );
                    },
                    icon: const Icon(Icons.add_shopping_cart, size: 18),
                    label: Text(l10n.translate('add_thali_to_cart')),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildAddonItem(dynamic addon, CustomerProvider cust) {
    final id = addon['id'] is int
        ? addon['id'] as int
        : int.tryParse('${addon['id']}') ?? 0;
    final qty = cust.cartAddons[id] ?? 0;
    final price = double.tryParse('${addon['price']}') ?? 0;
    final pieces = (addon['pieces'] is int)
        ? addon['pieces'] as int
        : (int.tryParse('${addon['pieces']}') ?? 1);

    final pieceLabel = pieces > 1 ? 'for $pieces pcs' : 'for 1 pc';
    final desc = addon['display_description'] ?? addon['description_en'];
    final descText = (desc != null && desc.toString().trim().isNotEmpty) ? ' • ${desc.toString().trim()}' : '';

    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      child: ListTile(
        title: Row(
          children: [
            Expanded(
              child: Text(
                addon['display_name'] ?? addon['name_en'] ?? '',
                style: const TextStyle(fontWeight: FontWeight.w600),
              ),
            ),
            if (pieces > 1)
              Container(
                margin: const EdgeInsets.only(left: 6),
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(
                  color: Colors.orange.shade50,
                  borderRadius: BorderRadius.circular(4),
                  border: Border.all(color: Colors.orange.shade200),
                ),
                child: Text(
                  '$pieces pcs',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.bold,
                    color: Colors.orange.shade900,
                  ),
                ),
              ),
          ],
        ),
        subtitle: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const SizedBox(height: 2),
            Text(
              '₹${price.toStringAsFixed(0)} $pieceLabel$descText',
              style: TextStyle(
                color: Colors.grey.shade800,
                fontSize: 13,
                fontWeight: FontWeight.w500,
              ),
            ),
            if (qty > 0) ...[
              const SizedBox(height: 2),
              Text(
                'Selected: $qty portion${qty > 1 ? 's' : ''}${pieces > 1 ? ' (${qty * pieces} pcs total)' : ''} = ₹${(price * qty).toStringAsFixed(0)}',
                style: const TextStyle(
                  color: AppTheme.primaryOrange,
                  fontSize: 12,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ],
          ],
        ),
        trailing: qty == 0
            ? OutlinedButton(
                onPressed: () => cust.setAddonQuantity(addon, 1),
                child: const Text('Add'),
              )
            : Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  IconButton(
                    icon: const Icon(Icons.remove_circle_outline, color: AppTheme.primaryOrange),
                    onPressed: () => cust.setAddonQuantity(addon, qty - 1),
                  ),
                  Text('$qty', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
                  IconButton(
                    icon: const Icon(Icons.add_circle, color: AppTheme.primaryOrange),
                    onPressed: () => cust.setAddonQuantity(addon, qty + 1),
                  ),
                ],
              ),
      ),
    );
  }

  Widget _buildProfileTab(BuildContext context, AppLocalizations l10n, AuthProvider auth, CustomerProvider cust) {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Row(
              children: [
                InitialsAvatar(
                  name: auth.user?['name'] ?? 'Customer',
                  imageUrl: auth.user?['avatar_url'],
                  radius: 30,
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        auth.user?['name'] ?? 'Customer',
                        style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                      ),
                      Text(
                        auth.user?['phone'] ?? '',
                        style: TextStyle(color: Colors.grey.shade600),
                      ),
                      const SizedBox(height: 4),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                        decoration: BoxDecoration(
                          color: Colors.green.shade50,
                          borderRadius: BorderRadius.circular(4),
                        ),
                        child: Text(
                          'Role: Customer',
                          style: TextStyle(fontSize: 11, color: Colors.green.shade800),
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

        // Location Access Card (Change 3 Feature 2)
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(
                      cust.isLocationEnabled ? Icons.location_on : Icons.location_off,
                      color: cust.isLocationEnabled ? Colors.green.shade600 : AppTheme.primaryOrange,
                    ),
                    const SizedBox(width: 8),
                    Text(
                      l10n.translate('location_access'),
                      style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                    ),
                    const Spacer(),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                      decoration: BoxDecoration(
                        color: cust.isLocationEnabled ? Colors.green.shade50 : Colors.orange.shade50,
                        borderRadius: BorderRadius.circular(4),
                        border: Border.all(
                          color: cust.isLocationEnabled ? Colors.green.shade300 : Colors.orange.shade300,
                        ),
                      ),
                      child: Text(
                        cust.isLocationEnabled
                            ? l10n.translate('location_enabled')
                            : l10n.translate('location_denied'),
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.bold,
                          color: cust.isLocationEnabled ? Colors.green.shade800 : Colors.orange.shade900,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Text(
                  cust.isLocationEnabled
                      ? (cust.userLocation != null
                          ? 'Active (${cust.userLocation!.latitude.toStringAsFixed(4)}, ${cust.userLocation!.longitude.toStringAsFixed(4)})'
                          : l10n.translate('location_enabled'))
                      : (cust.locationState == LocationPermissionState.permanentlyDenied
                          ? l10n.translate('location_settings_hint')
                          : l10n.translate('location_description')),
                  style: TextStyle(fontSize: 13, color: Colors.grey.shade700),
                ),
                const SizedBox(height: 12),
                if (!cust.isLocationEnabled) ...[
                  if (cust.locationState == LocationPermissionState.permanentlyDenied)
                    ElevatedButton.icon(
                      style: ElevatedButton.styleFrom(backgroundColor: AppTheme.primaryOrange),
                      onPressed: () async {
                        final opened = await cust.openLocationSettings();
                        if (!opened && context.mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(content: Text(l10n.translate('location_settings_hint'))),
                          );
                        }
                      },
                      icon: const Icon(Icons.settings, size: 16, color: Colors.white),
                      label: Text(l10n.translate('open_settings'), style: const TextStyle(color: Colors.white)),
                    )
                  else
                    ElevatedButton.icon(
                      style: ElevatedButton.styleFrom(backgroundColor: AppTheme.primaryOrange),
                      onPressed: () async {
                        final res = await cust.requestLocationPermission();
                        if (context.mounted) {
                          if (res == LocationPermissionState.granted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(content: Text(l10n.translate('location_granted_msg'))),
                            );
                          } else {
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(content: Text(l10n.translate('location_denied_msg'))),
                            );
                          }
                        }
                      },
                      icon: const Icon(Icons.my_location, size: 16, color: Colors.white),
                      label: Text(l10n.translate('enable_location'), style: const TextStyle(color: Colors.white)),
                    ),
                ],
              ],
            ),
          ),
        ),
        const SizedBox(height: 16),
        ListTile(
          leading: const Icon(Icons.location_on_outlined, color: AppTheme.primaryOrange),
          title: Text(l10n.translate('saved_addresses')),
          subtitle: Text('${cust.addresses.length} ${l10n.translate('delivery_address').toLowerCase()}'),
          trailing: const Icon(Icons.arrow_forward_ios, size: 16),
          onTap: () {
            Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const SavedAddressesScreen()),
            );
          },
        ),
        const Divider(),
        ListTile(
          leading: const Icon(Icons.language, color: AppTheme.primaryOrange),
          title: Text(l10n.translate('switch_language')),
          subtitle: Text(
            auth.locale.languageCode == 'gu'
                ? 'ગુજરાતી'
                : auth.locale.languageCode == 'hi'
                    ? 'हिन्दी'
                    : 'English',
          ),
          trailing: const Icon(Icons.arrow_forward_ios, size: 16),
          onTap: () {
            showDialog(
              context: context,
              builder: (ctx) => SimpleDialog(
                title: Text(l10n.translate('switch_language')),
                children: [
                  SimpleDialogOption(
                    onPressed: () {
                      auth.setLanguage('en');
                      Navigator.pop(ctx);
                    },
                    child: const Text('English'),
                  ),
                  SimpleDialogOption(
                    onPressed: () {
                      auth.setLanguage('hi');
                      Navigator.pop(ctx);
                    },
                    child: const Text('हिन्दी'),
                  ),
                  SimpleDialogOption(
                    onPressed: () {
                      auth.setLanguage('gu');
                      Navigator.pop(ctx);
                    },
                    child: const Text('ગુજરાતી'),
                  ),
                ],
              ),
            );
          },
        ),
        const Divider(),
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
    );
  }
}

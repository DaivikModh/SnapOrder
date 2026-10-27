import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../core/localization/app_localizations.dart';
import '../../core/theme/app_theme.dart';
import '../../providers/auth_provider.dart';
import '../../providers/customer_provider.dart';
import 'cart_checkout_screen.dart';
import 'order_history_screen.dart';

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
                        leading: CircleAvatar(
                          backgroundColor: AppTheme.primaryOrange.withOpacity(0.15),
                          child: const Icon(Icons.restaurant, color: AppTheme.primaryOrange),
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
      _buildProfileTab(context, l10n, auth),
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
          IconButton(
            icon: const Icon(Icons.logout, color: Colors.grey),
            onPressed: () => auth.logout(),
          ),
        ],
      ),
      body: pages[_currentIndex],
      bottomNavigationBar: NavigationBar(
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
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24.0),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(Icons.storefront_outlined, size: 72, color: Colors.grey.shade400),
              const SizedBox(height: 16),
              const Text(
                'No Tiffin Service Linked',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 8),
              const Text(
                'Please select your preferred local tiffin service to view daily menus.',
                textAlign: TextAlign.center,
                style: TextStyle(color: Colors.grey),
              ),
              const SizedBox(height: 20),
              ElevatedButton.icon(
                onPressed: _showRestaurantPicker,
                icon: const Icon(Icons.link),
                label: Text(l10n.translate('choose_restaurant')),
              ),
            ],
          ),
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
              const SizedBox(height: 48),
              Icon(Icons.schedule_outlined, size: 64, color: Colors.orange.shade300),
              const SizedBox(height: 16),
              Text(
                l10n.translate('no_menu_published'),
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
              ),
              const SizedBox(height: 8),
              const Text(
                'The kitchen is preparing fresh batches. Pull down to refresh.',
                textAlign: TextAlign.center,
                style: TextStyle(color: Colors.grey),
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
        padding: const EdgeInsets.all(16),
        children: [
          _buildRestaurantHeader(cust.linkedRestaurant!),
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
          CircleAvatar(
            radius: 24,
            backgroundColor: AppTheme.primaryOrange,
            child: const Icon(Icons.restaurant_rounded, color: Colors.white, size: 28),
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
                    item['name_en_snapshot'] ?? 'Daily Thali',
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
            const Text(
              'Included Components:',
              style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: AppTheme.textMuted),
            ),
            const SizedBox(height: 6),
            Wrap(
              spacing: 6,
              runSpacing: 4,
              children: components.map<Widget>((c) {
                return Chip(
                  backgroundColor: Colors.grey.shade100,
                  label: Text(
                    c['component_name_snapshot'] ?? '',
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
                        const SnackBar(
                          content: Text('Thali added to cart!'),
                          duration: Duration(seconds: 1),
                        ),
                      );
                    },
                    icon: const Icon(Icons.add_shopping_cart, size: 18),
                    label: const Text('Add Thali to Cart'),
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

    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      child: ListTile(
        title: Text(addon['display_name'] ?? addon['name_en'] ?? '', style: const TextStyle(fontWeight: FontWeight.w600)),
        subtitle: Text('₹${price.toStringAsFixed(0)}'),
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

  Widget _buildProfileTab(BuildContext context, AppLocalizations l10n, AuthProvider auth) {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Row(
              children: [
                CircleAvatar(
                  radius: 30,
                  backgroundColor: AppTheme.primaryOrange.withOpacity(0.15),
                  child: const Icon(Icons.person, size: 36, color: AppTheme.primaryOrange),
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
              ],
            ),
          ),
        ),
        const SizedBox(height: 16),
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
          leading: const Icon(Icons.exit_to_app, color: Colors.red),
          title: Text(l10n.translate('logout'), style: const TextStyle(color: Colors.red)),
          onTap: () => auth.logout(),
        ),
      ],
    );
  }
}

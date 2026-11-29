import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../core/constants/api_constants.dart';
import '../../core/localization/app_localizations.dart';
import '../../core/services/api_service.dart';
import '../../core/theme/app_theme.dart';
import '../../providers/owner_provider.dart';
import '../../widgets/loading_dialog.dart';

class ManualOrderScreen extends StatefulWidget {
  final List<dynamic>? initialCustomers;
  final List<dynamic>? initialThaliItems;
  final List<dynamic>? initialAddons;

  const ManualOrderScreen({
    super.key,
    this.initialCustomers,
    this.initialThaliItems,
    this.initialAddons,
  });

  @override
  State<ManualOrderScreen> createState() => _ManualOrderScreenState();
}

class _ManualOrderScreenState extends State<ManualOrderScreen> {
  // Customer selection state
  List<dynamic> _allCustomers = [];
  List<dynamic> _filteredCustomers = [];
  bool _isLoadingCustomers = true;
  String _customerSearchQuery = '';
  final TextEditingController _searchController = TextEditingController();

  // Selected customer state:
  // null = none selected yet; if isNewCustomer == true, guest order; else existing customer Map
  bool _isNewCustomer = false;
  Map<String, dynamic>? _selectedCustomer;
  final TextEditingController _guestNameController = TextEditingController();
  final TextEditingController _guestPhoneController = TextEditingController();
  final TextEditingController _instructionsController = TextEditingController();

  // Menu and Add-on items state
  bool _isLoadingMenu = true;
  List<dynamic> _thaliItems = [];
  List<dynamic> _availableAddons = [];

  // Cart: item_id -> quantity
  final Map<int, int> _thaliQuantities = {};
  final Map<int, int> _addonQuantities = {};

  // Payment
  String _paymentMethod = 'cash'; // 'cash' or 'upi'
  bool _isPaid = false;
  bool _isSubmitting = false;

  @override
  void initState() {
    super.initState();
    if (widget.initialCustomers != null) {
      final list = List<dynamic>.from(widget.initialCustomers!);
      list.sort((a, b) => ((a['name'] ?? '') as String)
          .toLowerCase()
          .compareTo(((b['name'] ?? '') as String).toLowerCase()));
      _allCustomers = list;
      _applyCustomerFilter('');
      _isLoadingCustomers = false;
    } else {
      _fetchCustomers();
    }

    if (widget.initialThaliItems != null || widget.initialAddons != null) {
      _thaliItems = widget.initialThaliItems ?? [];
      _availableAddons = widget.initialAddons ?? [];
      _isLoadingMenu = false;
    } else {
      _fetchMenuAndAddons();
    }
  }

  @override
  void dispose() {
    _searchController.dispose();
    _guestNameController.dispose();
    _guestPhoneController.dispose();
    _instructionsController.dispose();
    super.dispose();
  }

  Future<void> _fetchCustomers() async {
    setState(() => _isLoadingCustomers = true);
    try {
      final res = await ApiService.get(ApiConstants.ownerCustomers);
      if (res['success'] == true && res['customers'] != null) {
        final list = List<dynamic>.from(res['customers']);
        // Sort alphabetically by name
        list.sort((a, b) => ((a['name'] ?? '') as String)
            .toLowerCase()
            .compareTo(((b['name'] ?? '') as String).toLowerCase()));
        if (mounted) {
          setState(() {
            _allCustomers = list;
            _applyCustomerFilter(_customerSearchQuery);
            _isLoadingCustomers = false;
          });
        }
        return;
      }
    } catch (e) {
      debugPrint('Error fetching customers: $e');
    }
    if (mounted) {
      setState(() => _isLoadingCustomers = false);
    }
  }

  void _applyCustomerFilter(String query) {
    _customerSearchQuery = query;
    if (query.trim().isEmpty) {
      _filteredCustomers = List.from(_allCustomers);
    } else {
      final q = query.toLowerCase().trim();
      _filteredCustomers = _allCustomers.where((c) {
        final name = (c['name'] ?? '').toString().toLowerCase();
        final phone = (c['phone'] ?? '').toString().toLowerCase();
        return name.contains(q) || phone.contains(q);
      }).toList();
    }
  }

  Future<void> _fetchMenuAndAddons() async {
    setState(() => _isLoadingMenu = true);
    try {
      final owner = Provider.of<OwnerProvider>(context, listen: false);
      // Load menus and catalogue
      await Future.wait([
        owner.loadMenus(),
        owner.loadCatalogue(),
      ]);

      // Find today's published menu
      final now = DateTime.now();
      final todayStr =
          "${now.year}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}";

      Map<String, dynamic>? publishedMenu;
      for (final m in owner.menus) {
        if (m['status'] == 'published') {
          // Prefer today's menu, or any active published menu
          final menuDate = (m['menu_date'] ?? '').toString().split('T')[0];
          if (menuDate == todayStr) {
            publishedMenu = m;
            break;
          }
          publishedMenu ??= m;
        }
      }

      if (publishedMenu != null) {
        // Fetch full details of the menu
        final fullMenu = await owner.getDailyMenuById(publishedMenu['id']);
        if (fullMenu != null && fullMenu['items'] != null) {
          _thaliItems = fullMenu['items'] ?? [];
        }
      }

      // Filter catalogue for visible & available add-ons
      _availableAddons = owner.catalogue.where((item) {
        final isVis = item['is_visible'] == true || item['is_visible'] == 1;
        final isAvail = item['is_available'] == true || item['is_available'] == 1;
        return isVis && isAvail;
      }).toList();
    } catch (e) {
      debugPrint('Error loading menu and add-ons: $e');
    } finally {
      if (mounted) {
        setState(() => _isLoadingMenu = false);
      }
    }
  }

  double _calculateTotal() {
    double total = 0.0;
    // Thalis
    for (final thali in _thaliItems) {
      final id = thali['id'] is int ? thali['id'] as int : int.tryParse('${thali['id']}') ?? 0;
      final qty = _thaliQuantities[id] ?? 0;
      if (qty > 0) {
        final price = double.tryParse('${thali['price']}') ?? 0.0;
        total += price * qty;
      }
    }
    // Addons
    for (final addon in _availableAddons) {
      final id = addon['id'] is int ? addon['id'] as int : int.tryParse('${addon['id']}') ?? 0;
      final qty = _addonQuantities[id] ?? 0;
      if (qty > 0) {
        final price = double.tryParse('${addon['price']}') ?? 0.0;
        total += price * qty;
      }
    }
    return total;
  }

  int _totalItemCount() {
    int count = 0;
    for (final q in _thaliQuantities.values) {
      count += q;
    }
    for (final q in _addonQuantities.values) {
      count += q;
    }
    return count;
  }

  Future<void> _submitManualOrder() async {
    final l10n = AppLocalizations.of(context);
    final owner = Provider.of<OwnerProvider>(context, listen: false);

    // Validate customer selection
    if (!_isNewCustomer && _selectedCustomer == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(l10n.translate('select_customer'))),
      );
      return;
    }

    // Validate items
    final totalItems = _totalItemCount();
    if (totalItems <= 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please add at least one Thali or Add-on item.')),
      );
      return;
    }

    setState(() => _isSubmitting = true);

    try {
      final itemsPayload = <Map<String, dynamic>>[];
      for (final entry in _thaliQuantities.entries) {
        if (entry.value > 0) {
          itemsPayload.add({
            'daily_menu_item_id': entry.key,
            'quantity': entry.value,
            'adjustments': [],
          });
        }
      }

      final addonsPayload = <Map<String, dynamic>>[];
      for (final entry in _addonQuantities.entries) {
        if (entry.value > 0) {
          addonsPayload.add({
            'food_item_id': entry.key,
            'quantity': entry.value,
          });
        }
      }

      LoadingDialog.show(context, message: 'Creating manual order...');
      final res = await owner.createManualOrder(
        isNewCustomer: _isNewCustomer,
        customerId: _isNewCustomer ? null : _selectedCustomer?['id'],
        guestName: _isNewCustomer ? _guestNameController.text.trim() : null,
        guestPhone: _isNewCustomer ? _guestPhoneController.text.trim() : null,
        items: itemsPayload,
        addons: addonsPayload,
        paymentMethod: _paymentMethod,
        paymentStatus: _isPaid ? 'paid' : 'pending',
        deliveryInstructions: _instructionsController.text.trim(),
      );

      if (res['success'] == true) {
        if (mounted) {
          LoadingDialog.hide(context);
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(l10n.translate('manual_order_created')),
              backgroundColor: Colors.green,
            ),
          );
          Navigator.pop(context, true);
        }
      } else {
        if (mounted) {
          LoadingDialog.hide(context);
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(res['message'] ?? 'Failed to create manual order'),
              backgroundColor: Colors.red,
            ),
          );
        }
      }
    } catch (e) {
      if (mounted) {
        LoadingDialog.hide(context);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Error: ${e.toString().replaceAll("Exception: ", "")}'),
            backgroundColor: Colors.red,
          ),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _isSubmitting = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final total = _calculateTotal();
    final itemCount = _totalItemCount();

    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.translate('place_manual_order')),
      ),
      body: _isLoadingMenu && _isLoadingCustomers
          ? const Center(child: CircularProgressIndicator())
          : SingleChildScrollView(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Section 1: Customer Selection
                  _buildCustomerSelectionCard(l10n),
                  const SizedBox(height: 16),

                  // Section 2: Today's Thali
                  _buildThaliSelectionCard(l10n),
                  const SizedBox(height: 16),

                  // Section 3: Extra Add-ons
                  _buildAddonSelectionCard(l10n),
                  const SizedBox(height: 16),

                  // Section 4: Payment & Instructions
                  _buildPaymentAndNotesCard(l10n),
                  const SizedBox(height: 16),

                  // Section 5: Order Summary & Submission
                  _buildSummaryCard(l10n, total, itemCount),
                ],
              ),
            ),
    );
  }

  // --- Customer Selection Card ---
  Widget _buildCustomerSelectionCard(AppLocalizations l10n) {
    return Card(
      elevation: 2,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(Icons.person, color: AppTheme.primaryOrange),
                const SizedBox(width: 8),
                Text(
                  l10n.translate('select_customer'),
                  style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                ),
              ],
            ),
            const SizedBox(height: 12),

            // Customer Selector Input / Display
            if (_selectedCustomer == null && !_isNewCustomer) ...[
              // Search input
              TextField(
                controller: _searchController,
                key: const Key('customer_search_field'),
                decoration: InputDecoration(
                  hintText: l10n.translate('search_customer'),
                  prefixIcon: const Icon(Icons.search, size: 20),
                  suffixIcon: _searchController.text.isNotEmpty
                      ? IconButton(
                          icon: const Icon(Icons.clear, size: 18),
                          onPressed: () {
                            _searchController.clear();
                            setState(() => _applyCustomerFilter(''));
                          },
                        )
                      : null,
                  contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
                ),
                onChanged: (val) {
                  setState(() => _applyCustomerFilter(val));
                },
              ),
              const SizedBox(height: 8),

              // Customer Dropdown Box
              Container(
                constraints: const BoxConstraints(maxHeight: 220),
                decoration: BoxDecoration(
                  border: Border.all(color: Colors.grey.shade300),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: ListView(
                  shrinkWrap: true,
                  padding: EdgeInsets.zero,
                  children: [
                    // Pinned "New Customer" option
                    ListTile(
                      key: const Key('customer_item_new_customer'),
                      dense: true,
                      tileColor: Colors.orange.shade50,
                      leading: const CircleAvatar(
                        radius: 14,
                        backgroundColor: AppTheme.primaryOrange,
                        child: Icon(Icons.person_add, size: 16, color: Colors.white),
                      ),
                      title: Text(
                        l10n.translate('new_customer'),
                        style: const TextStyle(fontWeight: FontWeight.bold, color: AppTheme.primaryOrange),
                      ),
                      subtitle: Text(
                        l10n.translate('walk_in_customer'),
                        style: TextStyle(fontSize: 11, color: Colors.grey.shade700),
                      ),
                      trailing: const Icon(Icons.arrow_forward_ios, size: 12, color: AppTheme.primaryOrange),
                      onTap: () {
                        setState(() {
                          _isNewCustomer = true;
                          _selectedCustomer = null;
                        });
                      },
                    ),
                    const Divider(height: 1, thickness: 1.5),

                    // Registered Customers List
                    if (_isLoadingCustomers)
                      const Padding(
                        padding: EdgeInsets.all(16),
                        child: Center(child: CircularProgressIndicator()),
                      )
                    else if (_filteredCustomers.isEmpty)
                      Padding(
                        padding: const EdgeInsets.all(16),
                        child: Center(
                          child: Text(
                            l10n.translate('no_customers_found'),
                            style: TextStyle(fontSize: 13, color: Colors.grey.shade600),
                          ),
                        ),
                      )
                    else
                      ..._filteredCustomers.map((cust) {
                        final name = cust['name'] ?? 'Customer';
                        final phone = cust['phone'] ?? '';
                        return ListTile(
                          dense: true,
                          key: Key('customer_item_${cust['id']}'),
                          leading: CircleAvatar(
                            radius: 14,
                            backgroundColor: Colors.grey.shade200,
                            child: Text(
                              name.isNotEmpty ? name[0].toUpperCase() : 'C',
                              style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: Colors.black87),
                            ),
                          ),
                          title: Text(name, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13)),
                          subtitle: phone.isNotEmpty
                              ? Text(phone, style: TextStyle(fontSize: 11, color: Colors.grey.shade700))
                              : null,
                          onTap: () {
                            setState(() {
                              _selectedCustomer = cust;
                              _isNewCustomer = false;
                            });
                          },
                        );
                      }),
                  ],
                ),
              ),
            ] else ...[
              // Customer is selected card
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: _isNewCustomer ? Colors.orange.shade50 : Colors.blue.shade50,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(
                    color: _isNewCustomer ? Colors.orange.shade200 : Colors.blue.shade200,
                  ),
                ),
                child: Row(
                  children: [
                    CircleAvatar(
                      backgroundColor: _isNewCustomer ? AppTheme.primaryOrange : Colors.blue,
                      child: Icon(
                        _isNewCustomer ? Icons.person_add : Icons.person,
                        color: Colors.white,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            _isNewCustomer
                                ? l10n.translate('new_customer')
                                : (_selectedCustomer?['name'] ?? 'Customer'),
                            style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
                          ),
                          Text(
                            _isNewCustomer
                                ? l10n.translate('walk_in_customer')
                                : '${_selectedCustomer?['phone'] ?? ''}',
                            style: TextStyle(fontSize: 12, color: Colors.grey.shade800),
                          ),
                        ],
                      ),
                    ),
                    TextButton.icon(
                      onPressed: () {
                        setState(() {
                          _selectedCustomer = null;
                          _isNewCustomer = false;
                        });
                      },
                      icon: const Icon(Icons.change_circle, size: 16),
                      label: const Text('Change', style: TextStyle(fontSize: 12)),
                    ),
                  ],
                ),
              ),

              // Optional details for New Customer
              if (_isNewCustomer) ...[
                const SizedBox(height: 12),
                TextField(
                  controller: _guestNameController,
                  key: const Key('guest_name_field'),
                  decoration: InputDecoration(
                    labelText: 'Customer Name (Optional)',
                    hintText: 'Enter guest name',
                    contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: _guestPhoneController,
                  key: const Key('guest_phone_field'),
                  keyboardType: TextInputType.phone,
                  decoration: InputDecoration(
                    labelText: l10n.translate('guest_phone'),
                    hintText: 'Enter guest phone',
                    contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
                  ),
                ),
              ],
            ],
          ],
        ),
      ),
    );
  }

  // --- Today's Thali Card ---
  Widget _buildThaliSelectionCard(AppLocalizations l10n) {
    return Card(
      elevation: 2,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(Icons.restaurant_menu, color: AppTheme.primaryOrange),
                const SizedBox(width: 8),
                Text(
                  l10n.translate('today_menu'),
                  style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                ),
              ],
            ),
            const SizedBox(height: 12),
            if (_thaliItems.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: Text(
                  'No published Thali menu found for today.',
                  style: TextStyle(fontSize: 13, color: Colors.grey.shade600),
                ),
              )
            else
              ..._thaliItems.map((thali) {
                final id = thali['id'] is int ? thali['id'] as int : int.tryParse('${thali['id']}') ?? 0;
                final name = thali['name_en_snapshot'] ?? 'Thali';
                final price = double.tryParse('${thali['price']}') ?? 0.0;
                final qty = _thaliQuantities[id] ?? 0;

                return Padding(
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(name, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
                            Text('₹${price.toStringAsFixed(0)}',
                                style: const TextStyle(color: AppTheme.primaryOrange, fontWeight: FontWeight.w600)),
                          ],
                        ),
                      ),
                      // Quantity selector
                      Container(
                        decoration: BoxDecoration(
                          color: Colors.grey.shade100,
                          borderRadius: BorderRadius.circular(20),
                          border: Border.all(color: Colors.grey.shade300),
                        ),
                        child: Row(
                          children: [
                            IconButton(
                              icon: const Icon(Icons.remove, size: 16),
                              onPressed: qty > 0
                                  ? () => setState(() => _thaliQuantities[id] = qty - 1)
                                  : null,
                            ),
                            Text('$qty', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
                            IconButton(
                              icon: const Icon(Icons.add, size: 16),
                              onPressed: () => setState(() => _thaliQuantities[id] = qty + 1),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                );
              }),
          ],
        ),
      ),
    );
  }

  // --- Extra Add-ons Card ---
  Widget _buildAddonSelectionCard(AppLocalizations l10n) {
    return Card(
      elevation: 2,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(Icons.fastfood, color: AppTheme.primaryOrange),
                const SizedBox(width: 8),
                Text(
                  l10n.translate('add_ons'),
                  style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                ),
              ],
            ),
            const SizedBox(height: 12),
            if (_availableAddons.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: Text(
                  'No active add-ons available in catalogue.',
                  style: TextStyle(fontSize: 13, color: Colors.grey.shade600),
                ),
              )
            else
              ..._availableAddons.map((addon) {
                final id = addon['id'] is int ? addon['id'] as int : int.tryParse('${addon['id']}') ?? 0;
                final name = addon['name_en'] ?? 'Addon';
                final price = double.tryParse('${addon['price']}') ?? 0.0;
                final pieces = (addon['pieces'] is int) ? addon['pieces'] as int : (int.tryParse('${addon['pieces']}') ?? 1);
                final pieceLabel = pieces > 1 ? 'for $pieces pcs' : 'for 1 pc';
                final qty = _addonQuantities[id] ?? 0;

                return Padding(
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(name, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13)),
                            Text(
                              '₹${price.toStringAsFixed(0)} $pieceLabel${qty > 0 && pieces > 1 ? ' • Total: ${qty * pieces} pcs' : ''}',
                              style: TextStyle(color: Colors.grey.shade700, fontSize: 12),
                            ),
                          ],
                        ),
                      ),
                      Container(
                        decoration: BoxDecoration(
                          color: Colors.grey.shade100,
                          borderRadius: BorderRadius.circular(20),
                          border: Border.all(color: Colors.grey.shade300),
                        ),
                        child: Row(
                          children: [
                            IconButton(
                              icon: const Icon(Icons.remove, size: 16),
                              onPressed: qty > 0
                                  ? () => setState(() => _addonQuantities[id] = qty - 1)
                                  : null,
                            ),
                            Text('$qty', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
                            IconButton(
                              icon: const Icon(Icons.add, size: 16),
                              onPressed: () => setState(() => _addonQuantities[id] = qty + 1),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                );
              }),
          ],
        ),
      ),
    );
  }

  // --- Payment & Notes Card ---
  Widget _buildPaymentAndNotesCard(AppLocalizations l10n) {
    return Card(
      elevation: 2,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Payment & Instructions',
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 12),

            // Payment method ChoiceChips
            Row(
              children: [
                ChoiceChip(
                  label: const Text('Cash on Delivery'),
                  selected: _paymentMethod == 'cash',
                  onSelected: (val) {
                    if (val) setState(() => _paymentMethod = 'cash');
                  },
                ),
                const SizedBox(width: 10),
                ChoiceChip(
                  label: const Text('UPI Payment'),
                  selected: _paymentMethod == 'upi',
                  onSelected: (val) {
                    if (val) setState(() => _paymentMethod = 'upi');
                  },
                ),
              ],
            ),
            const SizedBox(height: 12),

            // Mark as Paid Checkbox
            CheckboxListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Payment already received (Mark as Paid)', style: TextStyle(fontSize: 13)),
              value: _isPaid,
              onChanged: (val) => setState(() => _isPaid = val ?? false),
            ),
            const SizedBox(height: 8),

            // Instructions field
            TextField(
              controller: _instructionsController,
              decoration: InputDecoration(
                labelText: 'Special Delivery Instructions (Optional)',
                hintText: 'e.g., Extra spicy, deliver to 3rd floor',
                contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
              ),
            ),
          ],
        ),
      ),
    );
  }

  // --- Order Summary Card ---
  Widget _buildSummaryCard(AppLocalizations l10n, double total, int itemCount) {
    return Card(
      elevation: 3,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      color: Colors.orange.shade50,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  '${l10n.translate('total_items')}: $itemCount',
                  style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14),
                ),
                Text(
                  '₹${total.toStringAsFixed(2)}',
                  style: const TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 20,
                    color: AppTheme.primaryOrange,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            SizedBox(
              width: double.infinity,
              height: 48,
              child: ElevatedButton.icon(
                key: const Key('place_manual_order_button'),
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppTheme.primaryOrange,
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                ),
                onPressed: _isSubmitting ? null : _submitManualOrder,
                icon: _isSubmitting
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                      )
                    : const Icon(Icons.check_circle),
                label: Text(
                  l10n.translate('place_manual_order'),
                  style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

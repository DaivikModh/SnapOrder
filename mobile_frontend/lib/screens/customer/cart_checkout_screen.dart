import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../core/localization/app_localizations.dart';
import '../../core/theme/app_theme.dart';
import '../../providers/customer_provider.dart';

class CartCheckoutScreen extends StatefulWidget {
  const CartCheckoutScreen({super.key});

  @override
  State<CartCheckoutScreen> createState() => _CartCheckoutScreenState();
}

class _CartCheckoutScreenState extends State<CartCheckoutScreen> {
  String _paymentMethod = 'cash'; // 'cash' (COD) or 'upi'
  int? _selectedAddressId;
  final _instructionsController = TextEditingController();

  // New address controllers for quick addition
  final _newAddressController = TextEditingController();
  final _newRecipientController = TextEditingController();
  final _newPhoneController = TextEditingController();
  final _newLandmarkController = TextEditingController();

  @override
  void initState() {
    super.initState();
    final cust = Provider.of<CustomerProvider>(context, listen: false);
    if (cust.addresses.isNotEmpty) {
      final defaultAddr = cust.addresses.firstWhere(
        (a) => a['is_default'] == true,
        orElse: () => cust.addresses.first,
      );
      _selectedAddressId = defaultAddr['id'];
    }
  }

  @override
  void dispose() {
    _instructionsController.dispose();
    _newAddressController.dispose();
    _newRecipientController.dispose();
    _newPhoneController.dispose();
    _newLandmarkController.dispose();
    super.dispose();
  }

  void _showAddAddressDialog() {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Add Delivery Address'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: _newRecipientController,
                decoration: const InputDecoration(labelText: 'Recipient Name'),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: _newPhoneController,
                keyboardType: TextInputType.phone,
                decoration: const InputDecoration(labelText: 'Contact Phone'),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: _newAddressController,
                maxLines: 2,
                decoration: const InputDecoration(labelText: 'Address Details'),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: _newLandmarkController,
                decoration: const InputDecoration(labelText: 'Landmark (Optional)'),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          ElevatedButton(
            onPressed: () async {
              if (_newAddressController.text.trim().isEmpty ||
                  _newRecipientController.text.trim().isEmpty) {
                return;
              }
              final cust = Provider.of<CustomerProvider>(context, listen: false);
              await cust.addAddress(
                recipientName: _newRecipientController.text.trim(),
                phone: _newPhoneController.text.trim(),
                addressLine: _newAddressController.text.trim(),
                landmark: _newLandmarkController.text.trim(),
                isDefault: true,
              );
              if (cust.addresses.isNotEmpty) {
                setState(() {
                  _selectedAddressId = cust.addresses.first['id'];
                });
              }
              if (ctx.mounted) Navigator.pop(ctx);
            },
            child: const Text('Save Address'),
          ),
        ],
      ),
    );
  }

  void _handlePlaceOrder() async {
    final cust = Provider.of<CustomerProvider>(context, listen: false);

    Map<String, dynamic>? chosenAddress;
    if (_selectedAddressId != null) {
      chosenAddress = cust.addresses.firstWhere(
        (a) => a['id'] == _selectedAddressId,
        orElse: () => null,
      );
    }

    if (chosenAddress == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Please select or add a delivery address'),
          backgroundColor: Colors.red,
        ),
      );
      return;
    }

    try {
      final res = await cust.placeOrder(
        deliveryAddress: {
          'recipient_name': chosenAddress['recipient_name'],
          'phone': chosenAddress['phone'],
          'address_line': chosenAddress['address_line'],
          'landmark': chosenAddress['landmark'],
          'latitude': chosenAddress['latitude'],
          'longitude': chosenAddress['longitude'],
        },
        paymentMethod: _paymentMethod,
        deliveryInstructions: _instructionsController.text.trim(),
      );

      if (!mounted) return;

      final orderId = res['order']?['id'];

      showDialog(
        context: context,
        barrierDismissible: false,
        builder: (ctx) => AlertDialog(
          icon: const Icon(Icons.check_circle, color: AppTheme.accentGreen, size: 54),
          title: const Text('Order Confirmed!'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                'Order #$orderId has been placed successfully.',
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 12),
              if (_paymentMethod == 'cash')
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: Colors.green.shade50,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: const Text(
                    'Cash on Delivery: Please keep cash ready when the delivery partner arrives.',
                    style: TextStyle(fontSize: 13, color: Colors.black87),
                  ),
                )
              else
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: Colors.amber.shade50,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Column(
                    children: [
                      const Text(
                        'Online UPI: Pay using restaurant UPI ID.',
                        style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'UPI ID: ${cust.linkedRestaurant?['upi_id'] ?? ''}',
                        style: const TextStyle(fontSize: 13, color: AppTheme.primaryOrange),
                      ),
                      const SizedBox(height: 4),
                      const Text(
                        'Payment verification will be approved by the kitchen shortly.',
                        style: TextStyle(fontSize: 11, color: Colors.black54),
                      ),
                    ],
                  ),
                ),
            ],
          ),
          actions: [
            ElevatedButton(
              onPressed: () {
                Navigator.pop(ctx);
                Navigator.pop(context); // back to main
              },
              child: const Text('Done'),
            ),
          ],
        ),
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
    final cust = Provider.of<CustomerProvider>(context);

    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.translate('cart')),
      ),
      body: cust.cartCount == 0
          ? Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(Icons.shopping_basket_outlined, size: 72, color: Colors.grey.shade400),
                  const SizedBox(height: 16),
                  const Text('Your cart is empty', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
                ],
              ),
            )
          : SingleChildScrollView(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Cart Thalis
                  const Text('Selected Thalis', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
                  const SizedBox(height: 8),
                  ...cust.cartThalis.asMap().entries.map((entry) {
                    final idx = entry.key;
                    final itemData = entry.value;
                    final thali = itemData['item'];
                    final qty = itemData['quantity'] is int
                        ? itemData['quantity'] as int
                        : int.tryParse('${itemData['quantity']}') ?? 1;
                    final price = double.tryParse('${thali['price']}') ?? 0;

                    return Card(
                      margin: const EdgeInsets.only(bottom: 8),
                      child: Padding(
                        padding: const EdgeInsets.all(12),
                        child: Row(
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    thali['display_name'] ?? thali['name_en_snapshot'] ?? '',
                                    style: const TextStyle(fontWeight: FontWeight.bold),
                                  ),
                                  Text('₹${price.toStringAsFixed(0)} each'),
                                ],
                              ),
                            ),
                            Row(
                              children: [
                                IconButton(
                                  icon: const Icon(Icons.remove_circle_outline, color: AppTheme.primaryOrange),
                                  onPressed: () => cust.updateThaliQuantity(idx, -1),
                                ),
                                Text('$qty', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
                                IconButton(
                                  icon: const Icon(Icons.add_circle, color: AppTheme.primaryOrange),
                                  onPressed: () => cust.updateThaliQuantity(idx, 1),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    );
                  }),

                  // Extra Add-ons
                  if (cust.cartAddons.isNotEmpty) ...[
                    const SizedBox(height: 16),
                    const Text('Extra Add-ons', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
                    const SizedBox(height: 8),
                    ...cust.cartAddons.entries.map((entry) {
                      final addonId = entry.key;
                      final qty = entry.value;
                      final addon = (cust.todayMenu?['addons'] as List? ?? [])
                          .firstWhere((a) => a['id'] == addonId, orElse: () => null);

                      if (addon == null) return const SizedBox.shrink();
                      final price = double.tryParse('${addon['price']}') ?? 0;

                      return Card(
                        margin: const EdgeInsets.only(bottom: 8),
                        child: ListTile(
                          title: Text(addon['display_name'] ?? addon['name_en'] ?? '', style: const TextStyle(fontWeight: FontWeight.w600)),
                          subtitle: Text('₹${price.toStringAsFixed(0)} × $qty = ₹${(price * qty).toStringAsFixed(0)}'),
                          trailing: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              IconButton(
                                icon: const Icon(Icons.remove_circle_outline, color: AppTheme.primaryOrange),
                                onPressed: () => cust.setAddonQuantity(addon, qty - 1),
                              ),
                              Text('$qty', style: const TextStyle(fontWeight: FontWeight.bold)),
                              IconButton(
                                icon: const Icon(Icons.add_circle, color: AppTheme.primaryOrange),
                                onPressed: () => cust.setAddonQuantity(addon, qty + 1),
                              ),
                            ],
                          ),
                        ),
                      );
                    }),
                  ],

                  // Delivery Address
                  const SizedBox(height: 20),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(l10n.translate('delivery_address'),
                          style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
                      TextButton.icon(
                        onPressed: _showAddAddressDialog,
                        icon: const Icon(Icons.add, size: 16),
                        label: Text(l10n.translate('add_address')),
                      ),
                    ],
                  ),
                  if (cust.addresses.isEmpty)
                    Card(
                      child: ListTile(
                        leading: const Icon(Icons.location_off, color: Colors.red),
                        title: const Text('No address found'),
                        subtitle: const Text('Tap "Add New Address" above to proceed'),
                      ),
                    )
                  else
                    ...cust.addresses.map((addr) {
                      return Card(
                        margin: const EdgeInsets.only(bottom: 6),
                        child: RadioListTile<int>(
                          value: addr['id'],
                          groupValue: _selectedAddressId,
                          onChanged: (val) => setState(() => _selectedAddressId = val),
                          title: Text(
                            '${addr['recipient_name']} • ${addr['label'] ?? 'Address'}',
                            style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
                          ),
                          subtitle: Text(
                            '${addr['address_line']}${addr['landmark'] != null ? ', Near ${addr['landmark']}' : ''}\nPhone: ${addr['phone']}',
                            style: const TextStyle(fontSize: 12),
                          ),
                        ),
                      );
                    }),

                  // Delivery Instructions
                  const SizedBox(height: 16),
                  TextField(
                    controller: _instructionsController,
                    decoration: const InputDecoration(
                      labelText: 'Delivery Instructions (e.g., ring doorbell)',
                      prefixIcon: Icon(Icons.note_alt_outlined),
                    ),
                  ),

                  // Payment method
                  const SizedBox(height: 24),
                  const Text('Payment Method', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
                  const SizedBox(height: 8),
                  Card(
                    child: Column(
                      children: [
                        RadioListTile<String>(
                          value: 'cash',
                          groupValue: _paymentMethod,
                          onChanged: (v) => setState(() => _paymentMethod = v!),
                          title: Text(l10n.translate('cash_on_delivery'),
                              style: const TextStyle(fontWeight: FontWeight.bold)),
                          subtitle: const Text('Pay with cash when your tiffin arrives at your door'),
                        ),
                        const Divider(height: 1),
                        RadioListTile<String>(
                          value: 'upi',
                          groupValue: _paymentMethod,
                          onChanged: (v) => setState(() => _paymentMethod = v!),
                          title: Text(l10n.translate('online_upi'),
                              style: const TextStyle(fontWeight: FontWeight.bold)),
                          subtitle: Text(
                            'Pay to restaurant UPI (${cust.linkedRestaurant?['upi_id'] ?? 'Not configured'})',
                          ),
                        ),
                      ],
                    ),
                  ),

                  // Pricing Breakdown Summary
                  const SizedBox(height: 24),
                  Card(
                    color: Colors.orange.shade50.withOpacity(0.5),
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        children: [
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              const Text('Subtotal:'),
                              Text('₹${cust.cartSubtotal.toStringAsFixed(2)}',
                                  style: const TextStyle(fontWeight: FontWeight.w600)),
                            ],
                          ),
                          const SizedBox(height: 6),
                          const Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Text('Delivery Fee:'),
                              Text('FREE', style: TextStyle(color: AppTheme.accentGreen, fontWeight: FontWeight.bold)),
                            ],
                          ),
                          const Divider(height: 20),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              const Text('Total Amount:',
                                  style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold)),
                              Text(
                                '₹${cust.cartSubtotal.toStringAsFixed(2)}',
                                style: const TextStyle(
                                  fontSize: 20,
                                  fontWeight: FontWeight.bold,
                                  color: AppTheme.primaryOrange,
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 24),

                  // Submit Button
                  ElevatedButton(
                    onPressed: cust.isLoading ? null : _handlePlaceOrder,
                    style: ElevatedButton.styleFrom(
                      minimumSize: const Size.fromHeight(50),
                    ),
                    child: cust.isLoading
                        ? const CircularProgressIndicator(color: Colors.white)
                        : Text(l10n.translate('place_order')),
                  ),
                  const SizedBox(height: 40),
                ],
              ),
            ),
    );
  }
}

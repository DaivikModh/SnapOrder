import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import '../../core/localization/app_localizations.dart';
import '../../core/services/external_launch_service.dart';
import '../../core/services/location_service.dart';
import '../../core/theme/app_theme.dart';
import '../../providers/customer_provider.dart';
import '../../widgets/address_form_dialog.dart';
import '../../widgets/loading_dialog.dart';

class CartCheckoutScreen extends StatefulWidget {
  const CartCheckoutScreen({super.key});

  @override
  State<CartCheckoutScreen> createState() => _CartCheckoutScreenState();
}

class _CartCheckoutScreenState extends State<CartCheckoutScreen> {
  String _paymentMethod = 'cash'; // 'cash' (COD) or 'upi'
  int? _selectedAddressId;
  final _instructionsController = TextEditingController();
  bool _isPlacingOrder = false;

  Future<Map<String, dynamic>> _captureLocation(Map<String, dynamic> chosenAddress) async {
    try {
      final loc = await LocationService.instance.getCurrentLocation();
      if (loc != null) {
        return {
          'lat': loc.latitude,
          'lng': loc.longitude,
          'source': 'device_gps',
        };
      }
    } catch (_) {}

    // Fallback to coordinates saved with address
    final addrLat = double.tryParse('${chosenAddress['latitude']}');
    final addrLng = double.tryParse('${chosenAddress['longitude']}');
    if (addrLat != null && addrLng != null) {
      return {
        'lat': addrLat,
        'lng': addrLng,
        'source': 'saved_address',
      };
    }
    return {'lat': null, 'lng': null, 'source': null};
  }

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
    super.dispose();
  }

  void _showAddAddressDialog() {
    showDialog(
      context: context,
      builder: (ctx) => AddressFormDialog(
        onAddressSaved: (newAddr) {
          setState(() {
            _selectedAddressId = newAddr['id'];
          });
        },
      ),
    );
  }

  void _showEditAddressDialog(Map<String, dynamic> addr) {
    showDialog(
      context: context,
      builder: (ctx) => AddressFormDialog(
        addressToEdit: addr,
        onAddressSaved: (updatedAddr) {
          setState(() {
            _selectedAddressId = updatedAddr['id'];
          });
        },
      ),
    );
  }

  void _confirmDeleteAddress(Map<String, dynamic> addr) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete Address'),
        content: Text('Are you sure you want to delete this address?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: Colors.red),
            onPressed: () async {
              Navigator.pop(ctx);
              LoadingDialog.show(context, message: 'Deleting address...');
              final cust = Provider.of<CustomerProvider>(context, listen: false);
              try {
                await cust.deleteAddress(addr['id']);
                if (mounted) {
                  LoadingDialog.hide(context);
                  setState(() {
                    if (_selectedAddressId == addr['id']) {
                      _selectedAddressId = cust.addresses.isNotEmpty ? cust.addresses.first['id'] : null;
                    }
                  });
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('Address deleted')),
                  );
                }
              } catch (e) {
                if (mounted) {
                  LoadingDialog.hide(context);
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(content: Text('Error: ${e.toString().replaceAll("Exception: ", "")}')),
                  );
                }
              }
            },
            child: const Text('Delete'),
          ),
        ],
      ),
    );
  }

  void _showOrderSuccessDialog(dynamic orderId, {bool isUpi = false}) {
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
              style: const TextStyle(fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: isUpi ? Colors.amber.shade50 : Colors.green.shade50,
                borderRadius: BorderRadius.circular(8),
              ),
              child: Text(
                isUpi
                    ? 'Payment submitted! The kitchen will verify and prepare your order.'
                    : 'Cash on Delivery: Please keep cash ready when your tiffin arrives.',
                style: const TextStyle(fontSize: 13, color: Colors.black87),
                textAlign: TextAlign.center,
              ),
            ),
          ],
        ),
        actions: [
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: AppTheme.primaryOrange),
            onPressed: () {
              Navigator.pop(ctx);
              Navigator.pop(context); // back to customer home
            },
            child: const Text('Done', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
          ),
        ],
      ),
    );
  }

  void _showUpiPaymentSheet({
    required Map<String, dynamic> chosenAddress,
    required double totalAmount,
    required String upiId,
    required String restaurantName,
  }) {
    showModalBottomSheet(
      context: context,
      isDismissible: false,
      enableDrag: false,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) {
        bool isPaymentFailedView = false;
        final utrController = TextEditingController();

        return StatefulBuilder(
          builder: (context, setModalState) {
            return Padding(
              padding: EdgeInsets.only(
                left: 20,
                right: 20,
                top: 20,
                bottom: MediaQuery.of(context).viewInsets.bottom + 24,
              ),
              child: isPaymentFailedView
                  ? Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(Icons.error_outline, size: 56, color: Colors.orange),
                        const SizedBox(height: 12),
                        const Text(
                          'Payment Incomplete',
                          style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          'No order has been placed. You can try paying via UPI again or return to your cart.',
                          textAlign: TextAlign.center,
                          style: TextStyle(fontSize: 13, color: Colors.grey.shade700),
                        ),
                        const SizedBox(height: 20),
                        ElevatedButton.icon(
                          style: ElevatedButton.styleFrom(
                            backgroundColor: AppTheme.primaryOrange,
                            minimumSize: const Size.fromHeight(48),
                          ),
                          onPressed: () async {
                            await ExternalLaunchService.launchUpi(
                              upiId: upiId,
                              payeeName: restaurantName,
                              amount: totalAmount,
                              orderNote: 'Dream Thali Order',
                            );
                            setModalState(() => isPaymentFailedView = false);
                          },
                          icon: const Icon(Icons.refresh, color: Colors.white),
                          label: const Text('Try Again', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
                        ),
                        const SizedBox(height: 10),
                        OutlinedButton(
                          style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(44)),
                          onPressed: () {
                            Navigator.pop(ctx);
                          },
                          child: const Text('Back to Cart'),
                        ),
                      ],
                    )
                  : Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          width: 40,
                          height: 4,
                          decoration: BoxDecoration(
                            color: Colors.grey.shade300,
                            borderRadius: BorderRadius.circular(2),
                          ),
                        ),
                        const SizedBox(height: 16),
                        const Icon(Icons.account_balance_wallet_outlined, size: 52, color: AppTheme.primaryOrange),
                        const SizedBox(height: 12),
                        Text(
                          'Pay ₹${totalAmount.toStringAsFixed(2)} via UPI',
                          style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
                        ),
                        const SizedBox(height: 8),
                        InkWell(
                          onTap: () {
                            Clipboard.setData(ClipboardData(text: upiId));
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(content: Text('UPI ID copied to clipboard!')),
                            );
                          },
                          borderRadius: BorderRadius.circular(8),
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                            decoration: BoxDecoration(
                              color: Colors.grey.shade100,
                              borderRadius: BorderRadius.circular(8),
                              border: Border.all(color: Colors.grey.shade300),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  'UPI ID: $upiId',
                                  style: const TextStyle(
                                    fontWeight: FontWeight.bold,
                                    fontSize: 13,
                                    color: AppTheme.primaryOrange,
                                  ),
                                ),
                                const SizedBox(width: 8),
                                const Icon(Icons.copy, size: 16, color: AppTheme.primaryOrange),
                              ],
                            ),
                          ),
                        ),
                        const SizedBox(height: 16),
                        Container(
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: Colors.orange.shade50,
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(color: Colors.orange.shade200),
                          ),
                          child: Row(
                            children: [
                              const Icon(Icons.info_outline, size: 20, color: AppTheme.primaryOrange),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  'Complete payment in your UPI app. Once done, tap below to confirm payment and place your order.',
                                  style: TextStyle(fontSize: 12, color: Colors.grey.shade800),
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 16),
                        TextField(
                          controller: utrController,
                          keyboardType: TextInputType.number,
                          decoration: const InputDecoration(
                            labelText: '12-digit UPI Reference / UTR (Optional)',
                            hintText: 'e.g. 123456789012',
                            prefixIcon: Icon(Icons.receipt_outlined),
                          ),
                        ),
                        const SizedBox(height: 20),
                        ElevatedButton.icon(
                          style: ElevatedButton.styleFrom(
                            backgroundColor: AppTheme.accentGreen,
                            minimumSize: const Size.fromHeight(48),
                          ),
                          onPressed: () async {
                            final cust = Provider.of<CustomerProvider>(context, listen: false);
                            LoadingDialog.show(context, message: 'Placing your order...');
                            try {
                              final locData = await _captureLocation(chosenAddress);
                              final res = await cust.placeOrder(
                                deliveryAddress: {
                                  'recipient_name': chosenAddress['recipient_name'],
                                  'phone': chosenAddress['phone'],
                                  'address_line': chosenAddress['address_line'],
                                  'landmark': chosenAddress['landmark'],
                                  'latitude': chosenAddress['latitude'],
                                  'longitude': chosenAddress['longitude'],
                                },
                                paymentMethod: 'upi',
                                deliveryInstructions: _instructionsController.text.trim(),
                                transactionRef: utrController.text.trim().isNotEmpty
                                    ? utrController.text.trim()
                                    : null,
                                orderLat: locData['lat'],
                                orderLng: locData['lng'],
                                locationSource: locData['source'],
                              );
                              if (context.mounted) {
                                LoadingDialog.hide(context);
                                Navigator.pop(ctx); // Close payment sheet
                                _showOrderSuccessDialog(res['order']?['id'], isUpi: true);
                              }
                            } catch (e) {
                              if (context.mounted) {
                                LoadingDialog.hide(context);
                                ScaffoldMessenger.of(context).showSnackBar(
                                  SnackBar(
                                    content: Text(e.toString().replaceAll('Exception: ', '')),
                                    backgroundColor: Colors.red.shade700,
                                  ),
                                );
                              }
                            }
                          },
                          icon: const Icon(Icons.check_circle_outline, color: Colors.white),
                          label: const Text(
                            'I Have Paid — Place Order',
                            style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 16),
                          ),
                        ),
                        const SizedBox(height: 10),
                        Row(
                          children: [
                            Expanded(
                              child: OutlinedButton(
                                onPressed: () async {
                                  await ExternalLaunchService.launchUpi(
                                    upiId: upiId,
                                    payeeName: restaurantName,
                                    amount: totalAmount,
                                    orderNote: 'Dream Thali Order',
                                  );
                                },
                                child: const Text('Re-open UPI App'),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: TextButton(
                                onPressed: () {
                                  setModalState(() => isPaymentFailedView = true);
                                },
                                style: TextButton.styleFrom(foregroundColor: Colors.red),
                                child: const Text('Cancel / Incomplete'),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
            );
          },
        );
      },
    );
  }

  void _handlePlaceOrder() async {
    if (_isPlacingOrder) return;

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

    if (_paymentMethod == 'upi') {
      final upiId = cust.linkedRestaurant?['upi_id']?.toString().trim();
      if (upiId == null || upiId.isEmpty || !upiId.contains('@')) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Online UPI is not configured for this restaurant. Please choose Cash on Delivery.'),
            backgroundColor: Colors.red,
          ),
        );
        return;
      }

      final restName = cust.linkedRestaurant?['name']?.toString().trim() ?? 'Dream Thali Restaurant';
      final totalAmount = cust.cartSubtotal;

      // 1. Launch UPI app intent
      await ExternalLaunchService.launchUpi(
        upiId: upiId,
        payeeName: restName,
        amount: totalAmount,
        orderNote: 'Dream Thali Order',
      );

      if (!mounted) return;

      // 2. Open UPI payment flow sheet (Order is placed ONLY after payment completion!)
      _showUpiPaymentSheet(
        chosenAddress: chosenAddress,
        totalAmount: totalAmount,
        upiId: upiId,
        restaurantName: restName,
      );
      return;
    }

    // Cash on delivery flow:
    setState(() => _isPlacingOrder = true);
    LoadingDialog.show(context, message: 'Placing order...');

    try {
      final locData = await _captureLocation(chosenAddress);
      final res = await cust.placeOrder(
        deliveryAddress: {
          'recipient_name': chosenAddress['recipient_name'],
          'phone': chosenAddress['phone'],
          'address_line': chosenAddress['address_line'],
          'landmark': chosenAddress['landmark'],
          'latitude': chosenAddress['latitude'],
          'longitude': chosenAddress['longitude'],
        },
        paymentMethod: 'cash',
        deliveryInstructions: _instructionsController.text.trim(),
        orderLat: locData['lat'],
        orderLng: locData['lng'],
        locationSource: locData['source'],
      );

      if (!mounted) return;
      LoadingDialog.hide(context);
      setState(() => _isPlacingOrder = false);

      final orderId = res['order']?['id'];
      _showOrderSuccessDialog(orderId, isUpi: false);
    } catch (e) {
      if (!mounted) return;
      LoadingDialog.hide(context);
      setState(() => _isPlacingOrder = false);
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
                      final pieces = (addon['pieces'] is int)
                          ? addon['pieces'] as int
                          : (int.tryParse('${addon['pieces']}') ?? 1);
                      final piecePerPortion = pieces > 1 ? ' ($pieces pcs / portion)' : ' (1 pc)';
                      final totalPiecesText = pieces > 1 ? ' • ${qty * pieces} pcs total' : '';

                      return Card(
                        margin: const EdgeInsets.only(bottom: 8),
                        child: ListTile(
                          title: Row(
                            children: [
                              Expanded(
                                child: Text(
                                  '${addon['display_name'] ?? addon['name_en'] ?? ''}$piecePerPortion',
                                  style: const TextStyle(fontWeight: FontWeight.w600),
                                ),
                              ),
                              if (pieces > 1)
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                  decoration: BoxDecoration(
                                    color: Colors.orange.shade50,
                                    borderRadius: BorderRadius.circular(4),
                                    border: Border.all(color: Colors.orange.shade200),
                                  ),
                                  child: Text(
                                    '${qty * pieces} pcs',
                                    style: TextStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.bold,
                                      color: Colors.orange.shade900,
                                    ),
                                  ),
                                ),
                            ],
                          ),
                          subtitle: Text(
                            '₹${price.toStringAsFixed(0)} for $pieces pc${pieces > 1 ? 's' : ''} × $qty portion${qty > 1 ? 's' : ''} = ₹${(price * qty).toStringAsFixed(0)}$totalPiecesText',
                            style: TextStyle(color: Colors.grey.shade800, fontSize: 13),
                          ),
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
                      final isSelected = _selectedAddressId == addr['id'];
                      final isDefault = addr['is_default'] == true;

                      return Card(
                        margin: const EdgeInsets.only(bottom: 8),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(8),
                          side: BorderSide(
                            color: isSelected ? AppTheme.primaryOrange : Colors.grey.shade300,
                            width: isSelected ? 2 : 1,
                          ),
                        ),
                        child: InkWell(
                          borderRadius: BorderRadius.circular(8),
                          onTap: () => setState(() => _selectedAddressId = addr['id']),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Radio<int>(
                                  value: addr['id'],
                                  groupValue: _selectedAddressId,
                                  onChanged: (val) => setState(() => _selectedAddressId = val),
                                  activeColor: AppTheme.primaryOrange,
                                ),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      const SizedBox(height: 8),
                                      Row(
                                        children: [
                                          Text(
                                            addr['recipient_name'] ?? 'Recipient',
                                            style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
                                          ),
                                          if (isDefault) ...[
                                            const SizedBox(width: 6),
                                            Container(
                                              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                              decoration: BoxDecoration(
                                                color: Colors.green.shade50,
                                                borderRadius: BorderRadius.circular(4),
                                                border: Border.all(color: Colors.green.shade300),
                                              ),
                                              child: Text(
                                                'DEFAULT',
                                                style: TextStyle(
                                                  fontSize: 9,
                                                  fontWeight: FontWeight.bold,
                                                  color: Colors.green.shade800,
                                                ),
                                              ),
                                            ),
                                          ],
                                        ],
                                      ),
                                      const SizedBox(height: 4),
                                      Text(
                                        '${addr['address_line']}${addr['landmark'] != null && addr['landmark'].toString().isNotEmpty ? ', Near ${addr['landmark']}' : ''}',
                                        style: TextStyle(fontSize: 12, color: Colors.grey.shade800),
                                      ),
                                      const SizedBox(height: 2),
                                      Text(
                                        'Phone: ${addr['phone']}',
                                        style: TextStyle(fontSize: 12, color: Colors.grey.shade600),
                                      ),
                                      const SizedBox(height: 6),
                                    ],
                                  ),
                                ),
                                Column(
                                  children: [
                                    IconButton(
                                      icon: const Icon(Icons.edit_outlined, size: 18, color: AppTheme.primaryOrange),
                                      padding: EdgeInsets.zero,
                                      constraints: const BoxConstraints(),
                                      onPressed: () => _showEditAddressDialog(addr),
                                      tooltip: 'Edit Address',
                                    ),
                                    const SizedBox(height: 10),
                                    IconButton(
                                      icon: const Icon(Icons.delete_outline, size: 18, color: Colors.red),
                                      padding: EdgeInsets.zero,
                                      constraints: const BoxConstraints(),
                                      onPressed: () => _confirmDeleteAddress(addr),
                                      tooltip: 'Delete Address',
                                    ),
                                  ],
                                ),
                                const SizedBox(width: 4),
                              ],
                            ),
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
                  ElevatedButton.icon(
                    onPressed: (_isPlacingOrder || cust.isLoading) ? null : _handlePlaceOrder,
                    style: ElevatedButton.styleFrom(
                      minimumSize: const Size.fromHeight(50),
                      backgroundColor: _paymentMethod == 'upi' ? AppTheme.accentGreen : AppTheme.primaryOrange,
                    ),
                    icon: (_isPlacingOrder || cust.isLoading)
                        ? const SizedBox.shrink()
                        : Icon(
                            _paymentMethod == 'upi' ? Icons.account_balance_wallet_outlined : Icons.check_circle_outline,
                            color: Colors.white,
                          ),
                    label: (_isPlacingOrder || cust.isLoading)
                        ? const SizedBox(
                            width: 22,
                            height: 22,
                            child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2),
                          )
                        : Text(
                            _paymentMethod == 'upi'
                                ? 'Pay via UPI (₹${cust.cartSubtotal.toStringAsFixed(0)})'
                                : l10n.translate('place_order'),
                            style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 16),
                          ),
                  ),
                  const SizedBox(height: 40),
                ],
              ),
            ),
    );
  }
}

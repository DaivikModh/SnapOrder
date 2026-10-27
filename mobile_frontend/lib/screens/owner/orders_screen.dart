import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../core/localization/app_localizations.dart';
import '../../core/theme/app_theme.dart';
import '../../providers/owner_provider.dart';

class OwnerOrdersScreen extends StatefulWidget {
  const OwnerOrdersScreen({super.key});

  @override
  State<OwnerOrdersScreen> createState() => _OwnerOrdersScreenState();
}

class _OwnerOrdersScreenState extends State<OwnerOrdersScreen> with SingleTickerProviderStateMixin {
  late TabController _tabController;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 3, vsync: this);
    _tabController.addListener(() {
      if (_tabController.indexIsChanging) {
        _loadTabOrders(_tabController.index);
      }
    });
  }

  void _loadTabOrders(int index) {
    final owner = Provider.of<OwnerProvider>(context, listen: false);
    switch (index) {
      case 0:
        owner.loadOrders('pending');
        break;
      case 1:
        owner.loadOrders('delivered');
        break;
      case 2:
        owner.loadOrders('cancelled');
        break;
    }
  }

  void _showCancelDialog(BuildContext context, int orderId) {
    final reasonController = TextEditingController(text: 'Customer requested cancellation via phone call');
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Cancel Order'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text('Enter the reason for cancelling this order:'),
            const SizedBox(height: 10),
            TextField(
              controller: reasonController,
              decoration: const InputDecoration(labelText: 'Cancellation Reason'),
            ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Back')),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: Colors.red),
            onPressed: () async {
              Navigator.pop(ctx);
              final owner = Provider.of<OwnerProvider>(context, listen: false);
              await owner.cancelOrder(orderId, reasonController.text.trim());
            },
            child: const Text('Confirm Cancel'),
          ),
        ],
      ),
    );
  }

  void _openExternalMaps(String address) async {
    final encoded = Uri.encodeComponent(address);
    final mapUrl = Uri.parse('https://www.google.com/maps/search/?api=1&query=$encoded');
    if (await canLaunchUrl(mapUrl)) {
      await launchUrl(mapUrl, mode: LaunchMode.externalApplication);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final owner = Provider.of<OwnerProvider>(context);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Orders Management'),
        bottom: TabBar(
          controller: _tabController,
          labelColor: AppTheme.primaryOrange,
          indicatorColor: AppTheme.primaryOrange,
          tabs: const [
            Tab(text: 'Pending'),
            Tab(text: 'Completed'),
            Tab(text: 'Cancelled'),
          ],
        ),
      ),
      body: TabBarView(
        controller: _tabController,
        children: [
          _buildOrdersList(context, l10n, owner, 'pending'),
          _buildOrdersList(context, l10n, owner, 'delivered'),
          _buildOrdersList(context, l10n, owner, 'cancelled'),
        ],
      ),
    );
  }

  Widget _buildOrdersList(BuildContext context, AppLocalizations l10n, OwnerProvider owner, String status) {
    if (owner.isLoading) {
      return const Center(child: CircularProgressIndicator());
    }

    if (owner.orders.isEmpty) {
      return RefreshIndicator(
        onRefresh: () async => _loadTabOrders(_tabController.index),
        child: SingleChildScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          child: Container(
            height: MediaQuery.of(context).size.height * 0.6,
            alignment: Alignment.center,
            child: Text('No $status orders found'),
          ),
        ),
      );
    }

    return RefreshIndicator(
      onRefresh: () async => _loadTabOrders(_tabController.index),
      child: ListView.builder(
        padding: const EdgeInsets.all(16),
        itemCount: owner.orders.length,
        itemBuilder: (context, index) {
          final order = owner.orders[index];
          final items = (order['items'] as List<dynamic>? ?? []);
          final paymentMethod = order['payment_method'] ?? 'cash';
          final verificationStatus = order['verification_status'] ?? 'not_required';
          final addr = order['delivery_address_snapshot'] ?? {};
          final total = double.tryParse('${order['total_amount']}') ?? 0;

          final isPending = status == 'pending';
          final isCod = paymentMethod == 'cash';
          final isUpi = paymentMethod == 'upi';
          final isUpiVerified = verificationStatus == 'verified';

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
                      Text(
                        'Order #${order['id']} • ₹${total.toStringAsFixed(0)}',
                        style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                        decoration: BoxDecoration(
                          color: isCod ? Colors.blue.shade50 : Colors.amber.shade50,
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Text(
                          paymentMethod.toString().toUpperCase(),
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.bold,
                            color: isCod ? Colors.blue.shade800 : Colors.amber.shade900,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'Customer: ${order['customer_name']} (${order['customer_phone']})',
                    style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
                  ),
                  const SizedBox(height: 4),
                  Row(
                    children: [
                      const Icon(Icons.location_on, size: 14, color: Colors.grey),
                      const SizedBox(width: 4),
                      Expanded(
                        child: Text(
                          '${addr['address_line'] ?? ''} ${addr['landmark'] != null ? '(${addr['landmark']})' : ''}',
                          style: TextStyle(fontSize: 12, color: Colors.grey.shade700),
                        ),
                      ),
                      TextButton.icon(
                        style: TextButton.styleFrom(padding: EdgeInsets.zero),
                        onPressed: () => _openExternalMaps('${addr['address_line']} ${addr['landmark'] ?? ''}'),
                        icon: const Icon(Icons.navigation, size: 14),
                        label: const Text('Map', style: TextStyle(fontSize: 12)),
                      ),
                    ],
                  ),
                  const Divider(height: 16),

                  // Items snapshot
                  ...items.map((i) => Padding(
                        padding: const EdgeInsets.symmetric(vertical: 2.0),
                        child: Text(
                          '• ${i['item_name_snapshot']} (Qty: ${i['quantity']}) — ₹${i['subtotal']}',
                          style: const TextStyle(fontSize: 13),
                        ),
                      )),

                  if (isUpi && isPending) ...[
                    const SizedBox(height: 10),
                    Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: isUpiVerified ? Colors.green.shade50 : Colors.orange.shade50,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Row(
                        children: [
                          Icon(
                            isUpiVerified ? Icons.check_circle : Icons.warning_amber_rounded,
                            size: 16,
                            color: isUpiVerified ? Colors.green : Colors.orange.shade800,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              isUpiVerified
                                  ? 'UPI Payment Verified (Paid)'
                                  : 'Payment Verification Pending',
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.bold,
                                color: isUpiVerified ? Colors.green.shade800 : Colors.orange.shade900,
                              ),
                            ),
                          ),
                          if (!isUpiVerified)
                            ElevatedButton(
                              style: ElevatedButton.styleFrom(
                                backgroundColor: AppTheme.accentGreen,
                                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                                textStyle: const TextStyle(fontSize: 11),
                              ),
                              onPressed: () => owner.verifyUpiPayment(order['id']),
                              child: const Text('Verify UPI'),
                            ),
                        ],
                      ),
                    ),
                  ],

                  if (isPending) ...[
                    const SizedBox(height: 14),
                    Row(
                      children: [
                        // Combined COD Delivered & Payment Received action
                        if (isCod)
                          Expanded(
                            child: ElevatedButton.icon(
                              style: ElevatedButton.styleFrom(backgroundColor: AppTheme.accentGreen),
                              onPressed: () => owner.deliverCodOrder(order['id']),
                              icon: const Icon(Icons.check, size: 18),
                              label: const Text(
                                'Delivered & Paid',
                                style: TextStyle(fontSize: 13),
                              ),
                            ),
                          )
                        else if (isUpi)
                          Expanded(
                            child: ElevatedButton.icon(
                              style: ElevatedButton.styleFrom(backgroundColor: AppTheme.accentGreen),
                              onPressed: isUpiVerified ? () => owner.deliverOnlineOrder(order['id']) : null,
                              icon: const Icon(Icons.delivery_dining, size: 18),
                              label: const Text('Mark as Delivered', style: TextStyle(fontSize: 13)),
                            ),
                          ),
                        const SizedBox(width: 8),
                        OutlinedButton(
                          style: OutlinedButton.styleFrom(foregroundColor: Colors.red),
                          onPressed: () => _showCancelDialog(context, order['id']),
                          child: const Text('Cancel'),
                        ),
                      ],
                    ),
                  ],
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}

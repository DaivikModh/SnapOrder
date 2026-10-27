import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../core/localization/app_localizations.dart';
import '../../core/theme/app_theme.dart';
import '../../providers/customer_provider.dart';

class OrderHistoryScreen extends StatelessWidget {
  const OrderHistoryScreen({super.key});

  void _showCancellationDialog(BuildContext context, dynamic order, AppLocalizations l10n) {
    final phone = order['restaurant_phone'] ?? '';
    final restName = order['restaurant_name'] ?? 'the restaurant';

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        icon: const Icon(Icons.phone_in_talk, color: AppTheme.primaryOrange, size: 48),
        title: const Text('Cancel Order Request'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              l10n.translate('cancel_order_info'),
              style: const TextStyle(fontSize: 14),
            ),
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Colors.orange.shade50,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: Colors.orange.shade200),
              ),
              child: Row(
                children: [
                  const Icon(Icons.store, color: AppTheme.primaryOrange, size: 22),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(restName, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
                        Text('Phone: $phone', style: const TextStyle(fontSize: 13, color: Colors.black87)),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            const Text(
              'Per kitchen policy, food preparation begins immediately. Please call the owner to request cancellation before it is packed.',
              style: TextStyle(fontSize: 12, color: Colors.black54),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Close'),
          ),
          ElevatedButton.icon(
            onPressed: () async {
              Navigator.pop(ctx);
              final telUri = Uri.parse('tel:$phone');
              if (await canLaunchUrl(telUri)) {
                await launchUrl(telUri);
              } else if (context.mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(content: Text('Could not dial $phone')),
                );
              }
            },
            icon: const Icon(Icons.call),
            label: Text(l10n.translate('call_restaurant')),
          ),
        ],
      ),
    );
  }

  Color _getStatusColor(String? status) {
    switch (status) {
      case 'delivered':
        return Colors.green.shade700;
      case 'cancelled':
        return Colors.red.shade700;
      case 'pending':
      default:
        return Colors.orange.shade800;
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final cust = Provider.of<CustomerProvider>(context);

    if (cust.isLoading) {
      return const Center(child: CircularProgressIndicator());
    }

    if (cust.orders.isEmpty) {
      return RefreshIndicator(
        onRefresh: cust.loadOrders,
        child: SingleChildScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          child: Container(
            height: MediaQuery.of(context).size.height * 0.7,
            alignment: Alignment.center,
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(Icons.receipt_long_outlined, size: 64, color: Colors.grey.shade400),
                const SizedBox(height: 16),
                const Text('No past orders yet', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
                const SizedBox(height: 6),
                const Text('Your completed and active tiffin orders will appear here', style: TextStyle(color: Colors.grey)),
              ],
            ),
          ),
        ),
      );
    }

    return RefreshIndicator(
      onRefresh: cust.loadOrders,
      child: ListView.builder(
        padding: const EdgeInsets.all(16),
        itemCount: cust.orders.length,
        itemBuilder: (context, index) {
          final order = cust.orders[index];
          final items = (order['items'] as List<dynamic>? ?? []);
          final status = order['order_status'];
          final total = double.tryParse('${order['total_amount']}') ?? 0;
          final paymentMethod = order['payment_method'] ?? 'cash';
          final verificationStatus = order['verification_status'];
          final isPending = status == 'pending';

          return Card(
            margin: const EdgeInsets.only(bottom: 14),
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        'Order #${order['id']}',
                        style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                        decoration: BoxDecoration(
                          color: _getStatusColor(status).withOpacity(0.12),
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: Text(
                          status.toString().toUpperCase(),
                          style: TextStyle(
                            color: _getStatusColor(status),
                            fontWeight: FontWeight.bold,
                            fontSize: 12,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'Restaurant: ${order['restaurant_name'] ?? 'Tiffin Kitchen'}',
                    style: TextStyle(fontSize: 13, color: Colors.grey.shade700),
                  ),
                  const Divider(height: 18),

                  // Line Items Snapshot
                  ...items.map((itm) {
                    final qty = itm['quantity'] ?? 1;
                    final subtotal = double.tryParse('${itm['subtotal']}') ?? 0;
                    return Padding(
                      padding: const EdgeInsets.symmetric(vertical: 2.0),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Expanded(
                            child: Text(
                              '${itm['item_name_snapshot']} × $qty',
                              style: const TextStyle(fontSize: 13),
                            ),
                          ),
                          Text('₹${subtotal.toStringAsFixed(0)}', style: const TextStyle(fontSize: 13)),
                        ],
                      ),
                    );
                  }),

                  const Divider(height: 18),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Payment: ${paymentMethod.toUpperCase()}',
                            style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
                          ),
                          if (paymentMethod == 'upi')
                            Text(
                              verificationStatus == 'verified' ? 'Payment Verified' : 'Verification Pending',
                              style: TextStyle(
                                fontSize: 11,
                                color: verificationStatus == 'verified' ? Colors.green : Colors.orange.shade800,
                              ),
                            ),
                        ],
                      ),
                      Text(
                        'Total: ₹${total.toStringAsFixed(0)}',
                        style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: AppTheme.primaryOrange),
                      ),
                    ],
                  ),

                  // Tap to Call Restaurant for cancellation if pending
                  if (isPending) ...[
                    const SizedBox(height: 12),
                    OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        foregroundColor: Colors.red.shade700,
                        side: BorderSide(color: Colors.red.shade300),
                        minimumSize: const Size.fromHeight(38),
                      ),
                      onPressed: () => _showCancellationDialog(context, order, l10n),
                      icon: const Icon(Icons.phone, size: 16),
                      label: Text(l10n.translate('call_restaurant')),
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

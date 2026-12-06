import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../core/localization/app_localizations.dart';
import '../../core/services/external_launch_service.dart';
import '../../core/theme/app_theme.dart';
import '../../providers/owner_provider.dart';
import '../../widgets/loading_dialog.dart';
import 'manual_order_screen.dart';

class OwnerOrdersScreen extends StatefulWidget {
  const OwnerOrdersScreen({super.key});

  @override
  State<OwnerOrdersScreen> createState() => _OwnerOrdersScreenState();
}

class _OwnerOrdersScreenState extends State<OwnerOrdersScreen> with SingleTickerProviderStateMixin {
  late TabController _tabController;
  dynamic _submittingOrderId;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 3, vsync: this);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      Provider.of<OwnerProvider>(context, listen: false).loadOrders();
    });
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  void _showCancelDialog(BuildContext context, dynamic orderId) {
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
              LoadingDialog.show(context, message: 'Cancelling order...');
              final owner = Provider.of<OwnerProvider>(context, listen: false);
              try {
                await owner.cancelOrder(orderId, reasonController.text.trim());
                if (context.mounted) {
                  LoadingDialog.hide(context);
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('Order cancelled successfully')),
                  );
                }
              } catch (e) {
                if (context.mounted) {
                  LoadingDialog.hide(context);
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(content: Text('Error: ${e.toString().replaceAll("Exception: ", "")}')),
                  );
                }
              }
            },
            child: const Text('Confirm Cancel'),
          ),
        ],
      ),
    );
  }

  Future<void> _openExternalMaps({double? latitude, double? longitude, String? address}) async {
    final ok = await ExternalLaunchService.launchMaps(
      latitude: latitude,
      longitude: longitude,
      addressText: address,
    );
    if (!ok && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Could not open maps application')),
      );
    }
  }

  Future<void> _callCustomer(String? phone) async {
    final ok = await ExternalLaunchService.launchDialer(phone);
    if (!ok && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Could not open phone dialer')),
      );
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
          tabs: [
            Tab(text: 'Pending (${owner.pendingOrders.length})'),
            Tab(text: 'Completed (${owner.deliveredOrders.length})'),
            Tab(text: 'Cancelled (${owner.cancelledOrders.length})'),
          ],
        ),
      ),
      body: TabBarView(
        controller: _tabController,
        children: [
          _buildOrdersList(context, l10n, owner, owner.pendingOrders, 'pending'),
          _buildOrdersList(context, l10n, owner, owner.deliveredOrders, 'completed'),
          _buildOrdersList(context, l10n, owner, owner.cancelledOrders, 'cancelled'),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        key: const Key('manual_order_button'),
        backgroundColor: AppTheme.primaryOrange,
        icon: const Icon(Icons.add_shopping_cart, color: Colors.white),
        label: Text(
          l10n.translate('manual_order'),
          style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
        ),
        onPressed: () async {
          final res = await Navigator.push(
            context,
            MaterialPageRoute(
              builder: (context) => const ManualOrderScreen(),
            ),
          );
          if (res == true && context.mounted) {
            owner.loadOrders();
          }
        },
      ),
    );
  }

  Widget _buildOrdersList(
    BuildContext context,
    AppLocalizations l10n,
    OwnerProvider owner,
    List<dynamic> ordersList,
    String statusLabel,
  ) {
    if (owner.isLoading && owner.orders.isEmpty) {
      return const Center(child: CircularProgressIndicator());
    }

    if (ordersList.isEmpty) {
      return RefreshIndicator(
        onRefresh: () => owner.loadOrders(),
        child: SingleChildScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          child: Container(
            height: MediaQuery.of(context).size.height * 0.6,
            alignment: Alignment.center,
            child: Text('No $statusLabel orders found'),
          ),
        ),
      );
    }

    return RefreshIndicator(
      onRefresh: () => owner.loadOrders(),
      child: ListView.builder(
        padding: const EdgeInsets.all(16),
        itemCount: ordersList.length,
        itemBuilder: (context, index) {
          final order = ordersList[index];
          final items = (order['items'] as List<dynamic>? ?? []);
          final paymentMethod = order['payment_method'] ?? 'cash';
          final verificationStatus = order['verification_status'] ?? 'not_required';
          final addr = order['delivery_address_snapshot'] is Map
              ? order['delivery_address_snapshot'] as Map
              : {};
          final total = double.tryParse('${order['total_amount']}') ?? 0;

          final orderStatus = (order['order_status'] ?? '').toString();
          final isPending = orderStatus == 'pending';
          final isCod = paymentMethod == 'cash';
          final isUpi = paymentMethod == 'upi';
          final isUpiVerified = verificationStatus == 'verified';

          final addressText = '${addr['address_line'] ?? ''} ${addr['landmark'] != null ? '(${addr['landmark']})' : ''}'.trim();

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
                      Row(
                        children: [
                          if (order['is_manual_order'] == true) ...[
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                              decoration: BoxDecoration(
                                color: Colors.purple.shade50,
                                borderRadius: BorderRadius.circular(6),
                                border: Border.all(color: Colors.purple.shade200),
                              ),
                              child: Text(
                                l10n.translate('manual_order'),
                                style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.bold,
                                  color: Colors.purple.shade800,
                                ),
                              ),
                            ),
                            const SizedBox(width: 6),
                          ],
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
                    ],
                  ),
                  const SizedBox(height: 6),
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          'Customer: ${order['customer_name'] ?? 'Customer'} (${order['customer_phone'] ?? ''})',
                          style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
                        ),
                      ),
                      if (order['customer_phone'] != null && order['customer_phone'].toString().trim().isNotEmpty)
                        IconButton(
                          icon: const Icon(Icons.call, size: 18, color: AppTheme.accentGreen),
                          padding: EdgeInsets.zero,
                          constraints: const BoxConstraints(),
                          onPressed: () => ExternalLaunchService.launchDialer(order['customer_phone']),
                          tooltip: 'Call Customer',
                        ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  if (addressText.isNotEmpty)
                    Row(
                      children: [
                        const Icon(Icons.location_on, size: 14, color: Colors.grey),
                        const SizedBox(width: 4),
                        Expanded(
                          child: Text(
                            addressText,
                            style: TextStyle(fontSize: 12, color: Colors.grey.shade700),
                          ),
                        ),
                        TextButton.icon(
                          style: TextButton.styleFrom(padding: EdgeInsets.zero),
                          onPressed: () {
                            final orderLat = double.tryParse('${order['customer_lat']}');
                            final orderLng = double.tryParse('${order['customer_lng']}');
                            final addrLat = double.tryParse('${addr['latitude']}');
                            final addrLng = double.tryParse('${addr['longitude']}');
                            final lat = orderLat ?? addrLat;
                            final lng = orderLng ?? addrLng;
                            _openExternalMaps(latitude: lat, longitude: lng, address: addressText);
                          },
                          icon: Icon(
                            order['customer_lat'] != null ? Icons.gps_fixed : Icons.navigation,
                            size: 14,
                            color: order['customer_lat'] != null ? Colors.blue.shade700 : null,
                          ),
                          label: Text(
                            order['customer_lat'] != null ? 'Map (GPS)' : 'Map',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: order['customer_lat'] != null ? FontWeight.bold : FontWeight.normal,
                              color: order['customer_lat'] != null ? Colors.blue.shade700 : null,
                            ),
                          ),
                        ),
                        if ((order['customer_phone'] ?? order['guest_phone'] ?? '').toString().trim().isNotEmpty) ...[
                          const SizedBox(width: 6),
                          TextButton.icon(
                            style: TextButton.styleFrom(padding: EdgeInsets.zero),
                            onPressed: () => _callCustomer(
                              (order['customer_phone'] ?? order['guest_phone']).toString(),
                            ),
                            icon: const Icon(Icons.call, size: 14, color: AppTheme.accentGreen),
                            label: const Text(
                              'Call',
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                                color: AppTheme.accentGreen,
                              ),
                            ),
                          ),
                        ],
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
                              onPressed: () async {
                                LoadingDialog.show(context, message: 'Verifying UPI payment...');
                                try {
                                  await owner.verifyUpiPayment(order['id']);
                                  if (context.mounted) {
                                    LoadingDialog.hide(context);
                                    ScaffoldMessenger.of(context).showSnackBar(
                                      const SnackBar(content: Text('UPI Payment verified successfully')),
                                    );
                                  }
                                } catch (e) {
                                  if (context.mounted) {
                                    LoadingDialog.hide(context);
                                    ScaffoldMessenger.of(context).showSnackBar(
                                      SnackBar(content: Text('Error: ${e.toString().replaceAll("Exception: ", "")}')),
                                    );
                                  }
                                }
                              },
                              child: const Text('Verify UPI'),
                            ),
                        ],
                      ),
                    ),
                  ],

                  if (isPending) ...[
                    const SizedBox(height: 14),
                    Builder(
                      builder: (context) {
                        final isSubmittingThis = _submittingOrderId == order['id'];
                        return Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: [
                            // 1. Delivered & Paid action
                            if (isCod)
                              ElevatedButton.icon(
                                style: ElevatedButton.styleFrom(backgroundColor: AppTheme.accentGreen),
                                onPressed: isSubmittingThis
                                    ? null
                                    : () async {
                                        setState(() => _submittingOrderId = order['id']);
                                        LoadingDialog.show(context, message: 'Updating order status...');
                                        try {
                                          await owner.deliverCodOrder(order['id']);
                                          if (context.mounted) {
                                            LoadingDialog.hide(context);
                                            ScaffoldMessenger.of(context).showSnackBar(
                                              const SnackBar(content: Text('Order marked Delivered & Paid!')),
                                            );
                                          }
                                        } catch (e) {
                                          if (context.mounted) {
                                            LoadingDialog.hide(context);
                                            ScaffoldMessenger.of(context).showSnackBar(
                                              SnackBar(
                                                content: Text('Error: ${e.toString().replaceAll("Exception: ", "")}'),
                                                backgroundColor: Colors.red,
                                              ),
                                            );
                                          }
                                        } finally {
                                          if (mounted) setState(() => _submittingOrderId = null);
                                        }
                                      },
                                icon: isSubmittingThis
                                    ? const SizedBox(
                                        width: 14,
                                        height: 14,
                                        child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                                      )
                                    : const Icon(Icons.check, size: 16),
                                label: const Text(
                                  'Delivered & Paid',
                                  style: TextStyle(fontSize: 12),
                                ),
                              )
                            else if (isUpi)
                              ElevatedButton.icon(
                                style: ElevatedButton.styleFrom(backgroundColor: AppTheme.accentGreen),
                                onPressed: (isUpiVerified && !isSubmittingThis)
                                    ? () async {
                                        setState(() => _submittingOrderId = order['id']);
                                        LoadingDialog.show(context, message: 'Marking delivered...');
                                        try {
                                          await owner.deliverOnlineOrder(order['id']);
                                          if (context.mounted) {
                                            LoadingDialog.hide(context);
                                            ScaffoldMessenger.of(context).showSnackBar(
                                              const SnackBar(content: Text('Order marked Delivered & Paid!')),
                                            );
                                          }
                                        } catch (e) {
                                          if (context.mounted) {
                                            LoadingDialog.hide(context);
                                            ScaffoldMessenger.of(context).showSnackBar(
                                              SnackBar(
                                                content: Text('Error: ${e.toString().replaceAll("Exception: ", "")}'),
                                                backgroundColor: Colors.red,
                                              ),
                                            );
                                          }
                                        } finally {
                                          if (mounted) setState(() => _submittingOrderId = null);
                                        }
                                      }
                                    : null,
                                icon: isSubmittingThis
                                    ? const SizedBox(
                                        width: 14,
                                        height: 14,
                                        child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                                      )
                                    : const Icon(Icons.delivery_dining, size: 16),
                                label: const Text('Delivered & Paid', style: TextStyle(fontSize: 12)),
                              ),

                            // 2. Delivered & Pending action
                            ElevatedButton.icon(
                              style: ElevatedButton.styleFrom(backgroundColor: Colors.amber.shade800),
                              onPressed: isSubmittingThis
                                  ? null
                                  : () async {
                                      setState(() => _submittingOrderId = order['id']);
                                      LoadingDialog.show(context, message: 'Marking delivered & pending...');
                                      try {
                                        await owner.deliverPendingOrder(order['id']);
                                        if (context.mounted) {
                                          LoadingDialog.hide(context);
                                          ScaffoldMessenger.of(context).showSnackBar(
                                            const SnackBar(content: Text('Order marked Delivered & Pending. Balance recorded.')),
                                          );
                                        }
                                      } catch (e) {
                                        if (context.mounted) {
                                          LoadingDialog.hide(context);
                                          ScaffoldMessenger.of(context).showSnackBar(
                                            SnackBar(
                                              content: Text('Error: ${e.toString().replaceAll("Exception: ", "")}'),
                                              backgroundColor: Colors.red,
                                            ),
                                          );
                                        }
                                      } finally {
                                        if (mounted) setState(() => _submittingOrderId = null);
                                      }
                                    },
                              icon: isSubmittingThis
                                  ? const SizedBox(
                                      width: 14,
                                      height: 14,
                                      child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                                    )
                                  : const Icon(Icons.pending_actions, size: 16),
                              label: const Text('Delivered & Pending', style: TextStyle(fontSize: 12)),
                            ),

                            OutlinedButton(
                              style: OutlinedButton.styleFrom(foregroundColor: Colors.red),
                              onPressed: isSubmittingThis ? null : () => _showCancelDialog(context, order['id']),
                              child: const Text('Cancel'),
                            ),
                          ],
                        );
                      },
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

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../core/services/external_launch_service.dart';
import '../../core/theme/app_theme.dart';
import '../../providers/auth_provider.dart';
import '../../providers/owner_provider.dart';
import '../profile/edit_profile_screen.dart';
import '../../widgets/missing_email_banner.dart';

class RiderHomeScreen extends StatefulWidget {
  const RiderHomeScreen({super.key});

  @override
  State<RiderHomeScreen> createState() => _RiderHomeScreenState();
}

class _RiderHomeScreenState extends State<RiderHomeScreen> {
  String _selectedFilter = 'pending'; // 'pending' or 'delivered'
  dynamic _submittingOrderId;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final owner = Provider.of<OwnerProvider>(context, listen: false);
      owner.loadOrders();
    });
  }

  void _openMap(Map<String, dynamic> order) {
    // 1. Order-time customer lat/lng if available
    final orderLat = double.tryParse('${order['customer_lat']}');
    final orderLng = double.tryParse('${order['customer_lng']}');

    // 2. Saved address coordinates
    final addrSnapshot = order['delivery_address_snapshot'];
    double? addrLat;
    double? addrLng;
    String? addrText;

    if (addrSnapshot is Map) {
      addrLat = double.tryParse('${addrSnapshot['latitude']}');
      addrLng = double.tryParse('${addrSnapshot['longitude']}');
      addrText = addrSnapshot['address_line']?.toString();
    }

    final targetLat = orderLat ?? addrLat;
    final targetLng = orderLng ?? addrLng;

    if (targetLat != null && targetLng != null) {
      ExternalLaunchService.launchMaps(latitude: targetLat, longitude: targetLng, addressText: addrText);
    } else if (addrText != null && addrText.isNotEmpty) {
      ExternalLaunchService.launchMaps(addressText: addrText);
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('No location or address available for this order')),
      );
    }
  }

  Future<void> _callCustomer(String phone) async {
    final ok = await ExternalLaunchService.launchDialer(phone);
    if (!ok && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Could not open phone dialer')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final auth = Provider.of<AuthProvider>(context);
    final owner = Provider.of<OwnerProvider>(context);

    final orders = _selectedFilter == 'pending'
        ? owner.pendingOrders
        : owner.deliveredOrders;

    return Scaffold(
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Dream Thali Delivery', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 18)),
            Text(
              'Rider: ${auth.user?['name'] ?? ''} • ${auth.restaurant?['name'] ?? 'Kitchen'}',
              style: const TextStyle(fontSize: 12, fontWeight: FontWeight.normal),
            ),
          ],
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.person),
            tooltip: 'My Profile',
            onPressed: () {
              Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => const EditProfileScreen()),
              );
            },
          ),
          IconButton(
            icon: const Icon(Icons.logout),
            tooltip: 'Logout',
            onPressed: () async {
              await auth.logout();
            },
          ),
        ],
      ),
      body: Column(
        children: [
          const MissingEmailBanner(),
          // Filter Tabs
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            color: Colors.grey.shade50,
            child: Row(
              children: [
                Expanded(
                  child: ChoiceChip(
                    label: Text('To Deliver (${owner.pendingOrders.length})'),
                    selected: _selectedFilter == 'pending',
                    selectedColor: AppTheme.primaryOrange,
                    labelStyle: TextStyle(
                      color: _selectedFilter == 'pending' ? Colors.white : Colors.black87,
                      fontWeight: FontWeight.bold,
                    ),
                    onSelected: (_) => setState(() => _selectedFilter = 'pending'),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: ChoiceChip(
                    label: Text('Delivered (${owner.deliveredOrders.length})'),
                    selected: _selectedFilter == 'delivered',
                    selectedColor: AppTheme.primaryOrange,
                    labelStyle: TextStyle(
                      color: _selectedFilter == 'delivered' ? Colors.white : Colors.black87,
                      fontWeight: FontWeight.bold,
                    ),
                    onSelected: (_) => setState(() => _selectedFilter = 'delivered'),
                  ),
                ),
              ],
            ),
          ),

          // Orders List
          Expanded(
            child: owner.isLoading
                ? const Center(child: CircularProgressIndicator())
                : orders.isEmpty
                    ? Center(
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(Icons.two_wheeler, size: 64, color: Colors.grey.shade400),
                            const SizedBox(height: 12),
                            Text(
                              _selectedFilter == 'pending'
                                  ? 'No pending orders to deliver!'
                                  : 'No delivered orders yet today.',
                              style: const TextStyle(fontSize: 16, color: Colors.grey),
                            ),
                          ],
                        ),
                      )
                    : RefreshIndicator(
                        onRefresh: () => owner.loadOrders(),
                        child: ListView.builder(
                          padding: const EdgeInsets.all(12),
                          itemCount: orders.length,
                          itemBuilder: (ctx, i) {
                            final o = orders[i];
                            final orderId = o['id'];
                            final total = double.tryParse('${o['total_price'] ?? o['total_amount'] ?? 0}') ?? 0;
                            final paymentMethod = (o['payment_method'] ?? 'cash').toString();
                            final isCod = paymentMethod == 'cash';
                            final customerName = o['customer_name'] ?? 'Customer';
                            final customerPhone = o['customer_phone'] ?? '';

                            String addressStr = 'Counter Pickup / Dine-in';
                            final addrObj = o['delivery_address_snapshot'];
                            if (addrObj is Map && addrObj['address_line'] != null) {
                              addressStr = addrObj['address_line'].toString();
                            }

                            final hasGps = o['customer_lat'] != null && o['customer_lng'] != null;

                            return Card(
                              margin: const EdgeInsets.only(bottom: 12),
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                              elevation: 2,
                              child: Padding(
                                padding: const EdgeInsets.all(14),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    // Header
                                    Row(
                                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                      children: [
                                        Text('Order #$orderId', style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
                                        Text(
                                          '₹${total.toStringAsFixed(2)}',
                                          style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: AppTheme.primaryOrange),
                                        ),
                                      ],
                                    ),
                                    const Divider(height: 14),

                                    // Customer & Phone
                                    Row(
                                      children: [
                                        const Icon(Icons.person, size: 18, color: Colors.grey),
                                        const SizedBox(width: 6),
                                        Text(customerName, style: const TextStyle(fontWeight: FontWeight.w600)),
                                        const Spacer(),
                                        if (customerPhone.isNotEmpty)
                                          InkWell(
                                            onTap: () => ExternalLaunchService.launchDialer(customerPhone),
                                            child: Row(
                                              children: [
                                                const Icon(Icons.phone, size: 16, color: Colors.green),
                                                const SizedBox(width: 4),
                                                Text(customerPhone, style: const TextStyle(color: Colors.green, fontWeight: FontWeight.bold)),
                                              ],
                                            ),
                                          ),
                                      ],
                                    ),
                                    const SizedBox(height: 8),

                                    // Delivery Address
                                    Row(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        const Icon(Icons.location_on, size: 18, color: Colors.red),
                                        const SizedBox(width: 6),
                                        Expanded(
                                          child: Text(
                                            addressStr,
                                            style: const TextStyle(fontSize: 13),
                                          ),
                                        ),
                                        IconButton(
                                          icon: Icon(
                                            Icons.directions,
                                            color: hasGps ? Colors.blue.shade700 : AppTheme.primaryOrange,
                                          ),
                                          tooltip: hasGps ? 'Navigate (Order GPS)' : 'Navigate (Address Map)',
                                          onPressed: () => _openMap(o),
                                        ),
                                        if (customerPhone.isNotEmpty)
                                          IconButton(
                                            icon: const Icon(Icons.call, color: Colors.green),
                                            tooltip: 'Call Customer',
                                            onPressed: () => _callCustomer(customerPhone),
                                          ),
                                      ],
                                    ),
                                    if (hasGps)
                                      Padding(
                                        padding: const EdgeInsets.only(left: 24),
                                        child: Text(
                                          'GPS Captured at Order Time',
                                          style: TextStyle(fontSize: 11, color: Colors.blue.shade700, fontWeight: FontWeight.w500),
                                        ),
                                      ),

                                    // Action buttons for Pending orders
                                    if (_selectedFilter == 'pending') ...[
                                      const SizedBox(height: 12),
                                      Row(
                                        children: [
                                          // Delivered & Paid
                                          Expanded(
                                            child: ElevatedButton.icon(
                                              icon: _submittingOrderId == orderId
                                                  ? const SizedBox(
                                                      width: 14,
                                                      height: 14,
                                                      child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                                                    )
                                                  : const Icon(Icons.check_circle, size: 16, color: Colors.white),
                                              label: const Text('Delivered & Paid', style: TextStyle(fontSize: 12, color: Colors.white)),
                                              style: ElevatedButton.styleFrom(
                                                backgroundColor: Colors.green.shade700,
                                                padding: const EdgeInsets.symmetric(vertical: 10),
                                              ),
                                              onPressed: _submittingOrderId == orderId
                                                  ? null
                                                  : () async {
                                                      setState(() => _submittingOrderId = orderId);
                                                      try {
                                                        if (isCod) {
                                                          await owner.deliverCodOrder(orderId);
                                                        } else {
                                                          await owner.deliverOnlineOrder(orderId);
                                                        }
                                                        if (context.mounted) {
                                                          ScaffoldMessenger.of(context).showSnackBar(
                                                            const SnackBar(content: Text('Order marked Delivered & Paid!')),
                                                          );
                                                        }
                                                      } catch (e) {
                                                        if (context.mounted) {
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
                                            ),
                                          ),
                                          const SizedBox(width: 8),

                                          // Delivered & Pending
                                          Expanded(
                                            child: ElevatedButton.icon(
                                              icon: _submittingOrderId == orderId
                                                  ? const SizedBox(
                                                      width: 14,
                                                      height: 14,
                                                      child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                                                    )
                                                  : const Icon(Icons.pending_actions, size: 16, color: Colors.white),
                                              label: const Text('Delivered & Pending', style: TextStyle(fontSize: 12, color: Colors.white)),
                                              style: ElevatedButton.styleFrom(
                                                backgroundColor: Colors.amber.shade800,
                                                padding: const EdgeInsets.symmetric(vertical: 10),
                                              ),
                                              onPressed: _submittingOrderId == orderId
                                                  ? null
                                                  : () async {
                                                      setState(() => _submittingOrderId = orderId);
                                                      try {
                                                        await owner.deliverPendingOrder(orderId);
                                                        if (context.mounted) {
                                                          ScaffoldMessenger.of(context).showSnackBar(
                                                            const SnackBar(content: Text('Order marked Delivered & Pending. Balance recorded.')),
                                                          );
                                                        }
                                                      } catch (e) {
                                                        if (context.mounted) {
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
                                            ),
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
                      ),
          ),
        ],
      ),
    );
  }
}

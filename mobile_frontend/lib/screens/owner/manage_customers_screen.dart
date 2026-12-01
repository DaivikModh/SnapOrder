import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/initials_avatar.dart';
import '../../providers/owner_provider.dart';

class ManageCustomersScreen extends StatefulWidget {
  const ManageCustomersScreen({super.key});

  @override
  State<ManageCustomersScreen> createState() => _ManageCustomersScreenState();
}

class _ManageCustomersScreenState extends State<ManageCustomersScreen> {
  final _searchController = TextEditingController();
  bool _isLoading = true;
  List<dynamic> _customers = [];

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _loadData([String? search]) async {
    setState(() => _isLoading = true);
    final owner = Provider.of<OwnerProvider>(context, listen: false);
    final res = await owner.loadCustomers(search: search);
    if (mounted) {
      setState(() {
        _customers = res;
        _isLoading = false;
      });
    }
  }

  void _openCustomerDetails(dynamic customerId, String name, String phone, {String? avatarUrl}) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
      ),
      builder: (ctx) => _CustomerDetailsSheet(
        customerId: customerId,
        customerName: name,
        customerPhone: phone,
        customerAvatarUrl: avatarUrl,
        onPaymentCollected: () => _loadData(_searchController.text),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Manage Customers'),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh),
            onPressed: () => _loadData(_searchController.text),
          ),
        ],
      ),
      body: Column(
        children: [
          // Search Bar
          Padding(
            padding: const EdgeInsets.all(12),
            child: TextField(
              controller: _searchController,
              decoration: InputDecoration(
                hintText: 'Search customer by name or phone...',
                prefixIcon: const Icon(Icons.search),
                suffixIcon: _searchController.text.isNotEmpty
                    ? IconButton(
                        icon: const Icon(Icons.clear),
                        onPressed: () {
                          _searchController.clear();
                          _loadData();
                        },
                      )
                    : null,
                contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
              ),
              onSubmitted: (val) => _loadData(val),
              onChanged: (val) {
                if (val.isEmpty) _loadData();
              },
            ),
          ),

          // Customer list
          Expanded(
            child: _isLoading
                ? const Center(child: CircularProgressIndicator())
                : _customers.isEmpty
                    ? Center(
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(Icons.people_outline, size: 64, color: Colors.grey.shade400),
                            const SizedBox(height: 12),
                            const Text(
                              'No customers found',
                              style: TextStyle(fontSize: 16, color: Colors.grey),
                            ),
                          ],
                        ),
                      )
                    : RefreshIndicator(
                        onRefresh: () => _loadData(_searchController.text),
                        child: ListView.builder(
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                          itemCount: _customers.length,
                          itemBuilder: (ctx, i) {
                            final c = _customers[i];
                            final bal = double.tryParse('${c['balance'] ?? 0}') ?? 0;
                            final name = c['name'] ?? 'Customer';
                            final phone = c['phone'] ?? '';

                            Color balColor;
                            String balStatus;
                            if (bal > 0) {
                              balColor = Colors.red.shade700;
                              balStatus = 'Pending payment';
                            } else if (bal < 0) {
                              balColor = Colors.blue.shade700;
                              balStatus = 'Credit balance';
                            } else {
                              balColor = Colors.green.shade700;
                              balStatus = 'Account clear';
                            }

                            return Card(
                              margin: const EdgeInsets.only(bottom: 10),
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                              child: ListTile(
                                onTap: () => _openCustomerDetails(c['id'], name, phone, avatarUrl: c['avatar_url']),
                                leading: InitialsAvatar(name: name, imageUrl: c['avatar_url'], radius: 24),
                                title: Text(name, style: const TextStyle(fontWeight: FontWeight.bold)),
                                subtitle: Text('Phone: $phone'),
                                trailing: Column(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  crossAxisAlignment: CrossAxisAlignment.end,
                                  children: [
                                    Text(
                                      '₹${bal.abs().toStringAsFixed(2)}',
                                      style: TextStyle(
                                        fontSize: 16,
                                        fontWeight: FontWeight.bold,
                                        color: balColor,
                                      ),
                                    ),
                                    Text(
                                      balStatus,
                                      style: TextStyle(fontSize: 11, color: balColor, fontWeight: FontWeight.w600),
                                    ),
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

class _CustomerDetailsSheet extends StatefulWidget {
  final dynamic customerId;
  final String customerName;
  final String customerPhone;
  final String? customerAvatarUrl;
  final VoidCallback onPaymentCollected;

  const _CustomerDetailsSheet({
    required this.customerId,
    required this.customerName,
    required this.customerPhone,
    this.customerAvatarUrl,
    required this.onPaymentCollected,
  });

  @override
  State<_CustomerDetailsSheet> createState() => _CustomerDetailsSheetState();
}

class _CustomerDetailsSheetState extends State<_CustomerDetailsSheet> {
  bool _isLoading = true;
  double _balance = 0.0;
  List<dynamic> _orders = [];

  @override
  void initState() {
    super.initState();
    _loadDetails();
  }

  Future<void> _loadDetails() async {
    setState(() => _isLoading = true);
    try {
      final owner = Provider.of<OwnerProvider>(context, listen: false);
      final res = await owner.getCustomerDetails(widget.customerId);
      if (mounted) {
        setState(() {
          _balance = double.tryParse('${res['balance'] ?? 0}') ?? 0.0;
          _orders = res['orders'] ?? [];
          _isLoading = false;
        });
      }
    } catch (e) {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  void _showCollectPaymentDialog() {
    final amountCtrl = TextEditingController(text: _balance > 0 ? _balance.toStringAsFixed(2) : '');
    final noteCtrl = TextEditingController();
    String paymentMethod = 'cash';

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: const Text('Collect Payment'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Current Outstanding: ₹${_balance.toStringAsFixed(2)}',
                  style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15, color: Colors.red),
                ),
                const SizedBox(height: 16),
                TextField(
                  controller: amountCtrl,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  decoration: const InputDecoration(
                    labelText: 'Amount Received (₹)',
                    prefixIcon: Icon(Icons.currency_rupee),
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  value: paymentMethod,
                  decoration: const InputDecoration(
                    labelText: 'Payment Method',
                    border: OutlineInputBorder(),
                  ),
                  items: const [
                    DropdownMenuItem(value: 'cash', child: Text('Cash')),
                    DropdownMenuItem(value: 'upi', child: Text('Direct UPI / QR')),
                  ],
                  onChanged: (val) {
                    if (val != null) setDialogState(() => paymentMethod = val);
                  },
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: noteCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Note (Optional)',
                    border: OutlineInputBorder(),
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Cancel'),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(backgroundColor: AppTheme.primaryOrange),
              onPressed: () async {
                final amt = double.tryParse(amountCtrl.text.trim()) ?? 0;
                if (amt <= 0) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('Amount must be greater than zero')),
                  );
                  return;
                }
                Navigator.pop(ctx);
                try {
                  final owner = Provider.of<OwnerProvider>(context, listen: false);
                  await owner.collectCustomerPayment(
                    widget.customerId,
                    amount: amt,
                    note: noteCtrl.text.trim(),
                    paymentMethod: paymentMethod,
                  );
                  widget.onPaymentCollected();
                  await _loadDetails();
                  if (mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(content: Text('Payment of ₹$amt recorded successfully')),
                    );
                  }
                } catch (e) {
                  if (mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(content: Text(e.toString().replaceAll('Exception: ', '')), backgroundColor: Colors.red),
                    );
                  }
                }
              },
              child: const Text('Confirm Collection', style: TextStyle(color: Colors.white)),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      height: MediaQuery.of(context).size.height * 0.85,
      padding: const EdgeInsets.all(16),
      child: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Header
                Row(
                  children: [
                    InitialsAvatar(name: widget.customerName, imageUrl: widget.customerAvatarUrl, radius: 26),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            widget.customerName,
                            style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                          ),
                          Text('Phone: ${widget.customerPhone}', style: TextStyle(color: Colors.grey.shade600)),
                        ],
                      ),
                    ),
                    IconButton(
                      icon: const Icon(Icons.close),
                      onPressed: () => Navigator.pop(context),
                    ),
                  ],
                ),
                const SizedBox(height: 16),

                // Balance summary card
                Card(
                  color: _balance > 0 ? Colors.red.shade50 : (_balance < 0 ? Colors.blue.shade50 : Colors.green.shade50),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text('Current Balance', style: TextStyle(fontSize: 13, color: Colors.black54)),
                            Text(
                              '₹${_balance.abs().toStringAsFixed(2)}',
                              style: TextStyle(
                                fontSize: 24,
                                fontWeight: FontWeight.bold,
                                color: _balance > 0 ? Colors.red.shade900 : (_balance < 0 ? Colors.blue.shade900 : Colors.green.shade900),
                              ),
                            ),
                            Text(
                              _balance > 0 ? 'Customer owes restaurant' : (_balance < 0 ? 'Credit balance' : 'All dues clear'),
                              style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w500),
                            ),
                          ],
                        ),
                        if (_balance > 0)
                          ElevatedButton.icon(
                            icon: const Icon(Icons.payment, size: 18, color: Colors.white),
                            label: const Text('Collect', style: TextStyle(color: Colors.white)),
                            style: ElevatedButton.styleFrom(backgroundColor: AppTheme.primaryOrange),
                            onPressed: _showCollectPaymentDialog,
                          ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 16),

                // Orders / Ledger tabs
                const Text(
                  'Order & Payment History',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 8),

                Expanded(
                  child: _orders.isEmpty
                      ? const Center(child: Text('No orders found for this customer'))
                      : ListView.builder(
                          itemCount: _orders.length,
                          itemBuilder: (ctx, i) {
                            final o = _orders[i];
                            final status = o['order_status'] ?? 'pending';
                            final total = double.tryParse('${o['total_amount'] ?? 0}') ?? 0;
                            final paidAmt = double.tryParse('${o['amount_paid'] ?? 0}') ?? 0;
                            final outstandingAmt = double.tryParse('${o['outstanding_amount'] ?? (total - paidAmt)}') ?? 0;
                            final paymentStatus = o['payment_status'] ?? 'pending';
                            final isPaid = paymentStatus == 'paid' || (status == 'delivered' && outstandingAmt <= 0.009);
                            final isDelivered = status == 'delivered';
                            final dateStr = o['created_at'] != null
                                ? DateFormat('dd MMM yyyy, hh:mm a').format(DateTime.parse(o['created_at']))
                                : '';

                            return Card(
                              margin: const EdgeInsets.only(bottom: 8),
                              child: ListTile(
                                title: Row(
                                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                  children: [
                                    Text('Order #${o['id']}', style: const TextStyle(fontWeight: FontWeight.bold)),
                                    Text('₹${total.toStringAsFixed(2)}', style: const TextStyle(fontWeight: FontWeight.bold)),
                                  ],
                                ),
                                subtitle: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(dateStr, style: const TextStyle(fontSize: 12)),
                                    if (isDelivered && !isPaid && paidAmt > 0)
                                      Text(
                                        'Paid: ₹${paidAmt.toStringAsFixed(2)} • Due: ₹${outstandingAmt.toStringAsFixed(2)}',
                                        style: TextStyle(fontSize: 12, color: Colors.orange.shade900, fontWeight: FontWeight.w600),
                                      ),
                                    const SizedBox(height: 4),
                                    Row(
                                      children: [
                                        Container(
                                          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                          decoration: BoxDecoration(
                                            color: isDelivered ? Colors.green.shade50 : Colors.amber.shade50,
                                            borderRadius: BorderRadius.circular(4),
                                          ),
                                          child: Text(
                                            status.toUpperCase(),
                                            style: TextStyle(
                                              fontSize: 10,
                                              fontWeight: FontWeight.bold,
                                              color: isDelivered ? Colors.green.shade800 : Colors.amber.shade900,
                                            ),
                                          ),
                                        ),
                                        const SizedBox(width: 8),
                                        Container(
                                          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                          decoration: BoxDecoration(
                                            color: isPaid ? Colors.blue.shade50 : Colors.red.shade50,
                                            borderRadius: BorderRadius.circular(4),
                                          ),
                                          child: Text(
                                            isPaid ? 'PAID' : (isDelivered ? 'DELIVERED & PENDING' : 'PAYMENT PENDING'),
                                            style: TextStyle(
                                              fontSize: 10,
                                              fontWeight: FontWeight.bold,
                                              color: isPaid ? Colors.blue.shade800 : Colors.red.shade800,
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ],
                                ),
                              ),
                            );
                          },
                        ),
                ),
              ],
            ),
    );
  }
}
